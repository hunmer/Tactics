import { isBlockCellEmpty, type BlockLayoutLike } from "../../../shared/battlefield.mjs"
import { LEVEL_HEIGHT_3D as LEVEL, standLevelAt } from "./isoProjection.mjs"
import { tryInspectEditor, type InspectOutcome } from "./shared"
import type { MapRecord } from "./types"

export function indexTerrain(grid: string[][], layout: BlockLayoutLike | undefined) {
  const cols = grid[0]?.length ?? 0
  const tops = new Float64Array(grid.length * cols)
  const empty = new Uint8Array(tops.length)
  for (let y = 0; y < grid.length; y++) {
    for (let x = 0; x < cols; x++) {
      const index = y * cols + x
      tops[index] = (standLevelAt(grid, layout, x, y) - (grid[y][x] === "water" ? 0.5 : 0)) * LEVEL
      empty[index] = Number(isBlockCellEmpty(layout, x, y))
    }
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
