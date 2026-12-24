import assert from "node:assert/strict"
import { test } from "node:test"
import { blocked, cardHeight, cardWidth, supportLayout } from "./supportLayout.mjs"

const roles = Array.from({ length: 13 }, (_, i) => ({ id: "role" + i, group: "" }))
const edges = roles.slice(1).map(n => ({ source: roles[0].id, target: n.id }))

test("关系图谱按关联度居中，打乱角色、连线顺序不改变布局", () => {
  const positions = supportLayout(roles, edges)
  assert.deepEqual(positions, supportLayout([...roles].reverse(), [...edges].reverse()))
  const points = [...positions.values()]
  const hub = positions.get(roles[0].id)
  for (const key of ["x", "y"]) {
    const values = points.map(p => p[key])
    assert.ok(hub[key] > Math.min(...values) && hub[key] < Math.max(...values))
  }
})

test("空图、单人和多组图谱的卡片互不重叠，组间留白", () => {
  for (const count of [0, 1, 2, 7, 13, 32, 100]) {
    const nodes = Array.from({ length: count }, (_, i) => ({ id: String(i), group: String(i % 3) }))
    const layout = supportLayout(nodes, [])
    assert.equal(layout.size, count)
    for (const a of nodes) for (const b of nodes) {
      if (a === b) continue
      const p = layout.get(a.id), q = layout.get(b.id)
      assert.ok(Math.abs(p.x - q.x) > cardWidth || Math.abs(p.y - q.y) > cardHeight)
      if (a.group !== b.group) assert.ok(Math.abs(p.x - q.x) > cardWidth)
    }
  }
})

test("连线穿过第三张卡片时需要绕行，延长线上的卡片不影响连线", () => {
  const a = { x: 0, y: 0 }, b = { x: 560, y: 0 }
  assert.ok(blocked(a, b, { x: 280, y: 0 }))
  assert.ok(!blocked(a, b, { x: 280, y: 158 }))
  assert.ok(!blocked(a, b, { x: 840, y: 0 }))
})

test("水平、垂直和跨节点关系均绘制三次曲线，标注避开中间卡片", async () => {
  const { curveRoutes } = await import("./supportCurves.mjs")
  const nodes = [[0,0], [336,0], [672,0], [0,220]].map(([x,y], id) => ({ id, position: { x, y } }))
  const edges = [1,2,3].map(target => ({ source: 0, target, initial: 0, stage_name: "挚友之间" }))
  const routes = curveRoutes(nodes, edges)
  assert.equal(routes.length, edges.length)
  for (const { data } of routes) {
    assert.match(data.path, /^M .+ C /)
    assert.ok(Number.isFinite(data.x) && Number.isFinite(data.y))
  }
  assert.equal(routes[1].sourceHandle, "bottom")
  assert.ok(routes[1].data.y > cardHeight + 14)
  assert.equal(routes[2].sourceHandle, "bottom")
  assert.notEqual(routes[0].data.y, cardHeight / 2)
})
