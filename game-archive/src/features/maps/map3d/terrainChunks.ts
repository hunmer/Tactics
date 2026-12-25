import * as THREE from "three"
import type { TerrainIndex } from "../mapPreparation"
import { LEVEL_HEIGHT_3D as LEVEL } from "../isoProjection.mjs"
import { addTerrainAtlasFaces, TERRAIN_DATA_ATTRIBUTE } from "../terrainMaterial"
import { cellKeyOf, createBakedBoxGeometry } from "./geometry"
import type { Cell, Map3DViewProps } from "./types"

// Three.js 对整个 InstancedMesh 做视锥剔除和射线粗测。分块后两者都只需处理相交的批次。
const CHUNK_SIZE = 16

export class TerrainChunk extends THREE.InstancedMesh<THREE.BoxGeometry, THREE.MeshBasicMaterial> {
  readonly cells: (Cell & { key: string })[] = []
}

type ChunkPlan = { origin: number; bounds: THREE.Box3; create: () => TerrainChunk[]; distance: number }
type Stair = { dx: number; dy: number; up: boolean; down: boolean }

function sameShape(a: TerrainGroup, b: TerrainGroup, x0: number, y0: number, x1: number, y1: number) {
  if (a.cols !== b.cols || a.rows !== b.rows || a.bottom !== b.bottom) return false
  const hasStairs = a.stairs.size || b.stairs.size
  // 邻格决定边缘柱体能否只绘制顶面，分块边界外多比较一圈。
  for (let y = Math.max(0, y0 - 1); y < Math.min(a.rows, y1 + 1); y++) {
    const end = y * a.cols + Math.min(a.cols, x1 + 1)
    for (let i = y * a.cols + Math.max(0, x0 - 1); i < end; i++) {
      if (a.index.tops[i] !== b.index.tops[i] || a.index.empty[i] !== b.index.empty[i]) return false
      if (hasStairs) {
        const old = a.stairs.get(i), next = b.stairs.get(i)
        if (old?.dx !== next?.dx || old?.up !== next?.up || old?.down !== next?.down) return false
      }
    }
  }
  return true
}

export class TerrainGroup extends THREE.Group {
  declare children: TerrainChunk[]
  readonly boundingBox = new THREE.Box3()

  readonly pending = new Set<ChunkPlan>()
  readonly batches = new Map<number, TerrainChunk[]>()

  constructor(
    readonly rows: number, readonly cols: number, readonly bottom: number,
    readonly index: TerrainIndex, readonly stairs: Map<number, Stair>,
  ) {
    super()
  }

  attachBatch(origin: number, meshes: TerrainChunk[]) {
    this.batches.set(origin, meshes)
    this.add(...meshes)
  }

  chunksAt(x: number, y: number) {
    return this.batches.get((y - y % CHUNK_SIZE) * this.cols + x - x % CHUNK_SIZE)
  }

  // 只在相机变动或仍有可见块待创建时调用。按当前投影重新排序，拖动后不追赶旧视窗。
  loadVisible(camera: THREE.Camera, paint?: (chunks: TerrainChunk[]) => void, immediate = false) {
    if (!this.pending.size) return false
    camera.updateWorldMatrix(true, false)
    this.updateWorldMatrix(true, false)
    const projection = new THREE.Matrix4().multiplyMatrices(camera.projectionMatrix, camera.matrixWorldInverse)
      .multiply(this.matrixWorld)
    const frustum = new THREE.Frustum().setFromProjectionMatrix(projection)
    const point = new THREE.Vector3()
    const visible = []
    for (const plan of this.pending) {
      if (!frustum.intersectsBox(plan.bounds)) continue
      plan.bounds.getCenter(point).applyMatrix4(projection)
      plan.distance = point.x ** 2 + point.y ** 2
      visible.push(plan)
    }
    visible.sort((a, b) => a.distance - b.distance)
    const created: TerrainChunk[] = []
    let built = 0
    const deadline = performance.now() + 4
    for (const plan of visible) {
      const meshes = plan.create()
      this.pending.delete(plan)
      this.attachBatch(plan.origin, meshes)
      created.push(...meshes)
      built++
      if (!immediate && (built >= 32 || performance.now() >= deadline)) break
    }
    if (created.length) paint?.(created)
    return built < visible.length
  }

  dispose() {
    this.pending.clear()
    this.batches.clear()
    this.removeFromParent()
    for (const chunk of this.children) {
      chunk.geometry.dispose()
      chunk.dispose()
    }
  }
}

export function terrainHitCell(hit: THREE.Intersection) {
  if (!(hit.object instanceof TerrainChunk) || hit.instanceId === undefined) return null
  return hit.object.cells[hit.instanceId] ?? null
}

export function buildTerrain(
  rows: number, cols: number, blockLayout: Map3DViewProps["blockLayout"],
  tileOverrides: Map3DViewProps["tileOverrides"], index: TerrainIndex,
  material: THREE.MeshBasicMaterial, lazy = false, previous?: TerrainGroup | null,
) {
  const { tops: topList, empty: emptyCells } = index
  const bottom = blockLayout ? -LEVEL : 0
  const matrix = new THREE.Matrix4()
  const stairs = new Map<number, Stair>()
  const terrain = new TerrainGroup(rows, cols, bottom, index, stairs)
  // 先按全图判定跨格石阶，避免分块边界截断另一半。
  if (blockLayout) for (const [key, id] of tileOverrides) {
    if (id !== "amber_stone_stair_x" && id !== "amber_stone_stair_y") continue
    const [x, y] = key.split(",").map(Number)
    const dx = id.endsWith("_x") ? 1 : 0
    const dy = 1 - dx
    if (x + dx >= cols || y + dy >= rows || emptyCells[y * cols + x] ||
        emptyCells[(y + dy) * cols + x + dx] ||
        Math.abs(topList[y * cols + x] - topList[(y + dy) * cols + x + dx] - LEVEL) > 1e-6) continue
    for (const half of [0, 1]) {
      const index = (y + dy * half) * cols + x + dx * half
      const profile = stairs.get(index) ?? { dx, dy, up: false, down: false }
      if (profile.dx !== dx) continue
      if (half) profile.up = true
      else profile.down = true
      stairs.set(index, profile)
    }
  }

  // 顶面完全遮住相邻的内部侧壁。台阶、空格及其邻格保留完整盒体和拾取面。
  function onlyTop(x: number, y: number, i: number) {
    if (x === 0 || y === 0 || x === cols - 1 || y === rows - 1 || emptyCells[i] || stairs.has(i)) return false
    return covers(i - 1, i) && covers(i + 1, i) && covers(i - cols, i) && covers(i + cols, i)
  }
  function covers(neighbor: number, i: number) {
    return !emptyCells[neighbor] && !stairs.has(neighbor) && topList[neighbor] >= topList[i]
  }

  for (let y0 = 0; y0 < rows; y0 += CHUNK_SIZE) {
    const y1 = Math.min(rows, y0 + CHUNK_SIZE)
    for (let x0 = 0; x0 < cols; x0 += CHUNK_SIZE) {
      const x1 = Math.min(cols, x0 + CHUNK_SIZE)
      const origin = y0 * cols + x0
      const cached = previous?.batches.get(origin)
      if (previous && cached && cached[0].material === material && sameShape(previous, terrain, x0, y0, x1, y1)) {
        // add 迁移节点，旧组释放时只剩被替换的分块。
        terrain.attachBatch(origin, cached)
        terrain.boundingBox.union(cached[0].boundingBox!)
        continue
      }
      let count = (x1 - x0) * (y1 - y0)
      let low = bottom, high = bottom
      for (let y = y0; y < y1; y++) {
        for (let x = x0; x < x1; x++) {
          const i = y * cols + x
          const stair = stairs.get(i)
          if (stair) count += 2
          if (emptyCells[i]) low = Math.min(low, topList[i] - LEVEL * 0.02)
          high = Math.max(high, topList[i] + (stair?.up ? LEVEL / 3 : 0), bottom + LEVEL * 0.5)
        }
      }
      // 即使只装配部分分块，边缘平移也始终使用全图范围。
      const bounds = new THREE.Box3(
        new THREE.Vector3(x0 - cols / 2, low, y0 - rows / 2),
        new THREE.Vector3(x1 - cols / 2, high, y1 - rows / 2),
      )
      terrain.boundingBox.union(bounds)
      const create = () => createChunk(x0, y0, x1, y1, count, bounds)
      if (lazy) terrain.pending.add({ origin, bounds, create, distance: 0 })
      else terrain.attachBatch(origin, create())
    }
  }
  return { terrain, topList }

  function batch(count: number, bounds: THREE.Box3, topOnly: boolean) {
    const geometry = createBakedBoxGeometry()
    addTerrainAtlasFaces(geometry)
    if (topOnly) geometry.setDrawRange(12, 6) // BoxGeometry 第三个面为 +Y
    const data = new THREE.InstancedBufferAttribute(new Float32Array(count * 3), 3)
    data.setUsage(THREE.DynamicDrawUsage)
    geometry.setAttribute(TERRAIN_DATA_ATTRIBUTE, data)
    const chunk = new TerrainChunk(geometry, material, count)
    chunk.boundingBox = bounds
    chunk.boundingSphere = bounds.getBoundingSphere(new THREE.Sphere())
    return { chunk, data }
  }

  function createChunk(x0: number, y0: number, x1: number, y1: number, count: number, bounds: THREE.Box3) {
    let flatCount = 0
    for (let y = y0; y < y1; y++) {
      for (let x = x0; x < x1; x++) if (onlyTop(x, y, y * cols + x)) flatCount++
    }
    const flat = flatCount ? batch(flatCount, bounds, true) : null
    const solid = count > flatCount ? batch(count - flatCount, bounds, false) : null
    for (let y = y0; y < y1; y++) {
      for (let x = x0; x < x1; x++) {
        const { chunk, data } = onlyTop(x, y, y * cols + x) ? flat! : solid!
        const top = topList[y * cols + x]
        const empty = emptyCells[y * cols + x]
        const stair = stairs.get(y * cols + x)
        const dx = stair?.dx ?? 0, dy = stair?.dy ?? 0
        const cell = { x, y, key: cellKeyOf(x, y) }
        for (let i = stair ? -1 : 0; i <= (stair ? 1 : 0); i++) {
          const index = chunk.cells.length
          const rise = i < 0 && stair?.up ? 1 : i > 0 && stair?.down ? -1 : 0
          // 空格保留薄拾取面，材质不绘制它，方便重新填入方块。
          const height = empty ? LEVEL * 0.02 : Math.max(LEVEL * 0.5, top + rise * LEVEL / 3 - bottom)
          const base = empty ? top - height : bottom
          data.setZ(index, empty ? 0 : height / LEVEL)
          matrix.makeScale(dx ? 1 / 3 : 1, height, dy ? 1 / 3 : 1)
          matrix.setPosition(x + 0.5 - cols / 2 + dx * i / 3, base, y + 0.5 - rows / 2 + dy * i / 3)
          chunk.setMatrixAt(index, matrix)
          chunk.cells.push(cell)
        }
      }
    }
    return [flat, solid].flatMap(batch => batch ? [batch.chunk] : [])
  }
}
