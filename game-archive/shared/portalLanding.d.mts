import type { buildingOccupiedCells, BuildingFootprint } from "./battlefield.mjs"

export type Cell = { x: number; y: number }
type Building = Parameters<typeof buildingOccupiedCells>[0]
type Asset = { id: string; name: string; footprint?: BuildingFootprint }
type Destination = {
  buildings?: Building[]
  block_layout?: object
  npcUnits?: Cell[]
  playerUnits?: Cell[]
  portals?: (Cell & { label: string })[]
  user_assets?: Record<string, { name?: string; render?: { footprint?: BuildingFootprint; interior?: { enabled?: boolean } } }>
}

export function landingMap(doc: Destination, assets: Asset[]): {
  grid: string[][]
  width: number
  height: number
  reason(cell: Cell): string | undefined
  doors: Map<string, string>
  spawn: Cell | undefined
}
