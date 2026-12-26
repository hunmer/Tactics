// 章回舞台：按幕查找地图剧场、自动附带场景地图，以及故事试玩内嵌舞台。
import assert from "node:assert/strict"
import { once } from "node:events"
import { existsSync, mkdirSync, mkdtempSync, rmSync, symlinkSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { test } from "node:test"
import { createApp } from "./app.mjs"
import { mapPath, saveMapEnvelope } from "./map-storage.mjs"
import { prepareStoryRecording } from "./story.mjs"
import { addStoryStages, findStoryStages } from "./story-stages.mjs"

const MAP_A = "aaaaaaaa-0000-4000-8000-000000000001"
const MAP_B = "aaaaaaaa-0000-4000-8000-000000000002"
const chapters = [{ chapter_id: "ch01", scenes: [{ id: "first", lines: [] }, { id: "second", lines: [] }] }]
const story = (id, scene) => ({ id, trigger: "story", captions: { chapter: "ch01", scene }, steps: [{ op: "say", line: 0 }] })

function fixture(t) {
  const root = mkdtempSync(join(tmpdir(), "story-stages-"))
  t.after(() => rmSync(root, { force: true, recursive: true }))
  const save = (id, cutscenes, extra = {}, projectId = "p") => saveMapEnvelope(mapPath(root, projectId, id), {
    id, name: `舞台 ${id.at(-1)}`, revision: 3, updatedAt: "2026-12-25T00:00:00.000Z", thumbnail: "data:image/svg+xml;base64,PHN2Zy8+",
    document: { id: "stage", mapType: "scene", rows: ["...", "..."], playerUnits: [{ class: "swordsman", x: 0, y: 0 }], enemyUnits: [], cutscenes, ...extra },
  })
  return { root, save }
}

test("只收章回触发且幕在流程里的剧场，多张地图绑定同一幕时取靠前的一张", (t) => {
  const { root, save } = fixture(t)
  assert.equal(findStoryStages(root, "p", chapters).size, 0)
  save(MAP_A, [story("a", "first"), { ...story("b", "second"), trigger: "manual" }, story("c", "elsewhere")])
  save(MAP_B, [story("d", "first"), story("e", "second")])
  mkdirSync(join(root, "p", "maps", `${MAP_A}.tmp-1`))
  const found = [...findStoryStages(root, "p", chapters)].map(([scene, { mapId, cutscene }]) => [scene, mapId, cutscene])
  assert.deepEqual(found, [["first", MAP_A, "a"], ["second", MAP_B, "e"]])
})

test("舞台附在关卡之后，同图只打包一次，已发布的场景直接复用", (t) => {
  const { root, save } = fixture(t)
  save(MAP_A, [story("a", "first"), story("b", "second")])
  const opening = { chapters }
  const entries = []
  const documents = []
  assert.deepEqual(addStoryStages(root, "p", opening, entries, documents), [])
  assert.deepEqual(opening.stages, { first: { level: MAP_A, cutscene: "a" }, second: { level: MAP_A, cutscene: "b" } })
  assert.equal(entries.length, 1)
  assert.deepEqual([entries[0].story, entries[0].mapType, entries[0].mapRevision], [true, "scene", 3])
  assert.deepEqual(documents[0].rows, ["...", "..."])

  const reused = { chapters }
  const scene = [{ levelId: "level", campaignId: "camp", mapId: MAP_A, mapType: "scene" }]
  addStoryStages(root, "p", reused, scene, [{}])
  assert.equal(scene.length, 1)
  assert.equal(reused.stages.first.level, "camp")
  const battle = { chapters }
  addStoryStages(root, "p", battle, [{ mapId: MAP_B }], [{ cutscenes: [story("c", "second")] }])
  assert.deepEqual(battle.battleActs, { [MAP_B]: ["second"] })
})

test("无效舞台只报告，不登记，也不影响没有开场的战役", (t) => {
  const { root, save } = fixture(t)
  save(MAP_A, [story("a", "first")], { rows: ["..", "..."] })
  const opening = { chapters }
  const entries = []
  const [failure] = addStoryStages(root, "p", opening, entries, [])
  assert.equal(failure.mapId, MAP_A)
  assert.ok(failure.error)
  assert.equal(opening.stages, undefined)
  assert.equal(entries.length, 0)
  assert.deepEqual(addStoryStages(root, "p", null, entries, []), [])
})

test("故事试玩内嵌舞台地图", async (t) => {
  const { root, save } = fixture(t)
  const launches = []
  const server = createApp({ database: join(root, "projects.json"), mapsRoot: root, launchStoryPreview: async (...args) => launches.push(args) }).listen(0, "127.0.0.1")
  await once(server, "listening")
  t.after(() => new Promise((resolve) => server.close(resolve)))
  const post = (path, body) => fetch(`http://127.0.0.1:${server.address().port}/api/v1/projects${path}`,
    { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) })
  const { project } = await (await post("", { name: "灰谷", description: "舞台试玩" })).json()
  mkdirSync(join(root, project.id, "story", "captions"), { recursive: true })
  const lines = ["开场", "回放", "只有字幕"].map(text => ({ speaker: "narrator", text }))
  writeFileSync(join(root, project.id, "story", "captions", "ch01.json"),
    JSON.stringify({ chapter_id: "ch01", chapter_title: "第一章", speakers: {}, scenes: [{ id: "first", title: "一", trigger: "pre_battle", lines }] }))
  const flow = { id: "f", name: "开场", nodes: [{ id: "n", kind: "scene", refId: "first", position: { x: 0, y: 0 } }], edges: [] }
  writeFileSync(join(root, project.id, "story.json"), JSON.stringify({ revision: 1, document: { flows: [flow] } }))
  const cutscene = story("a", "first")
  cutscene.steps.push({ op: "camera", focus: [0, 0] }, { op: "say", line: 1 })
  save(MAP_A, [cutscene], {}, project.id)
  const response = await post(`/${project.id}/story/play`, { revision: 1, flowId: "f" })
  assert.equal(response.status, 204, await response.text())
  const [payload, projectId] = launches[0]
  const recording = { mapsRoot: root, resourcesRoot: join(root, "resources"), assetsRoot: join(root, "assets"), projectId, revision: 1, flowId: "f" }
  assert.deepEqual(prepareStoryRecording(recording), payload)
  for (const [fields, status] of [
    [{ revision: 0 }, 409], [{ revision: "1" }, 400], [{ projectId: "../" }, 400],
    [{ flowId: "missing" }, 404], [{ nodeId: "missing" }, 400], [{ flowId: "../story" }, 400],
    [{ nodeId: "n", startLine: -1 }, 400], [{ startLine: 1 }, 400],
  ]) assert.throws(() => prepareStoryRecording({ ...recording, ...fields }), { status })
  assert.equal(projectId, project.id)
  assert.equal(payload.stages.first.cutscene, "a")
  assert.equal(payload.stages.first.document.mapType, "scene")
  assert.equal(payload.stages.first.document.cutscenes[0].id, "a")
  const replay = (startLine, nodeId) => post(`/${project.id}/story/play`, { revision: 1, flowId: "f", nodeId, startLine })
  for (const startLine of [-1, 0.1, "1", 3, null]) {
    const result = await replay(startLine, "n")
    assert.equal(result.status, 400)
    assert.equal((await result.json()).path, "startLine")
  }
  assert.equal((await replay(0)).status, 400, "整段流程不支持从某句开始")
  assert.equal(launches.length, 1)
  for (const startLine of [0, 1, 2]) {
    assert.equal((await replay(startLine, "n")).status, 204)
    const [snapshot] = launches.at(-1)
    assert.deepEqual(prepareStoryRecording({ ...recording, nodeId: "n", startLine }), snapshot)
    assert.equal(snapshot.startLine, startLine)
    assert.deepEqual(snapshot.chapters[0].scenes[0].lines, lines)
    if (startLine === 2) assert.equal(snapshot.stages, undefined, "舞台没演这句时回到全屏台词")
    else assert.equal(snapshot.stages.first.startStep, startLine * 2)
  }
  assert.equal((await post(`/${project.id}/story/play`, { revision: 1, flowId: "f" })).status, 204)
  assert.deepEqual(launches.at(-1)[0], payload, "重新试玩不沿用上次的起点")
})

test("剧情录制拒绝指向其他档案的链接，不触发地图备份恢复", t => {
  const { root } = fixture(t)
  const options = { mapsRoot: root, projectId: MAP_A, revision: 1, flowId: "intro" }
  const base = join(root, MAP_A)
  const captions = join(base, "story", "captions")
  mkdirSync(captions, { recursive: true })
  writeFileSync(join(captions, "ch01.json"), JSON.stringify(chapters[0]))
  const flow = { id: "intro", nodes: [{ id: "n", kind: "scene", refId: "first" }], edges: [] }
  writeFileSync(join(base, "story.json"), JSON.stringify({ revision: 1, document: { flows: [flow] } }))
  assert.deepEqual(prepareStoryRecording(options).flow, flow)
  symlinkSync(base, join(root, MAP_B), "junction")
  assert.throws(() => prepareStoryRecording({ ...options, projectId: MAP_B }), { status: 400 })
  const dir = join(base, "maps", MAP_A)
  mkdirSync(dir + ".bak", { recursive: true })
  writeFileSync(dir + ".json", "{}")
  assert.throws(() => prepareStoryRecording(options), { status: 400 })
  assert.equal(existsSync(dir + ".bak"), true)
  assert.equal(existsSync(dir), false)
})
