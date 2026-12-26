import assert from "node:assert/strict"
import { once } from "node:events"
import { mkdir, mkdtemp, rm, writeFile } from "node:fs/promises"
import { tmpdir } from "node:os"
import { dirname, join } from "node:path"
import test from "node:test"
import { fileURLToPath } from "node:url"
import { createElement } from "react"
import { renderToStaticMarkup } from "react-dom/server"
import { createServer } from "vite"
import { createApp } from "../../../server/app.mjs"
import { findStageBackdrop, stageFromPreset } from "../../../shared/stages.mjs"
import { studioFetch, TOKEN_STORAGE_KEY } from "../../studioFetch.mjs"

const root = fileURLToPath(new URL("../../../", import.meta.url))
const vite = await createServer({
  root, configFile: false, resolve: { alias: { "@": `${root}src` } },
  server: { middlewareMode: true, watch: null, hmr: false },
  optimizeDeps: { noDiscovery: true },
})
const [{ createGodotDebugSdk }, { DebugWorkspace, DemoGroups }] = await Promise.all([
  vite.ssrLoadModule("/src/features/debug/godotSdk.ts"),
  vite.ssrLoadModule("/src/features/debug/DebugWorkspace.tsx"),
]).finally(() => vite.close())

test("调试总台按组展示操作和建议，空目标不可执行，搜索可匹配演示名称", () => {
  const render = props => renderToStaticMarkup(createElement(DemoGroups, { targets: [], query: "", ...props }))
  const empty = render({})
  const initial = renderToStaticMarkup(createElement(DebugWorkspace, { projectId: "draft" }))
  for (const name of ["战场与探索", "战斗演出", "剧情与镜头", "内容与同步"]) {
    assert.ok(empty.includes(name) && initial.includes(name))
  }
  assert.match(initial, /建议新增/)
  assert.equal((empty.match(/<button[^>]+disabled/g) ?? []).length, 10)
  const targets = [{ kind: "effect", key: "effect:fire", label: "火焰立柱", assetId: "fire" }]
  const filtered = render({ targets, query: "火焰" })
  assert.match(filtered, /启动技能特效 火焰立柱/)
  assert.doesNotMatch(filtered, /战场试玩|disabled=""/)
  assert.match(render({ targets, query: "火焰", running: "effect:fire" }), /启动中/)
  assert.match(render({ targets, query: "无此目标" }), /没有匹配/)
})

async function save(path, content) {
  await mkdir(dirname(path), { recursive: true })
  await writeFile(path, Buffer.isBuffer(content) ? content : JSON.stringify(content))
}

async function seed(dir, id, request) {
  const api = `projects/${id}/`
  const playerUnits = [{ class: "swordsman", name: "罗兰", x: 0, y: 0 }]
  const enemy = { class: "lancer", name: "银枪", x: 2, y: 1 }
  const map = await request(api + "maps", { document: {
    id: "camp", name: "营地", rows: ["...", "..."], playerUnits, enemyUnits: [enemy],
    difficultyUnits: { regular: { playerUnits, enemyUnits: [{ ...enemy, name: "斥候" }] } },
    cutscenes: [{ id: "gate", steps: [{ op: "wait", seconds: 0 }] }],
  } })
  const pngBase64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
  const effect = { version: 1, frameWidth: 1, frameHeight: 1, columns: 1, frameCount: 1, fps: 12, pivotX: 0, pivotY: 1, pngBase64 }
  await request(api + "assets/flash", { id: "flash", kind: "effect", name: "闪光", effect }, "PUT")
  await request(api + "assets/draft", { id: "draft", kind: "effect", name: "未制作" }, "PUT")
  await request(api + "assets/grove", {
    id: "grove", kind: "stage", name: "古林", stage: stageFromPreset(findStageBackdrop("ancient_grove")),
  }, "PUT")
  const resources = join(dir, "resources", id)
  await save(join(resources, "world_map/map.png"), Buffer.from(pngBase64, "base64"))
  await save(join(resources, "world_map/points.json"), [{ key: "dock", text: "渡口", x: 0.1, y: 0.2, flowId: "first" }])
  await save(join(resources, "videos/开场.ogv"), Buffer.from("fixture"))
  await save(join(dir, "projects", id, "story/captions/ch01.json"), {
    chapter_id: "ch01", scenes: [{ id: "start", title: "序幕", lines: [{ speaker: "narrator", text: "天亮了。" }] }],
  })
  const position = { x: 0, y: 0 }
  const story = await request(api + "story", { revision: 0, document: { flows: [{
    id: "first", name: "启程", nodes: [
      { id: "clip", kind: "video", refId: "videos/开场.ogv", position },
      { id: "talk", kind: "scene", refId: "start", position },
    ], edges: [{ id: "next", from: "clip", to: "talk" }],
  }] } }, "PUT")
  await save(join(dir, "releases", id, "live/manifest.json"), { version: "live" })
  return { map, story }
}

test("调试 SDK 经工作室 HTTP 接口读取和试玩当前档案", async t => {
  const dir = await mkdtemp(join(tmpdir(), "studio-sdk-"))
  const calls = []
  const check = t.mock.fn(async () => ({ version: "live", levelCount: 2 }))
  const stage = t.mock.fn((doc, id) => calls.push([id, doc.stage.preset]))
  const savedWindow = globalThis.window
  const server = createApp({
    database: join(dir, "projects.json"), access: "accounts", checkGodotLive: check,
    launchMapPreview: (doc, id, options) => calls.push([id, doc.mapType ?? "battle", doc.enemyUnits[0]?.name, options.cutscene]),
    launchStoryPreview: (doc, id) => calls.push([id, doc.flow.id, doc.nodeId]),
    launchWorldMapPreview: (doc, id) => calls.push([id, doc.points[0].text, doc.startKey]),
    launchStagePreview: stage,
    launchEffectPreview: doc => calls.push([doc.assets[1].effectId]),
  }).listen(0, "127.0.0.1")
  t.after(async () => {
    if (savedWindow === undefined) delete globalThis.window
    else globalThis.window = savedWindow
    await new Promise(resolve => server.close(resolve))
    await rm(dir, { recursive: true, force: true })
  })
  await once(server, "listening")
  const location = new URL(`http://127.0.0.1:${server.address().port}/`)
  const realFetch = globalThis.fetch
  t.mock.method(globalThis, "fetch", (path, init) => realFetch(new URL(path, location), init))
  let token
  globalThis.window = { location, localStorage: { getItem: key => key === TOKEN_STORAGE_KEY ? token : null } }
  async function request(path, body, method = "POST") {
    const response = await studioFetch("/api/v1/" + path, {
      method, headers: { "Content-Type": "application/json" }, body: JSON.stringify(body),
    })
    const result = await response.json()
    assert.ok(response.ok, `${path} ${response.status} ${result.error}`)
    return result
  }
  token = (await request("users", { name: "作者" })).token
  const { project: { id } } = await request("projects", { name: "甲" })
  const other = (await request("projects", { name: "乙" })).project.id
  const { map, story } = await seed(dir, id, request)
  const sdk = createGodotDebugSdk(id)
  const { targets, issues } = await sdk.list()
  assert.deepEqual(issues, [])
  assert.deepEqual((await createGodotDebugSdk(other).list()).targets, [])
  assert.deepEqual(targets.map(item => item.kind).sort(),
    ["battle", "battle", "cutscene", "effect", "flow", "live", "scene", "stage", "video", "walk", "world", "world"])
  assert.equal(new Set(targets.map(item => item.key)).size, targets.length)
  const run = kind => sdk.run(targets.find(item => item.kind === kind))

  await t.test("两档阵容、漫步、指定剧场、整段流程、单节点和素材快照均正确分发", async () => {
    for (const target of targets.filter(item => item.kind === "battle")) await sdk.run(target)
    assert.deepEqual(calls.splice(0).sort(), [[id, "battle", "斥候", undefined], [id, "battle", "银枪", undefined]])
    for (const kind of ["walk", "cutscene", "flow", "scene", "video", "stage", "effect"]) await run(kind)
    for (const target of targets.filter(item => item.kind === "world")) await sdk.run(target)
    assert.deepEqual(calls, [
      [id, "scene", undefined, undefined], [id, "scene", undefined, "gate"],
      [id, "first", undefined], [id, "first", "talk"], [id, "first", "clip"],
      [id, "ancient_grove"], ["flash"], [id, "渡口", undefined], [id, "渡口", "dock"],
    ])
  })
  await t.test("校验返回当前项目的关卡数，引擎失败向上传递", async () => {
    assert.deepEqual(await run("live"), { version: "live", levelCount: 2 })
    assert.deepEqual(check.mock.calls[0].arguments, [id])
    check.mock.mockImplementationOnce(async () => { throw new Error("无法启动 Godot") })
    await assert.rejects(run("live"), /无法启动 Godot/)
    stage.mock.mockImplementationOnce(async () => { throw new Error("缺少预览场景") })
    await assert.rejects(run("stage"), /缺少预览场景/)
  })
  await t.test("世界地图标注损坏只影响该分组，切档取消的操作不启动引擎", async () => {
    await save(join(dir, "resources", id, "world_map/points.json"), [])
    await assert.rejects(run("world"), /世界地图已更新/)
    await save(join(dir, "resources", id, "world_map/points.json"), [{ x: -1 }])
    const partial = await sdk.list()
    assert.match(partial.issues.join(" "), /世界地图/)
    assert.deepEqual(partial.targets, targets.filter(item => item.kind !== "world"))
    const count = calls.length
    await assert.rejects(sdk.run(targets.find(item => item.kind === "walk"), AbortSignal.abort()), { name: "AbortError" })
    assert.equal(calls.length, count)
  })
  await t.test("列表加载后变更地图和剧情，旧修订不触发启动", async () => {
    const count = calls.length
    await request(`projects/${id}/maps/${map.id}`, { revision: map.revision, document: map.document }, "PUT")
    await request(`projects/${id}/story`, { revision: story.revision, document: story.document }, "PUT")
    await assert.rejects(run("battle"), /更新|刷新/)
    await assert.rejects(run("flow"), /更新|刷新/)
    assert.equal(calls.length, count)
  })
  await t.test("非协作者不能读取目录或执行已有校验目标", async () => {
    const count = check.mock.callCount()
    token = (await request("users", { name: "旁观者" })).token
    await assert.rejects(sdk.list(), /作者或协作者/)
    await assert.rejects(run("live"), /作者或协作者/)
    assert.equal(check.mock.callCount(), count)
  })
})
