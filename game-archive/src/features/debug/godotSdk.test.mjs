import assert from "node:assert/strict"
import childProcess from "node:child_process"
import { EventEmitter, once } from "node:events"
import { syncBuiltinESMExports } from "node:module"
import { randomUUID } from "node:crypto"
import { writeFileSync } from "node:fs"
import { mkdir, mkdtemp, rm, writeFile } from "node:fs/promises"
import { tmpdir } from "node:os"
import { dirname, join } from "node:path"
import test from "node:test"
import { fileURLToPath } from "node:url"
import { createElement } from "react"
import { renderToStaticMarkup } from "react-dom/server"
import { createServer } from "vite"
import { createApp } from "../../../server/app.mjs"
import { createDebugCaptures } from "../../../server/debug-capture.mjs"
import { movieRouteGraph, selectMovieRoute } from "../../../shared/movieRoute.mjs"
import { findStageBackdrop, stageFromPreset } from "../../../shared/stages.mjs"
import { studioFetch, TOKEN_STORAGE_KEY } from "../../studioFetch.mjs"

const root = fileURLToPath(new URL("../../../", import.meta.url))
const vite = await createServer({
  root, configFile: false, resolve: { alias: { "@": `${root}src` } },
  server: { middlewareMode: true, watch: null, hmr: false },
  optimizeDeps: { noDiscovery: true },
})
const [{ createGodotDebugSdk }, { DebugWorkspace, DemoGroups }, { MovieRouteControls }] = await Promise.all([
  vite.ssrLoadModule("/src/features/debug/godotSdk.ts"),
  vite.ssrLoadModule("/src/features/debug/DebugWorkspace.tsx"),
  vite.ssrLoadModule("/src/features/debug/MovieExport.tsx"),
]).finally(() => vite.close())

test("调试总台按组展示 19 项操作，空目标不可执行，搜索可匹配演示名称和场景路径", () => {
  const render = props => renderToStaticMarkup(createElement(DemoGroups, { targets: [], query: "", ...props }))
  const empty = render({})
  const initial = renderToStaticMarkup(createElement(DebugWorkspace, { projectId: "draft" }))
  for (const name of ["Godot 工程", "战场与探索", "战斗演出", "剧情与镜头", "内容与同步"]) {
    assert.ok(empty.includes(name) && initial.includes(name))
  }
  assert.doesNotMatch(initial, /建议新增/)
  assert.equal((empty.match(/<button[^>]+disabled/g) ?? []).length, 18)
  assert.match(empty, /未找到场景/)
  const scenes = ["Battle.tscn", "test/SkillTest.tscn"].map(scene => ({ kind: "godotScene", label: scene, key: scene, scene }))
  const fontScene = "test/FontTest.tscn"
  const fontGrid = render({ group: "Godot 工程", query: "字体", targets: [
    ...scenes, { kind: "godotScene", label: fontScene, key: fontScene, scene: fontScene, description: "字体测试" },
  ] })
  assert.match(fontGrid, /运行场景 test\/FontTest.tscn/)
  assert.doesNotMatch(fontGrid, /SkillTest.tscn/)
  const grid = render({ group: "Godot 工程", targets: scenes })
  assert.doesNotMatch(grid, /<select/)
  assert.match(grid, /<ul class="[^"]*grid/)
  assert.equal((grid.match(/<li /g) ?? []).length, 2)
  for (const { label } of scenes) {
    assert.ok(grid.includes(`在 Godot 编辑器中打开 ${label}`))
    assert.ok(grid.includes(`运行场景 ${label}`))
  }
  const busy = render({ group: "Godot 工程", targets: scenes, running: scenes[0].key })
  assert.equal((busy.match(/<button[^>]+disabled/g) ?? []).length, 4)
  const match = render({ targets: scenes, query: "skilltest" })
  assert.match(match, /在 Godot 编辑器中打开 test\/SkillTest.tscn/)
  assert.match(match, /运行场景 test\/SkillTest.tscn/)
  assert.doesNotMatch(match, /Battle.tscn|disabled=""/)
  for (const [group, names] of [
    ["战场与探索", ["AI 对战", "出入口检查"]], ["战斗演出", ["指定交锋结果", "逐帧检查"]],
    ["剧情与镜头", ["分支遍历", "定点回放"]], ["内容与同步", ["关卡差异", "缺失引用"]],
  ]) {
    const section = render({ group })
    assert.equal((section.match(/<section/g) ?? []).length, 1)
    for (const name of names) assert.ok(section.includes(name))
  }
  const targets = [{ kind: "effect", key: "effect:fire", label: "火焰立柱", assetId: "fire" }]
  const filtered = render({ targets, query: "火焰" })
  assert.match(filtered, /启动技能特效 火焰立柱/)
  assert.doesNotMatch(filtered, /战场试玩|disabled=""/)
  assert.match(render({ targets, query: "火焰", running: "effect:fire" }), /启动中/)
  assert.match(render({ targets, query: "无此目标" }), /没有匹配/)
  const story = ["cutscene", "flow", "scene", "video", "replay", "branches"].map(kind =>
    ({ kind, key: kind, label: "开场", lineCount: 2 }))
  const movies = render({ targets: story, query: "mp4" })
  assert.equal((movies.match(/aria-label="导出 MP4 /g) ?? []).length, 5)
  assert.match(movies, /导出 MP4 定点回放 · 开场 · 第 1 句/)
  assert.doesNotMatch(movies, /分支遍历|战场试玩/)
  assert.match(movies, /静音/)
})

test("录制选项按分组搜索，完整流程可按起点和分支选择，循环只禁用流程导出", () => {
  const scenes = ["序幕", "营地", "东门", "渡口", "后记"].map((title, i) => ({ title, id: `s${i}` }))
  const flow = {
    nodes: scenes.map(({ id }, i) => ({ id: `n${i}`, kind: "scene", refId: id })),
    edges: [
      { from: "n0", to: "n1" }, { from: "n1", to: "n2", label: "走陆路" },
      { from: "n1", to: "n3", label: "乘船" },
    ],
  }
  const graph = movieRouteGraph(flow, [{ scenes }])
  const target = { kind: "flow", key: "flow:f", label: "启程", graph }
  const render = props => renderToStaticMarkup(createElement(DemoGroups, { targets: [target], query: "自订分支", ...props }))
  const initial = render({})
  assert.match(initial, /value="1280x800" selected=""/)
  assert.match(initial, /1920 × 1080 · 1080p/)
  assert.match(initial, /游戏原声/)
  assert.doesNotMatch(initial, /checked=""|disabled=""|定点回放|回放起点/)
  assert.match(initial, /value="auto" selected=""/)
  assert.match(initial, /序幕 → 营地 → 东门/)
  assert.doesNotMatch(render({ group: "战场与探索" }), /导出分辨率/)
  assert.match(render({ query: "1080p" }), /导出 MP4 故事流程/)
  const running = render({ running: "flow:f" })
  for (const label of ["导出分辨率", "故事录制路线"]) assert.match(running, new RegExp(`<select[^>]*aria-label="${label}"[^>]*disabled=""`))
  assert.match(running, /<input[^>]*disabled=""/)
  const choices = preferred => renderToStaticMarkup(createElement(MovieRouteControls, {
    graph, plan: selectMovieRoute(graph, preferred), custom: true, disabled: false, choose() {},
  }))
  const branch = choices(["n0", "n1", "n3"])
  assert.match(branch, /起点/)
  assert.match(branch, /走陆路/)
  assert.match(branch, /乘船/)
  assert.match(branch, /序幕 → 营地 → 渡口/)
  assert.doesNotMatch(choices(["n4"]), /走陆路|乘船|营地/)
  flow.edges.push({ from: "n2", to: "n1" })
  const bad = render({ targets: [{ ...target, graph: movieRouteGraph(flow, [{ scenes }]) }] })
  assert.match(bad, /录制路线存在循环/)
  assert.match(bad, /<button(?=[^>]*disabled="")(?=[^>]*aria-label="导出 MP4 故事流程)/)
  assert.doesNotMatch(bad, /<button(?=[^>]*disabled="")(?=[^>]*aria-label="启动故事流程)/)
})

test("导出 SDK 仅发送选中的路线 ID 与录制参数，定点回放不带路线", async t => {
  const sdk = createGodotDebugSdk("demo")
  const send = t.mock.method(globalThis, "fetch", async () => Response.json({ id: "task" }))
  const body = () => JSON.parse(send.mock.calls.at(-1).arguments[1].body)
  const flow = { kind: "flow", flowId: "first", revision: 7 }
  const video = { resolution: "1920x1080", audio: true }
  const route = ["start", "right"]
  await sdk.exportMovie(flow)
  assert.deepEqual(body(), { flowId: "first", revision: 7 })
  await sdk.exportMovie(flow, { ...video, route, start: 10, extra: "ignore" })
  assert.deepEqual(body(), { flowId: "first", revision: 7, ...video, route })
  const line = { ...flow, kind: "replay", nodeId: "talk" }
  await sdk.exportMovie(line, { ...video, start: 1 })
  assert.deepEqual(body(), { flowId: "first", revision: 7, nodeId: "talk", startLine: 1, ...video })
  const step = { kind: "replay", mapId: "square", revision: 3, cutscene: "gate", steps: [{ index: 2 }] }
  await sdk.exportMovie(step, video)
  assert.deepEqual(body(), { mapId: "square", revision: 3, cutscene: "gate", startStep: 2, ...video })
  for (const target of [line, step, { ...line, kind: "scene" }]) await assert.rejects(sdk.exportMovie(target, { route }), /完整故事流程/)
  assert.equal(send.mock.callCount(), 4)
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
    cutscenes: [{ id: "gate", steps: [{ op: "wait", seconds: 0 }, { op: "camera", focus: [0, 0] }] }],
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
    chapter_id: "ch01", scenes: [{ id: "start", title: "序幕", lines: [{ speaker: "narrator", text: "天亮了。" }, { speaker: "narrator", text: "启程。" }] }],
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
  const gameRoot = join(dir, "game")
  await save(join(gameRoot, "project.godot"), {})
  await save(join(gameRoot, "scenes/test/SkillTest.tscn"), {})
  await save(join(gameRoot, "scenes/test/SkillTest.gd"), {})
  const calls = []
  const check = t.mock.fn(async () => ({ version: "live", levelCount: 2 }))
  const stage = t.mock.fn((doc, id) => calls.push([id, doc.stage.preset]))
  const ai = t.mock.fn(async () => ({ summary: "我方胜利", issues: 0, details: ["移动"] }))
  const effects = t.mock.fn(doc => calls.push([doc.assets[1].effectId]))
  const maps = t.mock.fn((doc, id, options) => calls.push([id, doc.mapType ?? "battle", doc.enemyUnits[0]?.name, options.cutscene]))
  const stories = t.mock.fn((doc, id) => calls.push([id, doc.flow.id, doc.nodeId]))
  const debugCaptures = createDebugCaptures()
  const readCapture = t.mock.method(debugCaptures, "read")
  const middleware = t.mock.method(debugCaptures, "middleware")
  const savedWindow = globalThis.window
  const movieFiles = []
  const render = t.mock.fn(async ({ directory, onProgress }) => {
    movieFiles.push(directory)
    onProgress({ phase: "encoding", frames: 45 })
    writeFileSync(join(directory, "output.mp4"), "movie")
    return { frames: 45, fps: 30 }
  })
  const server = createApp({
    gameRoot, godotBin: "mock-godot",
    database: join(dir, "projects.json"), access: "accounts", checkGodotLive: check,
    runDebugBattle: ai, debugCaptures, renderDebugMovie: render, launchMapPreview: maps, launchStoryPreview: stories,
    launchWorldMapPreview: (doc, id) => calls.push([id, doc.points[0].text, doc.startKey]),
    launchStagePreview: stage,
    launchEffectPreview: effects,
  }).listen(0, "127.0.0.1")
  t.after(async () => {
    if (savedWindow === undefined) delete globalThis.window
    else globalThis.window = savedWindow
    await new Promise(resolve => server.close(resolve))
    for (const directory of movieFiles) await rm(directory, { recursive: true, force: true })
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
  assert.deepEqual((await createGodotDebugSdk(other).list()).targets.map(t => t.kind), ["portals", "branches", "media", "godotScene"])
  assert.deepEqual(targets.map(item => item.kind).sort(),
    ["godotScene", "battle", "battle", "cutscene", "effect", "flow", "live", "scene", "stage", "video", "walk", "world", "world",
      "autoBattle", "autoBattle", "portals", "branches", "outcome", "frameStep", "replay", "replay", "diff", "media"].sort())
  assert.equal(new Set(targets.map(item => item.key)).size, targets.length)
  const run = (kind, options) => sdk.run(targets.find(item => item.kind === kind), undefined, options)

  await t.test("工程场景按路径打开或运行，拒绝越界和已经删除的场景", async t => {
    const scene = targets.find(item => item.kind === "godotScene")
    assert.match(scene.description, /冷却规则/)
    const card = renderToStaticMarkup(createElement(DemoGroups, { targets, query: "冷却规则" }))
    assert.ok(card.includes(scene.description))
    assert.match(card, /grid-cols-\[3fr_2fr\][^>]*><button[^>]*在 Godot 编辑器中打开[^]*?<\/button><button[^>]*运行场景/)
    const spawn = t.mock.method(childProcess, "spawn", () => {
      const child = Object.assign(new EventEmitter(), { unref() {} })
      queueMicrotask(() => child.emit("spawn"))
      return child
    })
    syncBuiltinESMExports()
    t.after(() => { spawn.mock.restore(); syncBuiltinESMExports() })
    await run("godotScene", { editor: true })
    await run("godotScene")
    const path = "res://scenes/test/SkillTest.tscn"
    assert.deepEqual(spawn.mock.calls.map(call => call.arguments.slice(0, 2)), [
      ["mock-godot", ["--path", gameRoot, "--editor", path]],
      ["mock-godot", ["--path", gameRoot, path, "--", "--test-scene"]],
    ])
    await assert.rejects(sdk.run({ kind: "godotScene", scene: "../outside.tscn" }), /找不到 Godot 场景/)
    const file = join(gameRoot, "scenes/test/SkillTest.tscn")
    await rm(file)
    await assert.rejects(run("godotScene"), /找不到 Godot 场景/)
    assert.equal(spawn.mock.callCount(), 2)
    await save(file, {})
    const layout = "res://ui/layouts/prep_deployment.tscn"
    const probe = "res://tests/sub/visual_probe.tscn"
    const component = "res://ui/layouts/frame.tscn"
    for (const resource of [layout, probe, component, "res://scenes/test/PrepPreview.tscn", "res://scenes/test/LayoutPreview.tscn"]) {
      const temporaryScene = join(gameRoot, resource.slice(6))
      await save(temporaryScene, {})
      t.after(() => rm(temporaryScene, { force: true }))
    }
    const refreshed = (await sdk.list()).targets
    const find = path => refreshed.find(item => item.scene === path)
    const search = query => renderToStaticMarkup(createElement(DemoGroups, { targets: refreshed, query }))
    assert.ok(search("编队配置").includes("运行场景 " + layout))
    assert.ok(search("frame.tscn").includes("在 Godot 编辑器中打开 " + component))
    assert.ok(search("通用边框").includes("运行场景 " + component))
    await sdk.run(find(layout), undefined, { editor: true })
    await sdk.run(find(layout))
    await sdk.run(find(probe))
    await sdk.run(find(component))
    assert.deepEqual(spawn.mock.calls.slice(2).map(call => call.arguments[1].slice(2)), [
      ["--editor", layout],
      ["res://scenes/test/PrepPreview.tscn", "--", "--preview-layout=" + layout],
      [probe, "--", "--test-scene"],
      ["res://scenes/test/LayoutPreview.tscn", "--", "--preview-layout=" + component],
    ])
  })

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
  await t.test("固定种子和只读报告经受保护的项目接口分发", async () => {
    assert.deepEqual((await run("autoBattle", { seed: 0 })).details, ["移动"])
    assert.deepEqual(ai.mock.calls[0].arguments, [id, { mapId: map.id, revision: map.revision, difficulty: "veteran", seed: 0 }])
    ai.mock.mockImplementationOnce(async () => ({ issues: -1 }))
    await assert.rejects(run("autoBattle"), /有效的检查报告/)
    assert.equal(ai.mock.calls[1].arguments[1].seed, 42)
    for (const kind of ["portals", "branches", "media"]) assert.equal((await run(kind)).issues, 0)
    await assert.rejects(run("diff"), /live 快照清单无效/)
    const badKind = await studioFetch(`/api/v1/projects/${id}/debug/report`, {
      method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ kind: "constructor" }),
    })
    assert.equal(badKind.status, 400)
  })
  await t.test("预览按结果、单帧、台词或镜头启动，拒绝错用调试参数", async () => {
    assert.deepEqual(Object.keys(effects.mock.calls[0].arguments[0]), ["version", "assets"])
    for (const outcome of ["critical", "block", "dodge"]) {
      await run("outcome", { outcome })
      assert.equal(effects.mock.calls.at(-1).arguments[0].debugOutcome, outcome)
    }
    await run("frameStep")
    const snapshot = effects.mock.calls.at(-1).arguments[0]
    assert.equal(snapshot.debugFrameStep, true)
    assert.equal(snapshot.debugOutcome, undefined)
    for (const [document, flags] of [
      [snapshot.assets[0], { debugOutcome: "other" }], [snapshot.assets[0], { debugFrameStep: 1 }],
      [snapshot.assets[0], { debugFrameStep: true, debugOutcome: "block" }],
      [stage.mock.calls[0].arguments[0], { debugFrameStep: true }],
    ]) {
      const result = await studioFetch(`/api/v1/projects/${id}/assets/${document.id}/godot-preview`, {
        method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ document, ...flags }),
      })
      assert.equal(result.status, 400)
    }
    assert.equal(effects.mock.callCount(), 5)
    const [step, line] = targets.filter(t => t.kind === "replay")
    assert.deepEqual(step.steps.map(s => s.index), [1])
    assert.equal(line.lineCount, 2)
    await sdk.run(step)
    await sdk.run(line, undefined, { start: 1 })
    assert.equal(maps.mock.calls.at(-1).arguments[0].previewStartStep, 1)
    assert.equal(stories.mock.calls.at(-1).arguments[0].startLine, 1)
    await assert.rejects(sdk.run(step, undefined, { start: 0 }), /镜头/)
    await assert.rejects(sdk.run(line, undefined, { start: 2 }))
  })
  await t.test("仅指定的演示 POST 携带截图 ID，轮询结果校验 PNG", async () => {
    const uid = randomUUID()
    for (const kind of ["battle", "stage", "outcome", "replay", "scene", "world"]) {
      const n = middleware.mock.callCount()
      await sdk.run(targets.find(target => target.kind === kind), undefined, {}, uid)
      const requests = middleware.mock.calls.slice(n).map(call => call.arguments[0])
      assert.deepEqual(requests.filter(req => req.headers["x-studio-debug-capture"] === uid).map(req => req.method), ["POST"])
    }
    readCapture.mock.mockImplementationOnce(() => ({ status: "failed", error: "脚本出错", dataUrl: "file:///private" }))
    const result = await sdk.capture(uid)
    assert.deepEqual(readCapture.mock.calls.at(-1).arguments, [id, uid])
    assert.equal(result.dataUrl, undefined)
    assert.match(result.captureError, /格式无效/)
    await assert.rejects(sdk.capture(randomUUID()), /过期/)
  })
  await t.test("导出使用当前存档，保留指定台词、镜头与单节点，下载按项目隔离", async () => {
    assert.equal(await sdk.movieStatus(), null)
    const movieTargets = targets.filter(item => ["cutscene", "flow", "scene", "video", "replay"].includes(item.kind))
    assert.equal(movieTargets.length, 6)
    const ids = []
    for (const target of movieTargets) {
      const config = target.kind === "flow" ? {
        resolution: "1920x1080", audio: true, route: selectMovieRoute(target.graph).route,
      } : {}
      if (target.kind === "flow") assert.deepEqual(config.route, ["clip", "talk"])
      const task = await sdk.exportMovie(target, { start: 1, ...config })
      ids.push(task.id)
      const [{ mode, payload, projectId, resolution, audio }] = render.mock.calls.at(-1).arguments
      assert.equal(projectId, id)
      assert.equal(mode, target.mapId ? "cutscene" : "story")
      assert.equal(resolution, config.resolution ?? "1280x800")
      assert.equal(audio, config.audio ?? false)
      assert.deepEqual(payload.route, config.route)
      if (target.mapId) {
        assert.equal(payload.cutscene, "gate")
        assert.equal(payload.document.previewStartStep, target.kind === "replay" ? 1 : undefined)
      } else {
        assert.equal(payload.flow.id, "first")
        assert.equal(payload.nodeId, target.nodeId)
        assert.equal(payload.startLine, target.kind === "replay" ? 1 : undefined)
      }
      const latest = await sdk.movieStatus()
      assert.equal(latest.id, task.id)
      for (const state of [task, latest]) {
        assert.equal(state.resolution, resolution)
        assert.equal(state.audio, audio)
        assert.deepEqual(state.route, config.route)
      }
      assert.equal((await sdk.movieStatus(task.id)).phase, "done")
      assert.equal((await sdk.movieStatus(task.id)).frames, 45)
      assert.equal(await (await sdk.downloadMovie(task.id)).text(), "movie")
      await assert.rejects(createGodotDebugSdk(other).downloadMovie(task.id), /不存在/)
      await assert.rejects(createGodotDebugSdk(other).movieStatus(task.id), /不存在/)
    }
    await assert.rejects(sdk.movieStatus(ids[0]), /过期/)
    await assert.rejects(sdk.downloadMovie(ids[0]), /过期/)
    const last = ids.at(-1)
    assert.ok((await sdk.movieStatus(last)).expiresAt > Date.now())
    assert.equal(await (await sdk.downloadMovie(last)).text(), "movie")
    await writeFile(join(movieFiles.at(-1), "output.mp4"), "changed")
    await assert.rejects(sdk.downloadMovie(last), /已失效/)
    await assert.rejects(sdk.exportMovie(targets.find(item => item.kind === "branches")), /可播放/)
    const flow = { flowId: "first", revision: story.revision }
    for (const body of [
      { mapId: map.id, flowId: "first" }, { ...flow, directory: dir }, { document: {} },
      { ...flow, resolution: "1080p" }, { ...flow, audio: "false" }, { ...flow, route: ["talk"] },
      { ...flow, route: ["clip", "talk"], nodeId: "clip" }, { ...flow, route: Array(500).fill("长".repeat(64)) },
      { mapId: map.id, revision: map.revision, cutscene: "gate", route: ["talk"] },
    ]) {
      const result = await studioFetch(`/api/v1/projects/${id}/debug/movies`, {
        method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body),
      })
      assert.equal(result.status, 400)
    }
    assert.equal(render.mock.callCount(), 6)
  })
  await t.test("录制期间拒绝重复请求和提前下载，录制失败不交付残片", async () => {
    const gate = Promise.withResolvers()
    render.mock.mockImplementationOnce(async ({ onProgress }) => {
      onProgress({ phase: "recording", frames: 12 })
      await gate.promise
      throw new Error("无法加载剧情舞台。")
    })
    const flow = targets.find(t => t.kind === "flow")
    const task = await sdk.exportMovie(flow)
    assert.equal((await sdk.movieStatus(task.id)).frames, 12)
    await assert.rejects(sdk.exportMovie(flow), /正在导出/)
    await assert.rejects(sdk.downloadMovie(task.id), /尚未/)
    gate.resolve()
    const failed = await sdk.movieStatus(task.id)
    assert.equal(failed.phase, "failed")
    assert.match(failed.error, /舞台/)
    await assert.rejects(sdk.downloadMovie(task.id), /尚未/)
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
    for (const kind of ["cutscene", "flow"]) await assert.rejects(sdk.exportMovie(targets.find(t => t.kind === kind)), /更新|刷新/)
    assert.equal(calls.length, count)
  })
  await t.test("非协作者不能读取目录或执行已有校验目标", async () => {
    const count = check.mock.callCount()
    token = (await request("users", { name: "旁观者" })).token
    await assert.rejects(sdk.list(), /作者或协作者/)
    await assert.rejects(run("godotScene"), /作者或协作者/)
    await assert.rejects(run("live"), /作者或协作者/)
    await assert.rejects(run("autoBattle"), /作者或协作者/)
    await assert.rejects(run("media"), /作者或协作者/)
    await assert.rejects(sdk.capture(randomUUID()), /作者或协作者/)
    await assert.rejects(sdk.exportMovie(targets.find(t => t.kind === "flow")), /作者或协作者/)
    await assert.rejects(sdk.movieStatus(), /作者或协作者/)
    await assert.rejects(sdk.downloadMovie(randomUUID()), /作者或协作者/)
    assert.equal(check.mock.callCount(), count)
  })
})
