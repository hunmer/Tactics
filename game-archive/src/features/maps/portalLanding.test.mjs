import test from "node:test"
import assert from "node:assert/strict"
import { landingAt, landingMap } from "./portalLanding.ts"
import { portalsProblem } from "../../../shared/portal.mjs"

const doc = {
  id: "inn", rows: ["..w..", "....#", "....."],
  portals: [{ id: "exit", label: "回街道", x: 1, y: 2, to: { map: "street", x: 8, y: 4 } }],
  npcUnits: [{ x: 0, y: 1 }], playerUnits: [{ x: 1, y: 1 }],
  buildings: [{ asset_id: "counter", x: 3, y: 0, rotation: 1 }],
  block_layout: { cells: [{ x: 4, y: 2, empty: true }] },
}
const assets = [{ id: "counter", name: "吧台", footprint: { w: 2, h: 1 } }]

test("滚动、放大和非整数宽度下，点击落点与保存后回读相同", () => {
  const map = landingMap(doc, assets)
  for (const rect of [{ left: 100, top: 40, width: 121.5, height: 72.9 }, { left: -45, top: -18, width: 240, height: 144 }]) {
    const point = landingAt(rect.left + .5 * rect.width, rect.top + .8 * rect.height, rect, map)
    assert.deepEqual(point, { x: 2, y: 2 })
    assert.equal(map.reason(point), undefined)
    const portal = { id: "inn", label: "进门", x: 8, y: 4, to: { map: doc.id, ...point } }
    assert.equal(portalsProblem([portal], 10, 10), null)
    assert.deepEqual(JSON.parse(JSON.stringify(portal)).to, { map: "inn", x: 2, y: 2 })
  }
})

test("门口与出生点可选，空洞、水、墙、居民及旋转建筑占地不可选", () => {
  const map = landingMap(doc, assets)
  assert.equal(map.doors.get("1,2"), "回街道")
  assert.equal(map.reason(map.spawn), undefined)
  assert.equal(map.reason({ x: 1, y: 2 }), undefined)
  for (const [x, y] of [[4, 2], [2, 0], [4, 1], [0, 1], [3, 0], [3, 1], [5, 0], [-1, 0]]) {
    assert.ok(map.reason({ x, y }), [x, y].join(","))
  }
  const other = landingMap({ rows: ["....."] }, assets)
  assert.equal(other.doors.size, 0)
  assert.equal(other.reason({ x: 3, y: 0 }), undefined)
})
