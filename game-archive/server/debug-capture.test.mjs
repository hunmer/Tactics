import assert from "node:assert/strict"
import childProcess from "node:child_process"
import { randomUUID } from "node:crypto"
import { EventEmitter, once } from "node:events"
import { existsSync, linkSync, mkdtempSync, rmSync, symlinkSync, writeFileSync } from "node:fs"
import { syncBuiltinESMExports } from "node:module"
import { tmpdir } from "node:os"
import { dirname, join } from "node:path"
import test from "node:test"
import { setTimeout as delay } from "node:timers/promises"
import { GAME_ROOT } from "../game-paths.mjs"
import { createApp } from "./app.mjs"
import { createDebugCaptures, beginDebugCapture } from "./debug-capture.mjs"
import { createGodotEffectPreview, createGodotPreview, createGodotStagePreview, createGodotStoryPreview, createGodotWorldMapPreview } from "./godot-preview.mjs"
import { encodeRgbaPng } from "./thumbnails.mjs"

const project = randomUUID()
const png = encodeRgbaPng(1, 1, Buffer.from([0, 0, 0, 255]))
const dataUrl = "data:image/png;base64," + png.toString("base64")
const header = "x-studio-debug-capture"
const middleware = (captures, capture, next, id = project, method = "POST") => {
  const response = { status(code) { return { json: () => code } } }
  return captures.middleware({ method, params: { id }, headers: { [header]: capture } }, response, next)
}

function fixture(t, captures = createDebugCaptures(), id = randomUUID()) {
  const dir = mkdtempSync(join(tmpdir(), "studio-godot-preview-"))
  t.after(() => rmSync(dir, { recursive: true, force: true }))
  const job = middleware(captures, id, () => beginDebugCapture(project, dir))
  return {
    dir, id, job, read: () => captures.read(project, id),
    failure: metadata => writeFileSync(join(dir, "failure.json"), JSON.stringify(metadata)),
  }
}

test("普通预览不采集，拒绝非 UUID、路径、重复 ID，隔离档案与服务实例", () => {
  const captures = createDebugCaptures()
  const id = randomUUID()
  assert.equal(middleware(captures, undefined, () => beginDebugCapture(project, "")), undefined)
  assert.equal(middleware(captures, id, () => beginDebugCapture(project, ""), project, "GET"), undefined)
  assert.equal(middleware(captures, "../failure", assert.fail), 400)
  assert.equal(middleware(captures, id, assert.fail, "../"), 400)
  assert.throws(() => middleware(captures, id, () => beginDebugCapture(randomUUID(), "")), /档案/)
  assert.equal(captures.read(project, "../"), null)
  assert.equal(captures.read(project, id), null)
})

test("HTTP 请求经地图 JSON 解析和异步预览仍能轮询本档案截图", async t => {
  const dir = mkdtempSync(join(tmpdir(), "studio-godot-preview-"))
  let job
  const server = createApp({
    database: join(dir, "projects.json"),
    async launchMapPreview(_, projectId) {
      await delay(1)
      job = beginDebugCapture(projectId, dir)
    },
  }).listen(0, "127.0.0.1")
  t.after(async () => {
    await new Promise(resolve => server.close(resolve))
    rmSync(dir, { recursive: true, force: true })
  })
  await once(server, "listening")
  const base = `http://127.0.0.1:${server.address().port}/api/v1/projects`
  const post = (url, body, headers = {}) => fetch(url, {
    method: "POST", body: JSON.stringify(body), headers: { "Content-Type": "application/json", ...headers },
  })
  const url = async name => base + "/" + (await (await post(base, { name })).json()).project.id
  const first = await url("预览")
  const second = await url("其他")
  const map = { document: {
    id: "preview", name: "草稿", rows: ["..."],
    playerUnits: [{ class: "swordsman", name: "罗兰", x: 0, y: 0 }],
    enemyUnits: [{ class: "berserker", name: "血斧", x: 2, y: 0 }],
  } }
  const saved = await post(first + "/maps", map)
  const created = await saved.json()
  assert.equal(saved.status, 201, created.error)
  const id = randomUUID()
  const launch = await post(first + "/maps/" + created.id + "/godot-preview", map, { [header]: id })
  assert.equal(launch.status, 204, await launch.text())
  const path = "/debug/captures/" + id
  assert.deepEqual(await (await fetch(first + path)).json(), { status: "running" })
  writeFileSync(join(dir, "failure.png"), png)
  writeFileSync(join(dir, "failure.json"), JSON.stringify({ error: "故障" }))
  const result = await fetch(first + path)
  assert.equal(result.headers.get("Cache-Control"), "no-store")
  assert.deepEqual(await result.json(), { status: "failed", error: "故障", dataUrl })
  assert.equal((await fetch(second + path)).status, 404)
  job.finish(0)
})

test("运行中按发布顺序读取首个失败结果，缓存后不再读取临时目录", t => {
  const captures = createDebugCaptures()
  const { dir, job, id, read, failure } = fixture(t, captures)
  assert.equal(middleware(captures, id, assert.fail), 409)
  assert.equal(captures.read(randomUUID(), id), null)
  assert.equal(createDebugCaptures().read(project, id), null)
  writeFileSync(join(dir, "failure.png"), png)
  assert.deepEqual(read(), { status: "running" })
  failure({ error: "剧场异常", dataUrl: "file:///other.png" })
  assert.deepEqual(read(), { status: "failed", error: "剧场异常", dataUrl })
  failure({ error: "后续错误" })
  job.finish(0)
  assert.deepEqual(read(), { status: "failed", error: "剧场异常", dataUrl })
})

test("退出前收取截图，区分正常关闭、无图异常、信号和游戏声明的采集错误", t => {
  const closed = fixture(t)
  closed.job.finish(0)
  assert.deepEqual(closed.read(), { status: "closed" })
  for (const [code, signal] of [[17, null], [null, "SIGTERM"]]) {
    const crash = fixture(t)
    crash.job.finish(code, signal)
    const result = crash.read()
    assert.equal(result.status, "failed")
    assert.ok(result.error.includes(String(signal || code)) && result.captureError && !result.dataUrl)
  }
  const noShot = fixture(t)
  noShot.failure({ error: "失败", captureError: "无画面" })
  noShot.job.finish(1)
  assert.deepEqual(noShot.read(), { status: "failed", error: "失败", captureError: "无画面" })
})

test("不跟随目录链接、硬链接，不接收伪造或超限的 PNG 和 JSON", t => {
  const other = fixture(t)
  other.failure({ error: "另一档案的秘密" })
  writeFileSync(join(other.dir, "failure.png"), png)
  const unsafe = fixture(t)
  rmSync(unsafe.dir, { recursive: true, force: true })
  symlinkSync(other.dir, unsafe.dir, "junction")
  unsafe.job.finish(1)
  assert.equal(unsafe.read().status, "failed")
  assert.doesNotMatch(JSON.stringify(unsafe.read()), /另一档案/)
  for (const bytes of ["非图片", Buffer.alloc(8 * 1024 * 1024 + 1), png.subarray(0, -1), null]) {
    const bad = fixture(t)
    const path = join(bad.dir, "failure.png")
    if (bytes) writeFileSync(path, bytes)
    else linkSync(join(other.dir, "failure.png"), path)
    bad.failure({ error: "失败" })
    const result = bad.read()
    assert.equal(result.status, "failed")
    assert.ok(result.captureError && !result.dataUrl)
  }
  for (const content of ["{", "{}", JSON.stringify({ error: "x".repeat(65536) })]) {
    const bad = fixture(t)
    writeFileSync(join(bad.dir, "failure.json"), content)
    bad.job.finish(0)
    assert.equal(bad.read().status, "failed")
    assert.ok(bad.read().captureError && !bad.read().dataUrl)
  }
})

test("已关闭或失败的缓存受数量与有效期限制，旧进程无法覆盖复用 ID", async t => {
  const captures = createDebugCaptures({ limit: 1, ttlMs: 20 })
  const first = fixture(t, captures)
  first.failure({ error: "第一次", captureError: "无画面" })
  assert.equal(first.read().status, "failed")
  const second = fixture(t, captures)
  second.job.finish(0)
  assert.equal(first.read(), null)
  const current = fixture(t, captures, first.id)
  first.job.finish(1)
  assert.equal(current.read().status, "running")
  await delay(35)
  assert.equal(second.read(), null)
  current.job.cancel()
  assert.equal(current.read(), null)
})

test("五类并发启动各用自己的快照目录，退出前保存首个错误，未启用时不传截图参数", async t => {
  const launches = []
  const spawn = t.mock.method(childProcess, "spawn", (binary, args) => {
    const child = Object.assign(new EventEmitter(), { unref() {} })
    const flags = args.slice(args.indexOf("--") + 1)
    const dir = dirname(flags[0].split("=")[1])
    launches.push({ child, dir, flags })
    queueMicrotask(() => binary === "missing"
      ? child.emit("error", Object.assign(new Error(), { code: "ENOENT" }))
      : child.emit("spawn"))
    return child
  })
  syncBuiltinESMExports()
  t.after(() => {
    spawn.mock.restore()
    syncBuiltinESMExports()
  })
  const captures = createDebugCaptures()
  const factories = [createGodotPreview, createGodotStoryPreview, createGodotStagePreview, createGodotEffectPreview, createGodotWorldMapPreview]
  const ids = factories.map(() => randomUUID())
  const config = { gameRoot: GAME_ROOT, godotBin: "mock-godot" }
  await Promise.all(factories.map((factory, i) => middleware(captures, ids[i], async () => {
    await factory(config)({ chapters: [] }, factory === createGodotEffectPreview ? undefined : project)
  })))
  assert.equal(launches.length, 5)
  for (const { child, flags, dir } of launches) {
    assert.ok(flags.includes("--studio-debug-capture=" + dir))
    const error = flags[0].split("=")[0]
    assert.equal(flags.includes("--test-bgm"), error === "--story-flow-preview", "仅故事试玩开启测试场景音乐")
    writeFileSync(join(dir, "failure.png"), png)
    writeFileSync(join(dir, "failure.json"), JSON.stringify({ error }))
    child.emit("exit", 1)
  }
  const names = ["studio-map-preview", "story-flow-preview", "studio-stage-preview", "studio-effect-preview", "studio-world-map-preview"]
  for (const [index, id] of ids.entries()) {
    assert.deepEqual(captures.read(project, id), { status: "failed", dataUrl, error: "--" + names[index] })
  }
  await createGodotPreview(config)({}, project)
  assert.ok(!launches.at(-1).flags.some(flag => flag.startsWith("--studio-debug-capture=")))
  launches.at(-1).child.emit("exit", 0)
  const failedId = randomUUID()
  const missing = createGodotPreview({ ...config, godotBin: "missing" })
  await assert.rejects(middleware(captures, failedId, () => missing({}, project)), /无法启动/)
  assert.equal(captures.read(project, failedId), null)
  for (let i = 0; i < 50 && launches.some(item => existsSync(item.dir)); i++) await delay(10)
  assert.ok(launches.every(item => !existsSync(item.dir)))
})
