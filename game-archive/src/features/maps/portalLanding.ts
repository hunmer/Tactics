import { buildingOccupiedCells, isBlockCellEmpty, isStandableTerrain, terrainGrid, type BuildingFootprint } from "../../../shared/battlefield.mjs"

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

export function landingMap(doc: Destination, assets: Asset[]) {
  const { grid, width, height } = terrainGrid(doc)
  const library = new Map(assets.map(asset => [asset.id, asset]))
  const blocked = new Map<string, string>()
  const doors = new Map(doc.portals?.map(p => [p.x + "," + p.y, p.label]))
  for (const building of doc.buildings ?? []) {
    const id = building.asset_id
    const snapshot = doc.user_assets?.[id]
    // 桥面等通道有自己的可通行格，不能按整栋占地封锁。
    if (snapshot?.render?.interior?.enabled) continue
    const asset = library.get(id)
    const footprint = asset?.footprint ?? snapshot?.render?.footprint
    for (const [x, y] of buildingOccupiedCells(building, footprint && { [id]: footprint })) {
      blocked.set(x + "," + y, asset?.name ?? snapshot?.name ?? "建筑")
    }
  }
  for (const npc of doc.npcUnits ?? []) blocked.set(npc.x + "," + npc.y, "居民")
  function reason({ x, y }: Cell) {
    const tile = grid[y]?.[x]
    if (!tile) return "超出地图"
    if (isBlockCellEmpty(doc.block_layout, x, y)) return "空格"
    if (!isStandableTerrain(tile)) return "不可通行地形"
    return blocked.get(x + "," + y)
  }
  return { grid, width, height, reason, doors, spawn: doc.playerUnits?.[0] }
}

export function landingAt(x: number, y: number, rect: Pick<DOMRect, "left" | "top" | "width" | "height">, map: { width: number; height: number }) {
  return {
    x: Math.floor((x - rect.left) * map.width / rect.width),
    y: Math.floor((y - rect.top) * map.height / rect.height),
  }
}
