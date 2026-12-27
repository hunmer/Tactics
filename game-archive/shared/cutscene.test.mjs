import test from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { fileURLToPath } from "node:url"
import {
  CUTSCENE_OPS,
  CUTSCENE_WEATHERS,
  cutsceneActorKeys,
  cutsceneProblem,
  cutscenesProblem,
  cutsceneTemplate,
  matchCutsceneUnit,
  missingCutsceneActors,
  stepProblem,
} from "./cutscene.mjs"
import { inspectBattlefield } from "./battlefield.mjs"

const GREYSTONE = new URL(
  "../game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/maps/d4d35c80-4afa-4359-9e30-0d0f74e5cd88/",
  import.meta.url,
)
const readJson = (name) => JSON.parse(readFileSync(fileURLToPath(new URL(name, GREYSTONE)), "utf8"))

test("指令和天气白名单与 Godot cutscene_script.gd 对齐", () => {
  const godot = readFileSync(fileURLToPath(new URL("../../game/scripts/story/cutscene_script.gd", import.meta.url)), "utf8")
  const ops = godot.match(/^const OPS: Array\[String\] = (\[.*\])$/m)
  const weathers = godot.match(/^const WEATHERS: Array\[String\] = (\[.*\])$/m)
  assert.deepEqual(CUTSCENE_OPS, JSON.parse(ops[1]))
  assert.deepEqual(CUTSCENE_WEATHERS, JSON.parse(weathers[1]))
})

test("缺省合法、非数组与重复 id 拒绝", () => {
  assert.equal(cutscenesProblem(undefined), null)
  assert.deepEqual(cutscenesProblem({}), { message: "\"cutscenes\" 必须是数组", path: "cutscenes" })
  const dup = cutscenesProblem([{ id: "a", steps: [] }, { id: "a", steps: [] }])
  assert.equal(dup.path, "cutscenes[1].id")
})

test("合法剧场：全部 op", () => {
  assert.equal(cutsceneProblem({
    id: "a", title: "t", trigger: "on_enter", captions: { chapter: "ch02", scene: "s" }, cast: { hero: "@leader" },
    steps: [
      { op: "cinematic", on: true },
      { op: "camera", focus: [1, 2], seconds: 0.5 },
      { op: "follow", actor: null },
      { op: "move", actor: "hero", to: "npc_noble", async: true, run: false },
      { op: "face", actor: "hero", to: [3, 3] },
      { op: "say", line: 0, emote: "alert" },
      { op: "say", actor: "hero", text: "你好", style: "box" },
      { op: "wait", seconds: 1 },
      { op: "join" },
    ],
  }), null)
})

test("步骤错误带精确路径", () => {
  const cases = [
    [{ op: "teleport" }, "op"],
    [{ op: "cinematic", on: "yes" }, "on"],
    [{ op: "camera", focus: [-1, 0] }, "focus"],
    [{ op: "move", actor: "a", to: [1, 1], fly: true }, "fly"],
    [{ op: "say", line: 0, text: "x" }, ""],
    [{ op: "say", text: "无说话人" }, "actor"],
    [{ op: "say", actor: "a", text: "x", emote: "bad" }, "emote"],
    [{ op: "say", actor: "a", text: "x", style: "shout" }, "style"],
    [{ op: "wait", seconds: 99 }, "seconds"],
    [{ op: "place", actor: "a" }, "to"],
    [{ op: "place", actor: "a", to: "b" }, "to"],
    [{ op: "weather", mode: "storm" }, "mode"],
    [{ op: "weather", mode: "fog", level: 0 }, "level"],
    [{ op: "weather", mode: "sandstorm", level: 6 }, "level"],
    [{ op: "weather", mode: "clear", level: 3 }, "level"],
    [{ op: "weather", mode: "rain", level: 1.5 }, "level"],
    [{ op: "weather", mode: "snow", level: "2" }, "level"],
  ]
  for (const [step, path] of cases) {
    const found = stepProblem(step)
    assert.ok(found, JSON.stringify(step))
    assert.equal(found.path, path, JSON.stringify(step))
  }
  assert.equal(stepProblem({ op: "say", line: 0 }).path, "line", "line 需要 captions")
  assert.equal(stepProblem({ op: "say", line: 0 }, true), null)
  const nested = cutscenesProblem([{ id: "a", steps: [{ op: "join" }, { op: "wait" }] }])
  assert.equal(nested.path, "cutscenes[0].steps[1].seconds")
})

test("章回剧场要求绑定幕，出退场和天气步骤合法", () => {
  const steps = [
    { op: "place", actor: "a", to: null }, { op: "place", actor: "a", to: [2, 3] },
    { op: "weather", mode: "snow" }, { op: "weather", mode: "fog" },
    { op: "weather", mode: "sandstorm" },
    { op: "weather", mode: "rain", level: 1 }, { op: "weather", mode: "snow", level: 5 },
    { op: "weather", mode: "fog", level: 1 }, { op: "weather", mode: "sandstorm", level: 5 },
  ]
  assert.equal(cutscenesProblem([{ id: "a", trigger: "story", captions: { chapter: "ch", scene: "s" }, steps }]), null)
  assert.equal(cutsceneProblem({ id: "a", trigger: "story", steps }).path, "captions")
})

test("单位引用与 Godot match_unit 同口径", () => {
  const units = [
    { name: "队长", characterId: "hero_c" },
    { name: "大娘", asset_id: "npc_refugee" },
    { name: "妇人", asset_id: "npc_refugee" },
  ]
  assert.equal(matchCutsceneUnit(units, "npc_refugee").name, "大娘")
  assert.equal(matchCutsceneUnit(units, "npc_refugee#1").name, "妇人")
  assert.equal(matchCutsceneUnit(units, "npc_refugee#2"), null)
  assert.equal(matchCutsceneUnit(units, "hero_c").name, "队长")
  assert.equal(matchCutsceneUnit(units, "妇人").name, "妇人")
})

test("演员键收集与缺席提示", () => {
  const cutscene = { cast: { hero: "@leader", npc: "npc_noble" }, steps: [
    { op: "move", actor: "hero", to: "npc" }, { op: "face", actor: "ghost", to: [1, 1] }, { op: "camera", focus: "npc_guard" },
  ] }
  assert.deepEqual(cutsceneActorKeys(cutscene), ["hero", "npc", "ghost", "npc_guard"])
  assert.deepEqual(missingCutsceneActors(cutscene, { npcUnits: [{ asset_id: "npc_noble" }] }), ["ghost", "npc_guard"])
})

test("模板合法且引用首位居民", () => {
  const document = { npcUnits: [{ asset_id: "npc_innkeeper" }] }
  const template = cutsceneTemplate("new_1", document)
  assert.equal(cutsceneProblem(template), null)
  assert.equal(template.cast.npc, "npc_innkeeper")
  assert.deepEqual(missingCutsceneActors(template, document), [])
  assert.equal(cutsceneProblem(cutsceneTemplate("empty", {})), null)
})

test("战场校验拒绝坏剧场，真实灰石关驿站地图通过", () => {
  const document = { ...readJson("info.json").document, ...readJson("blocks.json") }
  assert.equal(document.cutscenes.length, 2)
  inspectBattlefield(document, { allowEmptySides: true })
  for (const cutscene of document.cutscenes) {
    assert.deepEqual(missingCutsceneActors(cutscene, document), [], cutscene.id)
  }
  assert.throws(
    () => inspectBattlefield({ ...document, cutscenes: [{ id: "x", steps: [{ op: "wait" }] }] }, { allowEmptySides: true }),
    (error) => error.name === "BattlefieldError" && error.path === "cutscenes[0].steps[0].seconds",
  )
})
