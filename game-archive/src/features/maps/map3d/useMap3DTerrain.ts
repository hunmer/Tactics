import { useCallback, useEffect, useMemo, useRef } from "react"
import * as THREE from "three"
import { terrainIndexFor } from "../mapPreparation"
import { buildTerrain, type TerrainChunk } from "./terrainChunks"
import { LEVEL_HEIGHT_3D as LEVEL } from "../isoProjection.mjs"
import type { SceneAssetSource } from "../sceneBillboard.mjs"
import { TERRAIN_COLOR_UNKNOWN, terrainMeta } from "../terrain"
import atlasLayout from "../terrain-atlas.json"
import { configureTerrainAtlasTexture, TERRAIN_DATA_ATTRIBUTE } from "../terrainMaterial"
import { loadTerrainFaces } from "../terrainOverrides"
import type { GridDimensions, Map3DViewProps, SceneRef } from "./types"

const TERRAIN_ATLAS_ROWS = new Map(atlasLayout.terrainIds.flatMap(
  (id, row) => typeof id === "string" ? [[id, row] as const] : [],
))

/** 纯色块对比模式下的地形语义色（与 semantic_compare.py 严格共用同一调色板）。 */
function flatTerrainColor(terrainId: string | undefined, assetId: string | undefined): string {
  const aid = (assetId ?? "").toLowerCase()
  if (aid.includes("flagstone") || aid.includes("gravel_road") || aid.includes("cobble")) return "#CBD5E1"
  if (aid.includes("mud_rut") || aid.includes("wet_mud")) return "#92400E"
  switch (terrainId) {
    case "water": return "#0EA5E9"
    case "forest": return "#1B5E20"
    case "grass": return "#52C41A"
    case "rocky":
    case "mountain": return "#64748B"
    case "fort":
    case "wall": return "#475569"
    case "sand": return "#FDE047"
    case "snow": return "#F8FAFC"
    default: return "#F5C76E"
  }
}

type TerrainStateOptions = Pick<Map3DViewProps, "grid" | "tileOverrides" | "movementCosts" | "movementPath">
  & { flatColor: boolean }

export function useMap3DTerrainState(
  bundleRef: SceneRef,
  { grid, tileOverrides, movementCosts, movementPath, flatColor }: TerrainStateOptions,
) {
  // 场景监听与高度查询从引用读取当前网格。
  const gridRef = useRef(grid)
  gridRef.current = grid
  const overridesRef = useRef(tileOverrides)
  overridesRef.current = tileOverrides
  const movementRef = useRef({ costs: movementCosts, path: movementPath })
  movementRef.current = { costs: movementCosts, path: movementPath }
  const topListRef = useRef<ArrayLike<number>>([])

  // 实体直接读取当前布局的行优先索引，避免在主线程重新建立稀疏高度表。
  const surfaceTop = useCallback((x: number, y: number) => {
    const row = gridRef.current[y]
    if (!row || x < 0 || x >= row.length) return 0
    return topListRef.current[y * row.length + x] ?? 0
  }, [])
  const columnTop = useCallback(
    (x: number, y: number) => surfaceTop(x, y) + (gridRef.current[y]?.[x] === "water" ? LEVEL * 0.5 : 0),
    [surfaceTop],
  )

  const applyMovementColors = useCallback((chunks?: TerrainChunk[]) => {
    const bundle = bundleRef.current
    if (!bundle || !bundle.terrain) return
    if (!chunks) bundle.needsRender = true
    const { costs, path } = movementRef.current
    const localGrid = gridRef.current
    const colors = new Map<string, THREE.Color>()
    function tint(color: string) {
      let value = colors.get(color)
      if (!value) {
        value = new THREE.Color(color)
        colors.set(color, value)
      }
      return value
    }
    for (const chunk of chunks ?? bundle.terrain.children) {
      const data = chunk.geometry.getAttribute(TERRAIN_DATA_ATTRIBUTE)
      for (let index = 0; index < chunk.count; index++) {
        const { x, y, key } = chunk.cells[index]
        const terrainId = localGrid[y][x]
        const assetId = overridesRef.current.get(key)
        if (flatColor) {
          data.setXY(index, 0, 1)
          chunk.setColorAt(index, tint(flatTerrainColor(terrainId, assetId)))
          continue
        }
        const onPath = path?.has(key)
        const reachable = costs?.has(key)
        const slot = assetId === undefined ? undefined : bundle.terrainOverrideSlots.get(assetId)
        const row = slot === undefined ? TERRAIN_ATLAS_ROWS.get(terrainId) ?? 0 : -1 - slot
        const textured = bundle.terrainMaterial.map !== null && row !== 0
        const color = onPath ? "#1e40af" : reachable ? "#7dd3fc" : textured ? "#fff" :
          terrainMeta(terrainId)?.color ?? TERRAIN_COLOR_UNKNOWN
        chunk.setColorAt(index, tint(color))
        data.setXY(index, row, onPath ? 0.86 : reachable ? 0.64 : 0)
      }
      data.needsUpdate = true
      if (chunk.instanceColor) chunk.instanceColor.needsUpdate = true
    }
  }, [flatColor])

  return { gridRef, topListRef, columnTop, surfaceTop, applyMovementColors }
}

type TerrainOptions = GridDimensions & Pick<Map3DViewProps, "grid" | "blockLayout" | "tileOverrides" |
  "assetSources" | "movementCosts" | "movementPath"> & { lazy: boolean }

export function useMap3DTerrain(
  bundleRef: SceneRef,
  { topListRef, applyMovementColors }: ReturnType<typeof useMap3DTerrainState>,
  { grid, blockLayout, tileOverrides, assetSources, movementCosts, movementPath, rows, cols, hasGrid, lazy }: TerrainOptions,
) {
  const terrainFacesCache = useRef(new WeakMap<SceneAssetSource, Promise<ImageData | null>>())
  const painted = useRef<{
    grid: typeof grid
    tileOverrides: typeof tileOverrides
    costs: typeof movementCosts
    path: typeof movementPath
    apply: typeof applyMovementColors
  } | null>(null)

  // —— 地形重建（网格/高度变化）——
  useEffect(() => {
    const bundle = bundleRef.current
    if (!bundle || !hasGrid) return
    const previous = bundle.terrain
    const index = terrainIndexFor(grid, blockLayout)
    const { terrain, topList } = buildTerrain(rows, cols, blockLayout, tileOverrides, index, bundle.terrainMaterial, lazy, previous)
    previous?.dispose()
    bundle.terrain = terrain
    topListRef.current = topList
    bundle.world.add(terrain)
    // 编辑时一次补齐当前可见区域，避免笔刷落下后整幅地图重新逐帧出现。
    if (lazy && previous) terrain.loadVisible(bundle.camera, undefined, true)
  }, [grid, blockLayout, tileOverrides, hasGrid, rows, cols, lazy])

  // 高度编辑只给新分块着色，路径预览只刷新新旧路径有差异的分块。
  useEffect(() => {
    const terrain = bundleRef.current?.terrain
    if (!terrain) return
    const last = painted.current
    painted.current = { grid, tileOverrides, costs: movementCosts, path: movementPath, apply: applyMovementColors }
    if (!last || last.grid !== grid || last.tileOverrides !== tileOverrides ||
        last.costs !== movementCosts || last.apply !== applyMovementColors) {
      applyMovementColors()
      return
    }
    const dirty = new Set(terrain.children.filter(chunk => !chunk.instanceColor))
    const markChanges = (from?: ReadonlySet<string>, to?: ReadonlySet<string>) => {
      if (!from || from === to) return
      for (const key of from) {
        if (to?.has(key)) continue
        const [x, y] = key.split(",").map(Number)
        for (const chunk of terrain.chunksAt(x, y) ?? []) dirty.add(chunk)
      }
    }
    markChanges(last.path, movementPath)
    markChanges(movementPath, last.path)
    if (dirty.size) applyMovementColors([...dirty])
  }, [grid, blockLayout, tileOverrides, hasGrid, rows, cols, lazy, applyMovementColors, movementCosts, movementPath])

  const terrainOverrideIds = useMemo(() => JSON.stringify([...new Set(tileOverrides.values())].sort()), [tileOverrides])
  useEffect(() => {
    const bundle = bundleRef.current
    if (!bundle || !assetSources) return
    let cancelled = false
    const size = atlasLayout.tileSize
    const stripWidth = size * atlasLayout.columns
    const columns = Math.min(16, Math.floor(bundle.renderer.capabilities.maxTextureSize / stripWidth))
    if (columns < 1) return
    const capacity = columns * Math.floor(bundle.renderer.capabilities.maxTextureSize / size)
    const sources = (JSON.parse(terrainOverrideIds) as string[]).flatMap((id) => {
      const source = assetSources.get(id)
      return source ? [{ id, source }] : []
    }).slice(0, capacity)
    void Promise.all(sources.map(async ({ id, source }) => {
      let pending = terrainFacesCache.current.get(source)
      if (!pending) {
        pending = loadTerrainFaces(source, size)
        terrainFacesCache.current.set(source, pending)
      }
      try {
        const faces = await pending
        return faces ? [{ id, faces }] : []
      } catch (error) {
        terrainFacesCache.current.delete(source)
        console.warn(`[Map3DView] 方块贴图加载失败：${id}`, error)
        return []
      }
    })).then((images) => {
      if (cancelled || bundleRef.current !== bundle) return
      const tiles = images.flat()
      bundle.terrainOverrides.texture.value?.dispose()
      bundle.terrainOverrides.texture.value = null
      bundle.terrainOverrideSlots.clear()
      if (tiles.length > 0) {
        const canvas = document.createElement("canvas")
        const slotsPerRow = Math.min(columns, tiles.length)
        canvas.width = slotsPerRow * stripWidth
        canvas.height = Math.ceil(tiles.length / slotsPerRow) * size
        const context = canvas.getContext("2d")
        if (context) {
          tiles.forEach(({ id, faces }, slot) => {
            const left = (slot % slotsPerRow) * stripWidth, top = Math.floor(slot / slotsPerRow) * size
            context.putImageData(faces, left, top)
            if (id === "amber_stone_stair_x" || id === "amber_stone_stair_y") {
              // 取顶面石材的明面，避免每一级重复绘制原图的两道假台阶。
              context.imageSmoothingEnabled = false
              for (let face = columns - 1; face >= 0; face--) {
                context.drawImage(canvas, left + size * 0.34, top + size * 0.34, size * 0.22, size * 0.22,
                  left + face * size, top, size, size)
              }
            }
            bundle.terrainOverrideSlots.set(id, slot)
          })
          const texture = new THREE.CanvasTexture(canvas)
          configureTerrainAtlasTexture(texture)
          bundle.terrainOverrides.texture.value = texture
          bundle.terrainOverrides.size.value.set(canvas.width, canvas.height)
        }
      }
      applyMovementColors()
    })
    return () => { cancelled = true }
  }, [hasGrid, assetSources, terrainOverrideIds, applyMovementColors])
}
