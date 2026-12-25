import type { BlockLayoutLike } from "../../../shared/battlefield.mjs"
import { LEVEL_HEIGHT_3D as LEVEL, standLevelAt } from "./isoProjection.mjs"
import { tryInspectEditor, type InspectOutcome } from "./shared"
import type { MapRecord } from "./types"

export function indexTerrain(grid: string[][], layout: BlockLayoutLike | undefined) {
  const cols = grid[0]?.length ?? 0
  const tops = new Float64Array(grid.length * cols)
  const empty = new Uint8Array(tops.length)
  const base = typeof layout?.default_z === "number" ? layout.default_z : 0
  for (let y = 0; y < grid.length; y++) {
    for (let x = 0; x < cols; x++) {
      const index = y * cols + x
      const z = layout ? base : standLevelAt(grid, layout, x, y)
      tops[index] = (z - (grid[y][x] === "water" ? 0.5 : 0)) * LEVEL
    }
  }
  // 直接写行优先索引，避免每次拖动高度时为全图构造字符串坐标表。
  // 与 blockLayoutLevelAt 一致，重复坐标以第一项为准。
  const cells = layout?.cells
  if (Array.isArray(cells)) for (let i = cells.length - 1; i >= 0; i--) {
    const cell = cells[i]
    if (!Number.isInteger(cell?.x) || !Number.isInteger(cell?.y)) continue
    const { x, y } = cell
    if (x < 0 || x >= cols || y < 0 || y >= grid.length) continue
    const index = y * cols + x
    tops[index] = ((cell.z ?? base) - (grid[y][x] === "water" ? 0.5 : 0)) * LEVEL
    empty[index] = Number(cell.empty === true)
  }
  return { tops, empty }
}

export type TerrainIndex = ReturnType<typeof indexTerrain>

export function prepareMap(record: MapRecord) {
  const document = record.document as { block_layout?: BlockLayoutLike }
  const inspect = tryInspectEditor(document)
  const terrain = inspect.ok ? indexTerrain(inspect.grid, document.block_layout) : undefined
  return { record, inspect, terrain }
}

// 文档不可变。只复用与这次解析完全匹配的快照，编辑或移动预览后的新布局另算。
export const loadedInspections = new WeakMap<object, InspectOutcome>()
export const terrainByGrid = new WeakMap<string[][], { layout?: BlockLayoutLike; index: TerrainIndex }>()

export function terrainIndexFor(grid: string[][], layout: BlockLayoutLike | undefined) {
  const cached = terrainByGrid.get(grid)
  if (cached && cached.layout === layout) return cached.index
  return indexTerrain(grid, layout)
}
