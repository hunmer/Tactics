import { blocked, cardHeight, cardWidth, horizontal } from "./supportLayout.mjs"

const w = cardWidth / 2, h = cardHeight / 2

// 节点等宽高，坐标按左上角计算，曲线端点取卡片边缘。
function route(a, b, points) {
  const across = horizontal(a, b)
  const direction = across ? Math.sign(b.x - a.x) : Math.sign(b.y - a.y)
  const bypass = points.some(p => p !== a && p !== b && blocked(a, b, p))
  const sign = bypass ? 1 : direction
  const reverse = bypass ? sign : -sign
  const port = s => across !== bypass ? (s > 0 ? "right" : "left") : (s > 0 ? "bottom" : "top")
  const anchor = (p, s) => across !== bypass ? [p.x + w + s*w, p.y + h] : [p.x + w, p.y + h + s*h]
  const [x, y] = anchor(a, sign), [u, v] = anchor(b, reverse)
  const dx = u - x, dy = v - y
  const bend = bypass ? 72 : 32
  const cx = across ? 0 : bend, cy = across ? (bypass ? bend : -bend) : 0
  const ax = x + dx * 0.35 + cx, ay = y + dy * 0.35 + cy
  const bx = u - dx * 0.35 + cx, by = v - dy * 0.35 + cy
  const path = "M " + [x,y] + " C " + [ax,ay,bx,by,u,v]
  const at = t => {
    const s = 1 - t
    const cubic = (a,b,c,d) => s**3*a + 3*s*s*t*b + 3*s*t*t*c + t**3*d
    return { x: cubic(x,ax,bx,u), y: cubic(y,ay,by,v) }
  }
  return { sourceHandle: port(sign), targetHandle: port(reverse), path, at }
}

export function curveRoutes(nodes, edges) {
  const points = nodes.map(n => n.position)
  const index = new Map(nodes.map(n => [n.id, n.position]))
  const labels = []
  const result = []
  // 短边可用空间少，优先分配。长边可沿曲线移动以避开已放置的标注。
  const routes = edges.map((edge, i) => {
    const { at, path, sourceHandle, targetHandle } = route(index.get(edge.source), index.get(edge.target), points)
    const width = Math.min(122, 44 + 12 * (edge.stage_name?.trim().length || 5) + 7 * String(edge.initial).length)
    const free = p => points.every(n => Math.abs(p.x - n.x - w) > w + width / 2 + 2 || Math.abs(p.y - n.y - h) > h + 16)
    const candidates = [0.5, 0.4, 0.6, 0.32, 0.68, 0.24, 0.76, 0.15, 0.85, 0.45, 0.55, 0.28, 0.72].map(at).filter(free)
    return { i, candidates, path, sourceHandle, targetHandle, width, center: at(0.5) }
  })
  for (const r of routes.sort((a, b) => a.candidates.length - b.candidates.length)) {
    const { width, path, sourceHandle, targetHandle } = r
    const available = p => labels.every(l => Math.abs(p.x - l.x) > (width + l.width) / 2 + 3 || Math.abs(p.y - l.y) > 31)
    const point = r.candidates.find(available) ?? r.candidates[0] ?? r.center
    labels.push({ ...point, width })
    result[r.i] = { sourceHandle, targetHandle, data: { path, x: point.x, y: point.y } }
  }
  return result
}
