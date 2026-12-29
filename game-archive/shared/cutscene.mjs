// cutscene.mjs — 地图剧场（cutscenes）共享 schema：Web 端严格校验 + 编辑器辅助。
// 与 Godot game/scripts/story/cutscene_script.gd 是同一契约的两端实现（改字段两边同步，
// 各自跑测试）。本端严格：任一问题即拒绝保存（返回 { message, path }）；Godot 端宽容：
// 坏剧场/坏步骤丢弃并 warning，不阻断场景。
//
// 地图文档顶层可选 `cutscenes`：
//   [{ id, title?, trigger?: "manual"|"on_enter"|"story", captions?: { chapter, scene },
//      cast?: { 角色键: 单位引用 }, steps: [{ op, ... }] }]
// trigger=story：章回流程播到 captions 指定的幕时在这张地图上演出，台词默认走底部对话框。
// 单位引用："@leader"（场景主角）或单位 asset_id / characterId / 显示名，可带 "#n"（0 起）。
// 步骤 op：
//   cinematic { on: bool }                       黑边 + 隐藏 HUD
//   camera    { focus: 演员|[x,y], seconds? }    镜头移到演员/格子（默认 0.6 秒）
//   follow    { actor: 演员|null }               镜头持续跟随演员；null 停止跟随
//   move      { actor, to: [x,y]|演员, async?, run? }  寻路走到格子或演员身旁
//   face      { actor, to: 演员|[x,y] }          转向
//   say       { line: n | text, actor?, style?: "bubble"|"box" }  line 引用 captions 幕第 n 行
//   wait      { seconds }
//   join      {}                                  等待所有 async 走位结束
//   place     { actor, to: [x,y]|null }           直接落位（出场）；null 退场
//   weather   { mode, level? }                    切换天气，除晴天外可设 1..5 级（默认 3）
// 纯表现数据：不参与任何确定性哈希与随机种子。

export const CUTSCENE_OPS = Object.freeze(["cinematic", "camera", "follow", "move", "face", "say", "wait", "join", "place", "weather"])
export const CUTSCENE_TRIGGERS = Object.freeze(["manual", "on_enter", "story"])
export const CUTSCENE_WEATHERS = Object.freeze(["clear", "rain", "snow", "fog", "sandstorm"])
export const CUTSCENE_STYLES = Object.freeze(["bubble", "box"])
export const LEADER_REF = "@leader"
/** say.actor 写 "narrator" = 自写旁白（对话框、无说话人名），不是地图单位。 */
export const NARRATOR_REF = "narrator"
export const MAX_CUTSCENES = 64
export const MAX_STEPS = 500
export const MAX_TEXT = 400
export const MAX_REF = 64
export const MAX_SECONDS = 30

const STEP_KEYS = Object.freeze({
  cinematic: ["on"],
  camera: ["focus", "seconds"],
  follow: ["actor"],
  move: ["actor", "to", "async", "run"],
  face: ["actor", "to"],
  say: ["line", "text", "actor", "style", "emote", "gesture"],
  wait: ["seconds"],
  join: [],
  place: ["actor", "to"],
  weather: ["mode", "level"],
})
const CUTSCENE_KEYS = Object.freeze(["id", "title", "trigger", "captions", "cast", "steps"])

const isObject = (value) => value !== null && typeof value === "object" && !Array.isArray(value)
const isRef = (value) => typeof value === "string" && value.trim().length > 0 && value.length <= MAX_REF
const isCell = (value) => Array.isArray(value) && value.length === 2 &&
  value.every((n) => Number.isSafeInteger(n) && n >= 0)
const isTarget = (value) => isRef(value) || isCell(value)
const isSeconds = (value) => typeof value === "number" && Number.isFinite(value) && value >= 0 && value <= MAX_SECONDS
const problem = (message, path) => ({ message, path })

export function supportsWeatherLevel(mode) {
  return mode !== "clear" && CUTSCENE_WEATHERS.includes(mode)
}

/** 地图、关卡和剧场共用等级规则。省略时由游戏应用默认值。 */
export function weatherLevelError(mode, level) {
  if (level === undefined) return null
  if (!supportsWeatherLevel(mode)) return "设置天气等级前请选择雨天、雪天、迷雾或沙尘暴"
  return Number.isInteger(level) && level >= 1 && level <= 5 ? null : "天气等级必须是 1 到 5 的整数"
}

/** cutscenes 整体校验：合法返回 null，否则 { message, path }（path 相对文档根）。 */
export function cutscenesProblem(value) {
  if (value === undefined) return null
  if (!Array.isArray(value)) return problem("\"cutscenes\" 必须是数组", "cutscenes")
  if (value.length > MAX_CUTSCENES) return problem(`剧场最多 ${MAX_CUTSCENES} 个`, "cutscenes")
  const seen = new Set()
  for (let i = 0; i < value.length; i++) {
    const found = cutsceneProblem(value[i])
    if (found) return problem(found.message, `cutscenes[${i}]${found.path ? "." + found.path : ""}`)
    if (seen.has(value[i].id)) return problem(`剧场 id 重复："${value[i].id}"`, `cutscenes[${i}].id`)
    seen.add(value[i].id)
  }
  return null
}

/** 单个剧场校验：合法返回 null，否则 { message, path }（path 相对该剧场）。 */
export function cutsceneProblem(cutscene) {
  if (!isObject(cutscene)) return problem("剧场必须是对象", "")
  for (const key of Object.keys(cutscene)) {
    if (!CUTSCENE_KEYS.includes(key)) return problem(`未知字段 "${key}"`, key)
  }
  if (typeof cutscene.id !== "string" || !cutscene.id.trim() || cutscene.id.length > 128) {
    return problem("id 必须是 1..128 字的字符串", "id")
  }
  if (cutscene.title !== undefined && typeof cutscene.title !== "string") return problem("title 必须是字符串", "title")
  if (cutscene.trigger !== undefined && !CUTSCENE_TRIGGERS.includes(cutscene.trigger)) {
    return problem(`trigger 只支持 ${CUTSCENE_TRIGGERS.join("/")}`, "trigger")
  }
  const captions = cutscene.captions
  if (captions !== undefined) {
    if (!isObject(captions) || !isRef(captions.chapter) || typeof captions.scene !== "string" || !captions.scene.trim() ||
        Object.keys(captions).some((key) => key !== "chapter" && key !== "scene")) {
      return problem("captions 必须是 { chapter, scene }", "captions")
    }
  }
  if (cutscene.trigger === "story" && captions === undefined) return problem("章回剧场需要指定 captions 幕", "captions")
  if (cutscene.cast !== undefined) {
    if (!isObject(cutscene.cast)) return problem("cast 必须是对象（角色键 → 单位引用）", "cast")
    for (const [key, ref] of Object.entries(cutscene.cast)) {
      if (!isRef(key) || !isRef(ref)) return problem(`cast 的键与值必须是 1..${MAX_REF} 字的字符串`, `cast.${key}`)
    }
  }
  if (!Array.isArray(cutscene.steps)) return problem("steps 必须是数组", "steps")
  if (cutscene.steps.length > MAX_STEPS) return problem(`步骤最多 ${MAX_STEPS} 个`, "steps")
  for (let i = 0; i < cutscene.steps.length; i++) {
    const found = stepProblem(cutscene.steps[i], captions !== undefined)
    if (found) return problem(found.message, `steps[${i}]${found.path ? "." + found.path : ""}`)
  }
  return null
}

/** 单步校验：合法返回 null，否则 { message, path }（path 相对该步骤）。 */
export function stepProblem(step, hasCaptions = false) {
  if (!isObject(step)) return problem("步骤必须是对象", "")
  const { op } = step
  if (!CUTSCENE_OPS.includes(op)) return problem(`未知 op "${op}"（可用: ${CUTSCENE_OPS.join("/")}）`, "op")
  for (const key of Object.keys(step)) {
    if (key !== "op" && !STEP_KEYS[op].includes(key)) return problem(`${op} 不支持字段 "${key}"`, key)
  }
  switch (op) {
    case "cinematic":
      return typeof step.on === "boolean" ? null : problem("cinematic.on 必须是布尔值", "on")
    case "camera":
      if (!isTarget(step.focus)) return problem("camera.focus 必须是演员引用或 [x, y]", "focus")
      return step.seconds === undefined || isSeconds(step.seconds) ? null : problem(`camera.seconds 必须是 0..${MAX_SECONDS} 的数值`, "seconds")
    case "follow":
      return step.actor === null || isRef(step.actor) ? null : problem("follow.actor 必须是演员引用或 null（停止跟随）", "actor")
    case "move":
      if (!isRef(step.actor)) return problem("move.actor 必须是演员引用", "actor")
      if (!isTarget(step.to)) return problem("move.to 必须是 [x, y] 或演员引用（走到其身旁）", "to")
      for (const flag of ["async", "run"]) {
        if (step[flag] !== undefined && typeof step[flag] !== "boolean") return problem(`move.${flag} 必须是布尔值`, flag)
      }
      return null
    case "face":
      if (!isRef(step.actor)) return problem("face.actor 必须是演员引用", "actor")
      return isTarget(step.to) ? null : problem("face.to 必须是演员引用或 [x, y]", "to")
    case "say": {
      const hasLine = step.line !== undefined
      if (hasLine === (step.text !== undefined)) return problem("say 需要 line（captions 行号）或 text 二选一", "")
      if (hasLine) {
        if (!hasCaptions) return problem("say.line 需要剧场声明 captions", "line")
        if (!Number.isSafeInteger(step.line) || step.line < 0) return problem("say.line 必须是 >= 0 的整数", "line")
      } else {
        if (typeof step.text !== "string" || !step.text.trim() || step.text.trim().length > MAX_TEXT) {
          return problem(`say.text 必须是 1..${MAX_TEXT} 字`, "text")
        }
        if (step.actor === undefined) return problem("say.text 需要 actor（说话人）", "actor")
      }
      if (step.actor !== undefined && !isRef(step.actor)) return problem("say.actor 必须是演员引用", "actor")
      if (step.gesture !== undefined && step.gesture !== "raise_staff") return problem("say.gesture 只支持 raise_staff", "gesture")
      if (step.emote !== undefined && !["alert", "question", "silence", "anger"].includes(step.emote)) return problem("say.emote 只支持 alert/question/silence/anger", "emote")
      if (step.style !== undefined && !CUTSCENE_STYLES.includes(step.style)) return problem("say.style 只支持 bubble/box", "style")
      return null
    }
    case "wait":
      return isSeconds(step.seconds) ? null : problem(`wait.seconds 必须是 0..${MAX_SECONDS} 的数值`, "seconds")
    case "place":
      if (!isRef(step.actor)) return problem("place.actor 必须是演员引用", "actor")
      return step.to === null || isCell(step.to) ? null : problem("place.to 必须是 [x, y] 或 null（退场）", "to")
    case "weather": {
      if (!CUTSCENE_WEATHERS.includes(step.mode)) return problem(`weather.mode 只支持 ${CUTSCENE_WEATHERS.join("/")}`, "mode")
      const error = weatherLevelError(step.mode, step.level)
      return error ? problem(error, "level") : null
    }
    default:
      return null
  }
}

/** 剧场里用到的所有演员键（cast 键 + 步骤 actor/目标里的字符串引用），按出现顺序去重。 */
export function cutsceneActorKeys(cutscene) {
  const keys = []
  const add = (value) => { if (isRef(value) && !keys.includes(value)) keys.push(value) }
  for (const key of Object.keys(isObject(cutscene?.cast) ? cutscene.cast : {})) add(key)
  for (const step of Array.isArray(cutscene?.steps) ? cutscene.steps : []) {
    add(step?.actor)
    add(step?.to)
    add(step?.focus)
  }
  return keys
}

/**
 * 单位引用解析（与 Godot CutsceneScript.match_unit 同口径）：units 为地图单位条目
 * （asset_id / characterId / name 字段，snake_case 与 camelCase 皆可），返回命中项或 null。
 * "@leader" 返回 playerUnits 首位需由调用方处理（本函数只解析普通引用）。
 */
export function matchCutsceneUnit(units, ref) {
  if (!isRef(ref) || !Array.isArray(units)) return null
  let key = ref
  let nth = 0
  const hash = ref.lastIndexOf("#")
  if (hash > 0 && /^\d+$/.test(ref.slice(hash + 1))) {
    key = ref.slice(0, hash)
    nth = Number(ref.slice(hash + 1))
  }
  for (const read of [(u) => u.asset_id ?? u.assetId, (u) => u.characterId, (u) => u.name]) {
    const hits = units.filter((unit) => isObject(unit) && read(unit) === key)
    if (hits.length > nth) return hits[nth]
  }
  return null
}

/** 剧场 cast/步骤里引用、但地图上找不到的演员键（编辑器提示用；不阻止保存）。 */
export function missingCutsceneActors(cutscene, document) {
  const units = [...(document?.playerUnits ?? []), ...(document?.npcUnits ?? []), ...(document?.enemyUnits ?? [])]
  const cast = isObject(cutscene?.cast) ? cutscene.cast : {}
  const missing = []
  for (const key of cutsceneActorKeys(cutscene)) {
    const ref = cast[key] ?? key
    if (ref === LEADER_REF || key === NARRATOR_REF) continue
    if (!matchCutsceneUnit(units, ref)) missing.push(key)
  }
  return missing
}

/** 新剧场模板：主角走到地图上第一个居民身旁并对话。 */
export function cutsceneTemplate(id, document) {
  const npc = (document?.npcUnits ?? [])[0]
  const npcRef = npc ? String(npc.asset_id ?? npc.characterId ?? npc.name ?? "") : ""
  const cast = { hero: LEADER_REF }
  const steps = [{ op: "cinematic", on: true }, { op: "follow", actor: "hero" }]
  if (npcRef) {
    cast.npc = npcRef
    steps.push(
      { op: "move", actor: "hero", to: "npc" },
      { op: "face", actor: "hero", to: "npc" },
      { op: "face", actor: "npc", to: "hero" },
      { op: "say", actor: "npc", text: "……有什么事吗？" },
      { op: "say", actor: "hero", text: "打扰了。" },
    )
  }
  steps.push({ op: "cinematic", on: false })
  return { id, title: "新剧场", trigger: "manual", cast, steps }
}
