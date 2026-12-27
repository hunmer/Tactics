import assert from "node:assert/strict"
import { readMapEnvelope } from "../../../../game-archive/server/map-storage.mjs"
import { join } from "node:path"
import test from "node:test"
import { BUILTIN_PROJECT_ROOT } from "../../../../game-archive/game-paths.mjs"
import { place, say, story, validateStages } from "./stage_builder.mjs"

function fixture() {
  const steps = [place("hero", null), place("guard", [2, 3]), ...Array.from({ length: 6 }, (_, i) => say(i))]
  return { playerUnits: [{ name: "主角" }], npcUnits: [{ name: "守卫" }, { name: "守卫" }],
    cutscenes: [story("intro", "序章", "ch00", "ch00_prologue_ritual", { hero: "@leader", guard: "守卫#1" }, steps)] }
}

test("已发布的序章和第一章可从每一幕独立开始", () => {
  for (const id of ["1f6a0c52-7b0e-4d0a-9c1e-5a3d00c0a100", "1f6a0c52-7b0e-4d0a-9c1e-5a3d00c0a101"]) {
    const { document } = readMapEnvelope(join(BUILTIN_PROJECT_ROOT, "maps", id, "info.json"))
    validateStages(document)
  }
  validateStages(fixture())
})

test("普通剧场可用电影黑边和单独一句对白", () => {
  validateStages({ cutscenes: [{ id: "x", trigger: "manual", steps: [
    { op: "cinematic", on: true }, { op: "say", actor: "narrator", text: "出发" },
  ] }] })
})

for (const [label, mutate, message] of [
  ["错章", cut => { cut.captions.chapter = "ch01" }, /章节/],
  ["演员编号越界", cut => { cut.cast.guard = "守卫#2" }, /找不到演员/],
  ["主角缺席却没有退场", cut => cut.steps.shift(), /place/],
  ["缺句", cut => cut.steps.pop(), /台词行数/],
  ["重句", cut => cut.steps.push(say(5)), /say\(6\)/],
  ["乱序", cut => cut.steps.splice(2, 2, say(1), say(0)), /say\(0\)/],
  ["黑边", cut => cut.steps.push({ op: "cinematic", on: true }), /黑边/],
]) {
  test("拒绝" + label, () => {
    const doc = fixture()
    mutate(doc.cutscenes[0])
    assert.throws(() => validateStages(doc), message)
  })
}
