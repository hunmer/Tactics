import test from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { MAX_PORTALS, PORTAL_KEYS, PORTAL_TARGET_KEYS, portalsProblem } from "./portal.mjs"
import { BattlefieldError, inspectBattlefield } from "./battlefield.mjs"

const door = (patch = {}) => ({ id: "door", label: "进入酒馆", x: 1, y: 0, to: { map: "in_tavern", x: 3, y: 4 }, ...patch })

test("字段与上限和 Godot scene_portals.gd 对齐", () => {
  const godot = readFileSync(new URL("../../game/scripts/core/scene_portals.gd", import.meta.url), "utf8")
  const list = (name) => godot.match(new RegExp(`^const ${name}: Array\\[String\\] = \\[(.*)\\]$`, "m"))[1]
    .split(",").map((s) => s.trim().replaceAll('"', ""))
  assert.deepEqual([...PORTAL_KEYS], list("KEYS"))
  assert.deepEqual([...PORTAL_TARGET_KEYS], list("TARGET_KEYS"))
  assert.equal(Number(godot.match(/^const MAX_PORTALS := (\d+)$/m)[1]), MAX_PORTALS)
})

test("缺省与合法入口通过，坏条目给出路径", () => {
  assert.equal(portalsProblem(undefined, 4, 4), null)
  assert.equal(portalsProblem([door()], 4, 4), null)
  const path = (value) => portalsProblem(value, 4, 4)?.path
  assert.equal(path({}), "portals")
  assert.equal(path([null]), "portals[0]")
  assert.equal(path([door({ id: " " })]), "portals[0].id")
  assert.equal(path([door({ label: "" })]), "portals[0].label")
  assert.equal(path([door({ x: 4 })]), "portals[0].x")
  assert.equal(path([door({ y: -1 })]), "portals[0].y")
  assert.equal(path([door({ extra: 1 })]), "portals[0].extra")
  assert.equal(path([door({ to: { map: "a", x: 0.5, y: 0 } })]), "portals[0].to.x")
  assert.equal(path([door({ to: { map: "a", x: 0, y: 0, z: 0 } })]), "portals[0].to.z")
  assert.equal(path([door(), door({ x: 2 })]), "portals[1].id")
  assert.equal(path([door(), door({ id: "other" })]), "portals[1].x")
})

test("地图保存校验会拒绝坏入口", () => {
  const document = {
    rows: ["....", "...."],
    playerUnits: [{ class: "swordsman", x: 0, y: 0 }], enemyUnits: [{ class: "soldier", x: 3, y: 1 }],
  }
  assert.doesNotThrow(() => inspectBattlefield({ ...document, portals: [door()] }))
  assert.throws(() => inspectBattlefield({ ...document, portals: [door({ x: 9 })] }),
    (error) => error instanceof BattlefieldError && error.path === "portals[0].x")
})
