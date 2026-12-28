// 内置主线的约束只对本仓库生效，用户项目仍可自由设计章节、分支和单向门。
import assert from "node:assert/strict"
import { execFileSync, spawnSync } from "node:child_process"
import { mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { dirname, join } from "node:path"
import { test } from "node:test"
import { fileURLToPath } from "node:url"
import { BUILTIN_PROJECT_ROOT as project, FIXED_PROJECT_ID, GAME_ROOT, REPO_ROOT } from "../game-paths.mjs"
import { compileLevel, listLevelEnvelopes, validateRewardsStructure } from "../server/levels.mjs"
import { readMapEnvelope } from "../server/map-storage.mjs"
import { resolveProjectVideo } from "../server/resource-tree.mjs"
import { addStoryStages } from "../server/story-stages.mjs"
import { readStoryChapters, storySceneIndex, validateStoryDocument } from "../shared/storyGraph.mjs"
import * as battle from "../shared/battlefield.mjs"
import * as cuts from "../shared/cutscene.mjs"
import * as doors from "../shared/portal.mjs"

const json = path => JSON.parse(readFileSync(path, "utf8"))
const captions = join(project, "story/captions")
const chapters = readStoryChapters(captions)
const scenes = storySceneIndex(chapters)
const story = json(join(project, "story.json")).document
const levels = listLevelEnvelopes(dirname(project), FIXED_PROJECT_ID)
const environments = new Map()
const missions = new Map()
const maps = new Map()
for (const name of readdirSync(join(project, "maps"))) {
  if (name.includes(".") && !name.endsWith(".json")) continue
  const file = name.endsWith(".json") ? name : join(name, "info.json")
  const envelope = readMapEnvelope(join(project, "maps", file))
  assert.ok(envelope, file)
  assert.equal(envelope.id, name.replace(/\.json$/, ""), file)
  const { document } = envelope
  const { grid } = battle.inspectBattlefield(document, { allowEmptySides: true })
  maps.set(envelope.id, {
    id: document.id, width: grid[0].length, height: grid.length,
    portals: document.portals ?? [], cutscenes: document.cutscenes ?? [],
  })
  for (const level of levels.filter(level => level.document.mapId === envelope.id)) {
    const compiled = compileLevel(document, level.document)
    battle.inspectBattlefield(compiled)
    environments.set(level.id, [compiled.time_of_day, compiled.weather, compiled.hours_per_turn])
    if (level.document.published) missions.set(envelope.id, compiled)
  }
}

function checkRoutes(flows) {
  const common = Array.from({ length: 12 }, (_, n) => "ch" + String(n).padStart(2, "0"))
  const successors = new Map()
  for (const route of ["a", "b"]) {
    const path = [...common, ...[12, 13, 14, 15].map(n => "ch" + n + route), "ch16"]
    for (const [i, id] of path.entries()) {
      if (!successors.has(id)) successors.set(id, new Set())
      if (path[i + 1]) successors.get(id).add(path[i + 1])
    }
  }
  assert.deepEqual(flows.map(flow => flow.id).sort(), [...successors.keys()].sort())
  for (const flow of flows) {
    assert.deepEqual((flow.transitions ?? []).map(edge => edge.to).sort(),
      [...successors.get(flow.id)].sort(), flow.id + ".transitions")
    const chapter = chapters.find(ch => ch.id === flow.id)
    assert.deepEqual(flow.nodes.filter(node => node.kind === "scene").map(node => node.refId).sort(),
      chapter.scenes.map(scene => scene.id).sort(), flow.id + ".scenes")
  }
}

const validateBoard = board => validateStoryDocument(board, chapters, "story", {
  hasMap: id => maps.has(id),
  hasVideo: id => resolveProjectVideo(join(project, "../../resources"), FIXED_PROJECT_ID, id),
})

test("主线每幕归属唯一，工作台画布与剧本两条路线一致", t => {
  assert.equal(scenes.size, chapters.flatMap(ch => ch.scenes).length)
  assert.deepEqual(chapters.map(ch => ch.id).sort(), story.flows.map(flow => flow.id).sort())
  assert.equal(validateBoard(story), null)
  checkRoutes(story.flows)
  for (const level of levels) assert.ok(maps.has(level.document.mapId), level.id + ".mapId")
  if (process.env.CONTENT_REGISTRY) {
    for (const flow of story.flows) {
      const chapter = chapters.find(ch => ch.id === flow.id)
      const ids = flow.nodes.filter(n => n.kind === "map").map(n => n.refId)
      const bound = levels.filter(level => ids.includes(level.document.mapId))
      t.diagnostic(JSON.stringify({ id: flow.id, title: chapter.stageName, scenes: chapter.scenes.length,
        maps: ids, levels: bound.map(l => l.id), next: flow.transitions?.map(e => e.to) ?? [] }))
    }
  }
})

test("第九章护送、第十章截停和十二章 A 首领半血撤退已编译为战斗规则", () => {
  const chapter = id => missions.get(story.flows.find(flow => flow.id === id).nodes.find(n => n.kind === "map").refId)
  const altar = chapter("ch09")
  assert.ok(altar.defeat.protect.includes("灰母"))
  const truth = altar.battle_events.find(event => event.action.act === "ch09_mid_truth")
  assert.ok(scenes.has(truth.action.act))
  assert.deepEqual(truth.trigger.zone, [...altar.victory.cell, ...altar.victory.cell])
  const convoy = chapter("ch10")
  assert.deepEqual(convoy.defeat.escape.zone, [0, 0, 1, 55])
  assert.ok(convoy.defeat.escape.start_turn > 1)
  for (const army of [convoy, ...Object.values(convoy.difficultyUnits)]) {
    const names = army.enemyUnits.map(u => u.name).filter(name => name.startsWith("车队"))
    assert.ok(names.length && names.every(name => convoy.defeat.escape.units.includes(name)))
  }
  const camp = chapter("ch12a")
  assert.equal(camp.victory.type, "boss_hp")
  assert.equal(camp.victory.fraction, 0.5)
  assert.deepEqual(camp.defeat.escape.zone, [0, 22, 8, 40])
  assert.ok(camp.defeat.protect.includes("精灵同伴"))
})

test("九场新增战役的剧情事件、增援、离队和分支目标均已发布到编译文档", () => {
  const battleFor = key => missions.get(story.flows.find(f => f.id === key).nodes.find(n => n.kind === "map").refId)
  for (const key of ["ch06", "ch11", "ch12b", "ch13a", "ch13b", "ch14a", "ch14b", "ch15a", "ch15b"]) {
    const doc = battleFor(key)
    assert.ok(doc.rows.length <= 84 && doc.rows.every(row => row.length <= 84))
    assert.ok(doc.battle_events.length && doc.reinforcements.length && doc.buildings.length)
    assert.ok(doc.enemyUnits.every(u => u.ai))
    for (const { action } of doc.battle_events) {
      if (action.type === "story") assert.ok(action.act.startsWith(key + "_") && scenes.has(action.act))
    }
  }
  for (const [key, name] of Object.entries({ ch06: "黑市窃贼", ch07: "帝国降将", ch09: "烬民狂战士", ch11: "帝国旧友", ch12b: "年轻圣裁骑士" })) {
    const battle = battleFor(key)
    for (const group of [battle, ...Object.values(battle.difficultyUnits ?? {})]) {
      assert.equal(group.enemyUnits.filter(unit => unit.name === name).length, 1, key)
    }
    assert.ok(!battle.initialRoster.some(unit => unit.name === name))
    assert.ok(!battle.recruits?.some(rule => ["黑市窃贼", "烬民狂战士"].includes(rule.name)))
  }
  assert.ok(!battleFor("ch06").battle_events.some(e => e.action.act === "ch06_mid_thief_defects"))
  const rift = battleFor("ch11")
  assert.notDeepEqual(rift.victory.zone, rift.route_objectives.ch12b.victory.zone)
  for (const key of ["ch13a", "ch13b"]) assert.deepEqual(battleFor(key).absent, ["主角"])
  for (const key of ["ch14a", "ch15b"]) assert.deepEqual(battleFor(key).departures, ["精灵同伴"])
  assert.equal(battleFor("ch14b").victory.hold_turns, 2)
  assert.equal(battleFor("ch15a").victory.require_defeated, "主角兄长")
})

test("主线战场编译后保留章回时段、天气与首胜奖励", () => {
  const clocks = {
    ch01: [6, "clear", 0.25], ch02: [16, "clear", 0.25], ch03: [7, "clear", 0],
    ch04: [23, "clear", 0], ch05: [17, "clear", 0.5], ch07: [6, "rain", 0],
    ch09: [12, "snow", 0], ch10: [1, "clear", 0], ch12a: [14, "clear", 0.25],
    ch06: [0, "fog", 0.25], ch11: [16, "rain", 0.25], ch12b: [5, "fog", 0.25],
    ch13a: [8, "snow", 0.25], ch13b: [15, "rain", 0.25], ch14a: [18, "fog", 0.25],
    ch14b: [20, "rain", 0.25], ch15a: [5, "fog", 0.25], ch15b: [22, "snow", 0],
  }
  for (const [id, clock] of Object.entries(clocks)) {
    const flow = story.flows.find(flow => flow.id === id)
    const mapId = flow.nodes.find(node => node.kind === "map").refId
    const level = levels.find(level => level.document.mapId === mapId && level.document.published)
    assert.ok(level, id)
    assert.deepEqual(environments.get(level.id), clock, id)
    const result = validateRewardsStructure(level.document.rewards, id + ".rewards")
    assert.ok(result.rewards?.first_clear?.gold > 0, result.error ?? id)
    if (id === "ch09") assert.equal(level.document.victory.label, "纯白祭坛")
  }
})

// 标题、演出与配音在工作台中可编辑。按幕和行号引用的中文剧本及分支语义必须同步。
function scriptOf({ chapter_id, scenes }) {
  return { chapter_id, scenes: scenes.map(({ id, trigger, choices, effects, lines }) =>
    ({ id, trigger, choices, effects, lines: lines.map(({ speaker, text }) => [speaker, text]) })) }
}

test("编写源与内置档案同幕、同台词、同选择及后果", () => {
  const source = join(REPO_ROOT, "story/captions")
  assert.deepEqual(chapters.map(ch => ch.file), readStoryChapters(source).map(ch => ch.file))
  for (const { file } of chapters) {
    assert.deepEqual(scriptOf(json(join(captions, file))), scriptOf(json(join(source, file))), file)
  }
})

function checkChoices(raw) {
  const endings = raw.ch16.scenes.map(scene => scene.id)
  const choices = new Map()
  for (const { chapter_id, scenes } of Object.values(raw)) {
    for (const scene of scenes) {
      for (const choice of scene.choices ?? []) {
        assert.ok(choice.id && choice.label.trim() && !choices.has(choice.id), scene.id + ".choices")
        choices.set(choice.id, choice)
        if (choice.next_scene) {
          const targets = chapter_id === "ch15b" ? raw.ch16.scenes : scenes
          assert.ok(targets.some(s => s.id === choice.next_scene), choice.id + ".next_scene")
        }
        if (choice.effects?.next_chapter) assert.equal(chapter_id, "ch11", choice.id + ".next_chapter")
      }
    }
  }
  const branch = (id, chapter) => raw[chapter].scenes.find(s => s.id === choices.get(id).next_scene)
  assert.equal(branch("execute_general", "ch07").effects.chapter10_extra_reinforcements, true)
  assert.equal(branch("spare_general", "ch07").effects.has_imperial_intel, true)
  for (const [id, target, bond] of [["allow_convoy", "ch10_branch_allow", "kept"],
    ["intercept_convoy", "ch10_branch_intercept", "broken"]]) {
    assert.equal(choices.get(id).next_scene, target)
    assert.equal(choices.get(id).effects.imperial_friend_bond, bond)
  }
  for (const [id, route] of [["route_a_crush_empire", "a"], ["route_b_crush_theocracy", "b"]]) {
    assert.equal(choices.get(id).next_scene, "ch11_branch_route_" + route + "_clash")
    assert.equal(choices.get(id).effects.next_chapter, "ch12" + route)
  }
  for (const [id, flag] of [["priest_confess_publicly", "confessed"], ["priest_hold_line_first", "deferred_trial"]]) {
    const option = choices.get(id)
    assert.ok(!option.next_scene)
    assert.deepEqual(option.effect.split(";").map(s => s.trim()).sort(), ["morale_stabilized=true", "priest_flag=" + flag])
  }
  const options = chapter => raw[chapter].scenes.flatMap(s => s.choices ?? [])
  assert.deepEqual(Object.fromEntries(options("ch15a").map(c => [c.id, c.ending_id])), {
    choice_destroy_scrolls: "ending_1_broken_vein",
    choice_overwrite_ash: "ending_2_glimmer_price",
    choice_lonely_king: "ending_4_lonely_king",
  })
  assert.deepEqual(endings.sort(), [...options("ch15a").map(c => c.ending_id), "ending_3_fractured_pact"].sort())
  assert.deepEqual(options("ch15b").map(c => c.next_scene).sort(), endings.sort())
  for (const c of options("ch15b")) {
    assert.equal(c.id, c.next_scene)
    assert.equal(c.effect, "ending=" + c.next_scene, c.id + ".effect")
  }
}

const raw = Object.fromEntries(chapters.map(ch => [ch.id, json(join(captions, ch.file))]))
test("选择后果、跨章出口和七条结局路径有效", () => checkChoices(raw))

const documents = new Map([...maps.values()].map(map => [map.id, map]))
function checkBindings(map) {
  for (const portal of map.portals) {
    const target = documents.get(portal.to.map)
    const path = map.id + "/" + portal.id
    assert.ok(target, path + ".to.map")
    assert.ok(portal.to.x < target.width && portal.to.y < target.height, path + ".to.xy")
    assert.ok(target.portals.some(door => door.to.map === map.id), path + ".return")
  }
  for (const { id, captions, steps } of map.cutscenes) {
    if (!captions) continue
    const ref = scenes.get(captions.scene)
    const path = map.id + "/" + id
    assert.equal(ref?.chapterId, captions.chapter, path + ".captions")
    for (const [i, step] of steps.entries()) {
      if (step.op === "say" && step.line !== undefined) assert.ok(step.line < ref.scene.lineCount, path + ".steps[" + i + "].line")
    }
  }
}

test("内置地图的门、剧场台词与发布舞台引用可解析", t => {
  assert.equal(documents.size, maps.size, "地图文档 ID 重复")
  for (const map of maps.values()) checkBindings(map)
  const opening = { chapters }
  assert.deepEqual(addStoryStages(dirname(project), FIXED_PROJECT_ID, opening, [], []), [])
  const stageIds = new Set(Object.values(opening.stages).map(stage => stage.level))
  for (const [id, map] of maps) {
    assert.ok(missions.has(id) || stageIds.has(id), map.id + " 未纳入发布")
    if (map.id.startsWith("in_")) assert.equal(missions.get(id)?.mapType, "scene", map.id)
  }
  const all = [...maps.values()].flatMap(map => map.cutscenes)
  const bound = new Set(all.filter(c => c.trigger === "story").map(c => c.captions.scene))
  assert.ok(bound.size)
  assert.deepEqual(new Set(Object.keys(opening.stages)), bound)
  t.diagnostic(JSON.stringify({ chapters: chapters.length, scenes: scenes.size, levels: levels.length, maps: maps.size,
    portals: [...maps.values()].flatMap(m => m.portals).length, cutscenes: all.length, stages: bound.size,
    lineRefs: all.flatMap(c => c.steps).filter(s => s.op === "say" && s.line !== undefined).length }))
})

test("反例：局部格式正确仍可能跨错路线、结局冲突、指错地图或丢台词", () => {
  const flows = structuredClone(story.flows)
  flows.find(f => f.id === "ch12a").transitions[0].to = "ch13b"
  assert.equal(validateBoard({ ...story, flows }), null)
  assert.throws(() => checkRoutes(flows), /ch12a.transitions/)
  const bad = structuredClone(raw)
  bad.ch15b.scenes.find(s => s.choices?.length).choices[0].effect = "ending=missing"
  assert.throws(() => checkChoices(bad), /\.effect/)
  const door = { id: "d", label: "门", x: 0, y: 0, to: { map: maps.keys().next().value, x: 0, y: 0 } }
  assert.equal(doors.portalsProblem([door], 1, 1), null)
  assert.throws(() => checkBindings({ portals: [door], cutscenes: [] }), /\.to.map/)
  const [scene, ref] = scenes.entries().next().value
  const cue = { id: "bad", captions: { chapter: ref.chapterId, scene }, steps: [{ op: "say", line: ref.scene.lineCount }] }
  assert.equal(cuts.cutscenesProblem([cue]), null)
  assert.throws(() => checkBindings({ portals: [], cutscenes: [cue] }), /steps\[0\].line/)
})

function scratch(t) {
  const dir = mkdtempSync(join(tmpdir(), "tactics-interfaces-"))
  t.after(() => rmSync(dir, { recursive: true, force: true }))
  return dir
}

test("TypeScript 声明完整覆盖编辑器枚举及全部内置剧场", t => {
  const shared = fileURLToPath(new URL("../shared", import.meta.url)).replaceAll("\\", "/")
  const source = join(scratch(t), "types.mts")
  // 从运行时值生成枚举类型，双向比较，声明宽化成 string 也会报错。
  const record = (values, union) =>
    "true satisfies Same<" + JSON.stringify(values) + "[number], " + union + ">;"
  writeFileSync(source, [
    'import type { Cutscene, CutsceneStep } from ' + JSON.stringify(shared + "/cutscene.mjs"),
    'import type { TERRAIN_IDS } from ' + JSON.stringify(shared + "/battlefield.mjs"),
    "type Same<T, U> = [T] extends [U] ? [U] extends [T] ? true : false : false",
    record(battle.TERRAIN_IDS, "typeof TERRAIN_IDS[number]"),
    record(cuts.CUTSCENE_OPS, 'CutsceneStep["op"]'),
    record(cuts.CUTSCENE_TRIGGERS, 'NonNullable<Cutscene["trigger"]>'),
    record(cuts.CUTSCENE_WEATHERS, 'Extract<CutsceneStep, { op: "weather" }>["mode"]'),
    record(cuts.CUTSCENE_STYLES, 'NonNullable<Extract<CutsceneStep, { op: "say" }>["style"]>'),
    JSON.stringify([...maps.values()].flatMap(map => map.cutscenes), null, 1) + " satisfies Cutscene[]",
  ].join("\n"))
  const tsc = fileURLToPath(new URL("../node_modules/typescript/bin/tsc", import.meta.url))
  execFileSync(process.execPath, [tsc, "--ignoreConfig", "--noEmit", "--strict", "--module", "nodenext", source],
    { stdio: "inherit", timeout: 30000 })
})

test("Godot 解析工作台数据无丢弃，双端词表与上限一致", { skip: !process.env.GODOT && "设置 GODOT 执行跨端解析" }, t => {
  const dir = scratch(t)
  const spec = join(dir, "data.json")
  writeFileSync(spec, JSON.stringify({ chapters: raw, maps: [...maps.values()] }))
  const probe = join(REPO_ROOT, "tools/content_interfaces_probe.gd")
  const result = spawnSync(process.env.GODOT, ["--headless", "--path", GAME_ROOT, "--script", probe, "--", spec],
    { encoding: "utf8", timeout: 60000, env: { ...process.env, HOME: dir, APPDATA: dir, XDG_DATA_HOME: dir } })
  if (result.error) throw result.error
  const log = result.stdout + result.stderr
  assert.equal(result.status, 0, log)
  assert.doesNotMatch(log, /SCRIPT ERROR:/)
  const line = result.stdout.match(/^CONTENT_INTERFACES (.+)$/m)
  assert.ok(line, log)
  assert.deepEqual(JSON.parse(line[1]), {
    project: FIXED_PROJECT_ID, legend: battle.DEFAULT_LEGEND, terrain: [...battle.TERRAIN_IDS].sort(),
    standable: battle.TERRAIN_IDS.filter(battle.isStandableTerrain).sort(),
    height: [battle.BLOCK_LAYOUT_MIN_Z, battle.BLOCK_LAYOUT_MAX_Z],
    doors: [doors.MAX_PORTALS, doors.MAX_PORTAL_ID, doors.MAX_PORTAL_LABEL, doors.PORTAL_KEYS, doors.PORTAL_TARGET_KEYS],
    cues: [cuts.CUTSCENE_OPS, cuts.CUTSCENE_TRIGGERS, cuts.CUTSCENE_WEATHERS, cuts.CUTSCENE_STYLES, cuts.LEADER_REF, cuts.NARRATOR_REF],
    limits: [cuts.MAX_CUTSCENES, cuts.MAX_STEPS, cuts.MAX_REF, cuts.MAX_TEXT, cuts.MAX_SECONDS],
    errors: [],
  })
})
