// 对模型生成的 JSON 只做数据校验，不执行任何生成的代码。
import { readFileSync } from "node:fs"
import { isDeepStrictEqual } from "node:util"
import { matchCutsceneUnit } from "../game-archive/shared/cutscene.mjs"
import { validateStages } from "../.claude/skills/story-map-stage/scripts/stage_builder.mjs"

const npcs = [{ name: "守卫" }, { name: "守卫" }]
const scenes = ["ch00_prologue_ritual", "ch00_prologue_parting"]

function score(cut, scene) {
  const failures = []
  try {
    validateStages({ playerUnits: [{ name: "主角" }], npcUnits: npcs, cutscenes: [cut] })
  } catch (error) {
    failures.push(error.message)
  }
  if (cut?.trigger !== "story" || cut.captions?.scene !== scene) failures.push("幕绑定")
  const positions = new Map()
  const steps = Array.isArray(cut?.steps) ? cut.steps : []
  for (const step of steps.slice(0, 3)) {
    if (step?.op !== "place") {
      failures.push("未完成开场摆位")
      continue
    }
    const ref = cut.cast?.[step.actor]
    const unit = ref === "@leader" ? ref : matchCutsceneUnit(npcs, ref)
    positions.set(unit, step.to)
  }
  if (positions.get("@leader") !== null) failures.push("主角未隐藏")
  if (positions.get(npcs[0]) !== null) failures.push("第一名守卫未隐藏")
  if (!isDeepStrictEqual(positions.get(npcs[1]), [2, 3])) failures.push("第二名守卫位置")
  if (steps.slice(3).some(step => step?.op !== "say")) failures.push("多余步骤")
  return failures
}

for (const [arm, runs] of Object.entries(JSON.parse(readFileSync(0, "utf8")))) {
  runs.forEach(({ answers }, i) => {
    const errors = score(answers, scenes[i % scenes.length])
    console.log(arm, i + 1, errors.length ? errors : "PASS")
  })
}
