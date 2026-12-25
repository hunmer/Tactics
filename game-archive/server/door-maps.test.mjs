import test from "node:test"
import assert from "node:assert/strict"
import { mkdtempSync, rmSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { randomUUID } from "node:crypto"
import { attachDoorMaps } from "./door-maps.mjs"
import { readMapEnvelope, saveMapEnvelope, mapPath } from "./map-storage.mjs"
import { inspectBattlefield } from "../shared/battlefield.mjs"
import { collectReferencedAssetIds } from "./assets.mjs"

test("门往返保存，按 UUID 打包目标草稿，不递归嵌套原图", t => {
  const dir = mkdtempSync(join(tmpdir(), "door-maps-"))
  t.after(() => rmSync(dir, { recursive: true, force: true }))
  const project = randomUUID(), a = randomUUID(), b = randomUUID()
  const door = { id: "main", x: 1, y: 1, arrivalX: 0, arrivalY: 1, targetDoorId: "main" }
  const exterior = { rows: ["...", "..."], doors: [{ ...door, targetMapId: b }] }
  const interior = { rows: ["....", "....", "...."], indoor: true, props: [{ asset_id: "desk", x: 2, y: 2 }],
    doors: [{ ...door, targetMapId: a }] }
  const path = mapPath(dir, project, b)
  saveMapEnvelope(path, { id: b, revision: 1, document: interior })
  assert.deepEqual(readMapEnvelope(path).document, interior)
  attachDoorMaps(exterior, a, dir, project)
  assert.deepEqual(Object.keys(exterior.doorMaps), [b])
  assert.equal(exterior.doorMaps[b].indoor, true)
  assert.equal(exterior.doorMaps[b].rows.length, 3)
  assert.equal(exterior.doorMaps[b].mapType, "scene")
  assert.ok(collectReferencedAssetIds(exterior).has("desk"))
  exterior.doors[0].targetDoorId = "missing"
  assert.throws(() => attachDoorMaps(exterior, a, dir, project), /找不到目标出入口/)
  exterior.doors[0].targetMapId = randomUUID()
  assert.throws(() => attachDoorMaps(exterior, a, dir, project), /目标地图不存在/)
})

test("拒绝非法落点、重复门、断开的建筑引用和非 UUID 目标", () => {
  const door = { id: "side", x: 0, y: 0, arrivalX: 1, arrivalY: 0 }
  const validate = doors => inspectBattlefield({ rows: ["..#"], doors }, { allowEmptySides: true })
  validate([door])
  for (const patch of [{ x: 2 }, { arrivalY: 1 }, { buildingId: "lost" }, { targetDoorId: "side", targetMapId: "../bad" }]) {
    assert.throws(() => validate([{ ...door, ...patch }]))
  }
  assert.throws(() => validate([door, { ...door, id: "other" }]))
})
