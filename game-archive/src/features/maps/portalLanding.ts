export { landingMap, type Cell } from "../../../shared/portalLanding.mjs"

export function landingAt(x: number, y: number, rect: Pick<DOMRect, "left" | "top" | "width" | "height">, map: { width: number; height: number }) {
  return {
    x: Math.floor((x - rect.left) * map.width / rect.width),
    y: Math.floor((y - rect.top) * map.height / rect.height),
  }
}
