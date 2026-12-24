import assert from "node:assert/strict"
import test from "node:test"
import { fileURLToPath } from "node:url"
import { createServer } from "vite"
import { Frustum, Matrix4, MeshBasicMaterial, OrthographicCamera, Raycaster, Vector2, Vector3 } from "three"
import { CAMERA_PITCH_3D, LEVEL_HEIGHT_3D } from "../isoProjection.mjs"
import { canEdgePan } from "./edgePan.mjs"

const vite = await createServer({
  root: fileURLToPath(new URL("../../../../", import.meta.url)),
  configFile: false,
  server: { middlewareMode: true, watch: null, hmr: false, ws: false },
  optimizeDeps: { noDiscovery: true },
})
const [geometry, chunks, preparation, loader] = await Promise.all(["geometry", "terrainChunks", "../mapPreparation", "../mapLoad"].map(name =>
  vite.ssrLoadModule(`/src/features/maps/map3d/${name}.ts`),
)).finally(() => vite.close())

function flatIndex() {
  return { tops: new Float64Array(50176), empty: new Uint8Array(50176) }
}

function mapCamera() {
  const camera = new OrthographicCamera(-1, 1, 1, -1, 1, 200)
  const horizontal = Math.cos(CAMERA_PITCH_3D) / Math.SQRT2
  const base = new Vector3(horizontal, Math.sin(CAMERA_PITCH_3D), horizontal)
  geometry.fitMapCamera(camera, base, 224, 224, 974 / 687, false)
  camera.position.copy(base)
  camera.lookAt(0, 0, 0)
  camera.updateProjectionMatrix()
  camera.updateMatrixWorld()
  return camera
}

test("224×224 编辑相机四个朝向都包含底板和最高层，放大平移后深度不变", () => {
  const camera = mapCamera()
  for (let q = 0; q < 4; q++) {
    const yaw = new Matrix4().makeRotationY(q * Math.PI / 2)
    for (const x of [-112, 112]) for (const z of [-112, 112]) for (const h of [-1, 16]) {
      const corner = new Vector3(x, h * LEVEL_HEIGHT_3D, z).applyMatrix4(yaw)
      const screen = corner.clone().project(camera)
      assert.ok(Math.max(Math.abs(screen.x), Math.abs(screen.y), Math.abs(screen.z)) < 1)
      const zoomed = camera.clone()
      zoomed.zoom = 7.56
      zoomed.position.addScaledVector(new Vector3().setFromMatrixColumn(camera.matrix, 1), screen.y * camera.top)
      zoomed.updateProjectionMatrix()
      zoomed.updateMatrixWorld()
      assert.ok(Math.abs(corner.project(zoomed).z - screen.z) < 1e-6)
    }
  }
})

test("224×224 全图可见，756% 仅提交视锥相交分块，旋转平移后拾取仍返回文档格", t => {
  const material = new MeshBasicMaterial()
  const { terrain } = chunks.buildTerrain(224, 224, {}, new Map(), flatIndex(), material)
  t.after(() => { terrain.dispose(); material.dispose() })
  const camera = mapCamera()
  const visibleCount = () => {
    const frustum = new Frustum().setFromProjectionMatrix(new Matrix4().multiplyMatrices(camera.projectionMatrix, camera.matrixWorldInverse))
    return terrain.children.filter(chunk => !chunk.frustumCulled || frustum.intersectsObject(chunk))
      .reduce((count, chunk) => count + chunk.count, 0)
  }
  assert.equal(visibleCount(), 50176)
  assert.equal(canEdgePan({ camera, terrain }), false)
  camera.zoom = 7.56
  camera.updateProjectionMatrix()
  assert.equal(canEdgePan({ camera, terrain }), true)
  const base = camera.position.clone()
  for (let q = 0; q < 4; q++) {
    terrain.rotation.y = q * Math.PI / 2
    terrain.updateMatrixWorld()
    for (const [x, y] of [[111, 112], [119, 165], [0, 0], [223, 223]]) {
      const point = new Vector3(x - 111.5, 0, y - 111.5).applyMatrix4(terrain.matrixWorld)
      camera.position.copy(base).add(point)
      camera.updateMatrixWorld()
      const count = visibleCount()
      assert.ok(count > 0 && count < 50176 / 5)
      const ray = new Raycaster()
      ray.setFromCamera(new Vector2(), camera)
      const hit = ray.intersectObject(terrain, true)[0]
      assert.equal(chunks.terrainHitCell(hit)?.key, `${x},${y}`)
    }
  }
})

test("跨块台阶两半保留原格，尾块和空格不改变行优先高度索引", t => {
  const material = new MeshBasicMaterial()
  const layout = { cells: [{ x: 16, y: 1, empty: true }, { x: 15, y: 0, z: 1 }] }
  const index = preparation.indexTerrain(Array.from({ length: 2 }, () => Array(17).fill("plain")), layout)
  const { terrain, topList } = chunks.buildTerrain(2, 17, layout,
    new Map([["15,0", "amber_stone_stair_x"]]), index, material)
  t.after(() => { terrain.dispose(); material.dispose() })
  assert.equal(topList.length, 34)
  assert.equal(topList[15], LEVEL_HEIGHT_3D)
  const cells = terrain.children.flatMap(c => c.cells)
  assert.equal(cells.length, 38)
  for (const x of [15, 16]) assert.equal(cells.filter(c => c.x === x && c.y === 0).length, 3)
  const ray = new Raycaster(new Vector3(8, 10, 0.5), new Vector3(0, -1, 0))
  const hit = ray.intersectObject(terrain, true)[0]
  assert.equal(chunks.terrainHitCell(hit)?.key, "16,1")
  assert.equal(hit.object.geometry.getAttribute("terrainMaterialData").getZ(hit.instanceId), 0)
})

test("懒加载优先当前视窗，移动后停止旧视窗排队，重置后覆盖全图且不重复构建", t => {
  const material = new MeshBasicMaterial()
  const { terrain } = chunks.buildTerrain(224, 224, {}, new Map(), flatIndex(), material, true)
  t.after(() => { terrain.dispose(); material.dispose() })
  const camera = mapCamera()
  const painted = new Set()
  function paint(batch) {
    for (const mesh of batch) {
      assert.ok(!painted.has(mesh))
      painted.add(mesh)
    }
  }
  assert.equal(terrain.children.length, 0)
  assert.equal(terrain.pending.size, 196)
  assert.equal(terrain.loadVisible(camera, paint), true)
  assert.ok(terrain.pending.size >= 164)
  const center = terrain.children[0].boundingBox.getCenter(new Vector3())
  assert.ok(Math.abs(center.x) <= 8 && Math.abs(center.z) <= 8)
  const base = camera.position.clone()
  camera.zoom = 7.56
  camera.position.add(new Vector3(111.5, 0, 111.5))
  camera.updateProjectionMatrix()
  const before = terrain.children.length
  while (terrain.loadVisible(camera, paint)) {}
  assert.ok(terrain.children[before].boundingBox.containsPoint(new Vector3(111.5, 0, 111.5)))
  assert.ok(terrain.pending.size > 100)
  const ray = new Raycaster()
  ray.setFromCamera(new Vector2(), camera)
  assert.equal(chunks.terrainHitCell(ray.intersectObject(terrain, true)[0]).key, "223,223")
  camera.zoom = 1
  camera.position.copy(base)
  camera.updateProjectionMatrix()
  while (terrain.loadVisible(camera, paint)) {}
  assert.equal(terrain.pending.size, 0)
  assert.equal(terrain.children.length, painted.size)
  assert.equal(new Set(terrain.children.flatMap(c => c.cells.map(p => p.key))).size, 50176)
})

test("仅剔除被遮挡的侧面，保留悬崖、外沿和空格相邻侧壁", t => {
  const material = new MeshBasicMaterial()
  const index = flatIndex()
  index.tops[16 * 224 + 15] = LEVEL_HEIGHT_3D
  index.empty[10 * 224 + 10] = 1
  const { terrain } = chunks.buildTerrain(224, 224, {}, new Map(), index, material, true)
  t.after(() => { terrain.dispose(); material.dispose() })
  terrain.loadVisible(mapCamera(), () => {}, true)
  function faces(key) {
    return terrain.children.find(c => c.cells.some(p => p.key === key)).geometry.drawRange.count
  }
  assert.equal(faces("11,11"), 6)
  for (const key of ["0,0", "15,16", "10,10", "11,10"]) assert.ok(faces(key) > 6)
  const ray = new Raycaster(new Vector3(-95.5, LEVEL_HEIGHT_3D / 2, -95.5), new Vector3(-1, 0, 0))
  assert.equal(chunks.terrainHitCell(ray.intersectObject(terrain, true)[0]).key, "15,16")
})

test("高度编辑只替换受影响的分块，跨块侧壁和台阶与整图重建一致", t => {
  const material = new MeshBasicMaterial()
  const grid = Array.from({ length: 16 }, () => Array(48).fill("plain"))
  function build(layout, overrides, previous) {
    return chunks.buildTerrain(16, 48, layout, overrides, preparation.indexTerrain(grid, layout), material, false, previous).terrain
  }
  const original = build({ default_z: 1 }, new Map())
  const left = original.chunksAt(15, 5)
  const right = original.chunksAt(16, 5)
  const far = original.chunksAt(47, 5)
  let disposed = false
  far[0].geometry.addEventListener("dispose", () => { disposed = true })
  const layout = { default_z: 1, cells: [{ x: 16, y: 5, z: 0 }] }
  const edited = build(layout, new Map(), original)
  original.dispose()
  assert.notEqual(edited.chunksAt(15, 5), left)
  assert.notEqual(edited.chunksAt(16, 5), right)
  assert.equal(edited.chunksAt(47, 5), far)
  const overrides = new Map([["15,5", "amber_stone_stair_x"]])
  const stair = build(layout, overrides, edited)
  edited.dispose()
  const fresh = build(layout, overrides)
  t.after(() => { stair.dispose(); fresh.dispose(); material.dispose() })
  assert.equal(disposed, false)
  assert.equal(stair.chunksAt(47, 5), far)
  assert.deepEqual(stair.boundingBox, fresh.boundingBox)
  assert.deepEqual(stair.children.map(c => c.cells), fresh.children.map(c => c.cells))
  assert.deepEqual(stair.children.map(c => c.instanceMatrix.array), fresh.children.map(c => c.instanceMatrix.array))
})

test("编辑预览的高度索引沿用首个重复坐标，忽略越界项并保留水面和空格", () => {
  const grid = [["plain", "water"], ["water", "plain"]]
  const layout = { default_z: 2, cells: [
    { x: 0, y: 1, z: 4, empty: true }, { x: 0, y: 1, z: 0 }, { x: 2, y: 0, z: 9 }, { x: -1, y: 1, z: 8 },
  ] }
  const { tops, empty } = preparation.indexTerrain(grid, layout)
  assert.deepEqual([...tops], [2, 1.5, 3.5, 2].map(z => z * LEVEL_HEIGHT_3D))
  assert.deepEqual([...empty], [0, 0, 1, 0])
})

test("后台解析复用首屏高度，布局替换后按新数据计算，保留水面下沉与空格", () => {
  const doc = { rows: [".w"], block_layout: { cells: [{ x: 0, y: 0, z: 3, empty: true }] } }
  const { inspect, terrain } = preparation.prepareMap({ document: doc })
  assert.equal(inspect.ok, true)
  assert.equal(terrain.tops[0], LEVEL_HEIGHT_3D * 3)
  assert.equal(terrain.tops[1], -LEVEL_HEIGHT_3D / 2)
  assert.equal(terrain.empty[0], 1)
  preparation.terrainByGrid.set(inspect.grid, { layout: doc.block_layout, index: terrain })
  assert.equal(preparation.terrainIndexFor(inspect.grid, doc.block_layout), terrain)
  assert.equal(preparation.terrainIndexFor(inspect.grid, { default_z: 1 }).tops[0], LEVEL_HEIGHT_3D)
})

test("关闭地图时终止解析线程，Worker 不可用时仍能打开地图", async t => {
  const original = globalThis.Worker
  t.after(() => {
    if (original) globalThis.Worker = original
    else delete globalThis.Worker
  })
  const document = { rows: Array(224).fill(".".repeat(224)) }
  const response = () => new Response(JSON.stringify({ document }))
  const controller = new AbortController()
  let stopped = false
  globalThis.Worker = class {
    postMessage() { controller.abort() }
    terminate() { stopped = true }
  }
  await assert.rejects(loader.readMapResponse(response(), controller.signal), { name: "AbortError" })
  assert.equal(stopped, true)
  delete globalThis.Worker
  assert.deepEqual((await loader.readMapResponse(response())).document, document)
})
