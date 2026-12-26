import assert from "node:assert/strict"
import { resolve } from "node:path"
import test from "node:test"
import { FIXED_PROJECT_ID as id, GAME_ROOT } from "../game-paths.mjs"
import { createGodotCheck } from "./godot-check.mjs"

const config = { gameRoot: GAME_ROOT, godotBin: "godot-test", database: "test/db.json", releasesRoot: "test/live-root" }
const report = (fields = {}) => "STUDIO_DEBUG_CHECK " + JSON.stringify({ projectId: id, version: "live", levelCount: 3, ...fields })

test("只启动固定的无窗口 SDK 脚本，传入服务端路径，仅返回该项目的实时关卡数", async () => {
  let calls = 0
  const check = createGodotCheck(config, async (binary, args, options) => {
    calls++
    assert.equal(binary, config.godotBin)
    assert.deepEqual(args, ["--headless", "--path", GAME_ROOT, "--script", "res://tools/studio_debug_check.gd", "--", id])
    assert.equal(options.env.STUDIO_DATABASE, resolve(config.database))
    assert.equal(options.env.STUDIO_RELEASES_ROOT, resolve(config.releasesRoot))
    assert.ok(options.timeout > 0 && options.windowsHide)
    return { stdout: "Godot Engine\r\n" + report({ root: GAME_ROOT }) + "\r\n" }
  })
  await assert.rejects(check("--script"), /档案 ID/)
  const first = check(id)
  await assert.rejects(check(id), /正在校验/)
  assert.deepEqual(await first, { version: "live", levelCount: 3 })
  assert.equal(calls, 1)
})

test("拒绝无效报告、重复报告、其他项目、发布版及脚本异常", async () => {
  for (const stdout of [
    "", "STUDIO_DEBUG_CHECK {", report() + "\n" + report(), report({ projectId: "other" }),
    report({ version: "1" }), report({ levelCount: -1 }), report({ levelCount: 1.5 }),
  ]) {
    await assert.rejects(createGodotCheck(config, async () => ({ stdout }))(id), /未取得有效/)
  }
  await assert.rejects(createGodotCheck(config, async () => ({ stdout: report(), stderr: "SCRIPT ERROR: test" }))(id), /未取得有效/)
})

test("启动失败、缺少 live、非零退出和超时均失败，不泄漏路径，后续可重试", async () => {
  for (const [failure, expected] of [
    [{ code: "ENOENT" }, /GODOT_BIN/], [{ code: 2 }, /未找到 live/],
    [{ code: 1 }, /未取得有效/], [{ killed: true }, /超时/],
  ]) {
    let attempt = 0
    const check = createGodotCheck(config, async () => {
      if (++attempt === 1) throw Object.assign(new Error(GAME_ROOT), failure, { stdout: report() })
      return { stdout: report() }
    })
    await assert.rejects(check(id), error => expected.test(error.message) && !error.message.includes(GAME_ROOT))
    assert.equal((await check(id)).levelCount, 3)
  }
})
