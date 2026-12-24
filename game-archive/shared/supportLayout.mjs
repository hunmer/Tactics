// 先分组占位，再在组内交换位置，优先避免连线穿过角色，其次减少交叉和总长度。
export const cardWidth = 208
export const cardHeight = 96
const stepX = 336
const stepY = 200

function slots(count) {
  const cols = Math.ceil(Math.sqrt(count))
  const rows = Math.ceil(count / cols)
  const result = []
  for (let row = 0; row < rows; row++) {
    const size = Math.floor((row + 1) * count / rows) - Math.floor(row * count / rows)
    for (let col = 0; col < size; col++) {
      result.push({
        x: (col - (size - 1) / 2) * stepX + (size % 2 === row % 2 ? 0 : stepX / 2),
        y: (row - (rows - 1) / 2) * stepY,
      })
    }
  }
  return result
}

function side(a, b, p) {
  return (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)
}

// 与画布四向锚点一致，按实际连线而非中心连线检测遮挡。
export function horizontal(a, b) {
  return Math.abs(b.x - a.x) > Math.abs(b.y - a.y) * 1.25
}

export function blocked(a, b, p) {
  const x = horizontal(a, b) ? Math.sign(b.x - a.x) * cardWidth / 2 : 0
  const y = x ? 0 : Math.sign(b.y - a.y) * cardHeight / 2
  const start = { x: a.x + x, y: a.y + y }
  const end = { x: b.x - x, y: b.y - y }
  const w = cardWidth / 2 + 8, h = cardHeight / 2 + 8
  if (p.x < Math.min(start.x, end.x) - w || p.x > Math.max(start.x, end.x) + w
    || p.y < Math.min(start.y, end.y) - h || p.y > Math.max(start.y, end.y) + h) return false
  return Math.abs(side(start, end, p)) <= w * Math.abs(end.y - start.y) + h * Math.abs(end.x - start.x)
}

function cost(points, pairs) {
  let score = 0
  for (let i = 0; i < pairs.length; i++) {
    const [u, v] = pairs[i]
    const a = points[u], b = points[v]
    const dx = (b.x - a.x) / stepX, dy = (b.y - a.y) / stepY
    score += dx * dx + dy * dy
    for (const p of points) {
      if (p === a || p === b) continue
      if (blocked(a, b, p)) score += 200
    }
    for (let j = 0; j < i; j++) {
      const [s, t] = pairs[j]
      const c = points[s], d = points[t]
      if (side(a, b, c) * side(a, b, d) < 0 && side(c, d, a) * side(c, d, b) < 0) score += 12
    }
  }
  return score
}

export function supportLayout(nodes, edges) {
  const degree = new Map(nodes.map(n => [n.id, 0]))
  for (const e of edges) {
    for (const id of [e.source, e.target]) degree.set(id, (degree.get(id) ?? 0) + 1)
  }
  const ordered = [...nodes].sort((a, b) => a.group.localeCompare(b.group, "zh") ||
    degree.get(b.id) - degree.get(a.id) || a.id.localeCompare(b.id, "en"))
  const index = new Map(ordered.map((n, i) => [n.id, i]))
  const pairs = edges.map(e => [index.get(e.source), index.get(e.target)])
  const points = []
  let offset = 0
  const radius = p => (p.x / stepX) ** 2 + (p.y / stepY) ** 2
  for (const group of new Set(ordered.map(n => n.group))) {
    const block = slots(ordered.filter(n => n.group === group).length).sort((a, b) => radius(a) - radius(b))
    const left = Math.min(...block.map(p => p.x))
    for (const p of block) points.push({ x: offset + p.x - left, y: p.y })
    offset += Math.max(...block.map(p => p.x)) - left + stepX + 60
  }
  // 大图直接采用按度数排列的网格，限制编辑器主线程的计算量。
  if (points.length <= 32 && pairs.length <= 64) {
    const start = points.slice()
    let winner = Infinity
    const tries = points.length <= 16 && pairs.length <= 32 ? 12 : 1
    for (let k = 0; k < tries; k++) {
      const candidate = start.slice()
      // 固定起点轮换，避免在首个局部最优布局停下。
      for (let i = 0; i < candidate.length; i++) {
        const j = (i + k * (i + 1)) % candidate.length
        if (ordered[i].group === ordered[j].group) swap(candidate, i, j)
      }
      const score = improve(candidate, ordered, pairs)
      if (score < winner) {
        winner = score
        points.splice(0, points.length, ...candidate)
      }
    }
  }
  return new Map(ordered.map((n, i) => [n.id, points[i]]))
}

function swap(points, i, j) {
  const tmp = points[i]
  points[i] = points[j]
  points[j] = tmp
}

function improve(points, ordered, pairs) {
  let best = cost(points, pairs)
  for (let pass = 0; pass < 6; pass++) {
    const before = best
    for (let i = 0; i < points.length; i++) {
      for (let j = 0; j < i; j++) {
        if (ordered[i].group !== ordered[j].group) continue
        swap(points, i, j)
        const score = cost(points, pairs)
        if (score < best - 0.001) best = score
        else swap(points, i, j)
      }
    }
    if (before === best) break
  }
  return best
}
