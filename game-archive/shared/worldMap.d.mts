export type Position = { x: number; y: number }
export type WorldPoint = Position & {
  key?: string
  text: string
  flowId: string
  routes?: { to: string; via: Position[] }[]
}
export function validWorldPoints(points: unknown): points is WorldPoint[]
