function validPosition(p) {
  return p && [p.x, p.y].every(v => Number.isFinite(v) && v >= 0 && v <= 1)
}

// 旧地图只有坐标和分支。首次保存后用稳定的标注 ID 关联路线，允许同一分支有多个标注。
export function validWorldPoints(points) {
  if (!Array.isArray(points)) return false
  const ids = new Set()
  for (const p of points) {
    if (!validPosition(p) || typeof p.text !== "string" || typeof p.flowId !== "string") return false
    if (p.key === undefined && p.routes === undefined) continue
    if (typeof p.key !== "string" || !p.key || ids.has(p.key)) return false
    ids.add(p.key)
  }
  const pairs = new Set()
  return points.every(p => p.routes === undefined || (Array.isArray(p.routes) && p.routes.every(route => {
    if (!route || !ids.has(route.to) || route.to === p.key || !Array.isArray(route.via) || !route.via.every(validPosition)) return false
    const pair = JSON.stringify([p.key, route.to].sort())
    if (pairs.has(pair)) return false
    pairs.add(pair)
    return true
  })))
}
