import assert from "node:assert/strict"
import { randomUUID } from "node:crypto"
import { existsSync, mkdtempSync, readFileSync, rmSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import test from "node:test"
import { GAME_ROOT } from "../game-paths.mjs"
import { createDebugBattle } from "./debug-battle.mjs"
import { levelPath, saveLevelEnvelope } from "./levels.mjs"
import { mapPath, saveMapEnvelope } from "./map-storage.mjs"

const projectId = randomUUID()
const input = { mapId: randomUUID(), revision: 3, difficulty: "regular", seed: 42 }
const duel = {
  id: "ai_duel", name: "对战", rows: ["....."],
  playerUnits: [{ class: "swordsman", name: "罗兰", x: 0, y: 0 }],
  enemyUnits: [{ class: "berserker", name: "重斧", x: 4, y: 0 }],
  difficultyUnits: { regular: { enemyUnits: [{ class: "archer", name: "弓手", x: 3, y: 0 }] } },
}

function fixture(t, document = duel) {
  const root = mkdtempSync(join(tmpdir(), "debug-battle-"))
  t.after(() => rmSync(root, { recursive: true, force: true }))
  saveMapEnvelope(mapPath(root, projectId, input.mapId), { id: input.mapId, revision: 3, document })
  return { mapsRoot: root, assetsRoot: root, gameRoot: GAME_ROOT, godotBin: process.env.GODOT }
}

test("按地图修订、选定阵容和关卡配置生成临时快照，僵持必须提示", async t => {
  const config = fixture(t)
  const level = randomUUID()
  const victory = { type: "defend_turns", turns: 6 }
  saveLevelEnvelope(levelPath(config.mapsRoot, projectId, level), { id: level, document: { mapId: input.mapId, victory } })
  let snapshot
  const run = createDebugBattle(config, async (_, args, options) => {
    assert.deepEqual(args.slice(0, 6), ["--headless", "--path", GAME_ROOT, "--script", "res://tools/studio_debug_battle.gd", "--"])
    assert.ok(options.windowsHide && options.timeout > 0)
    snapshot = args[6]
    assert.equal(args[7], "42")
    const map = JSON.parse(readFileSync(snapshot, "utf8"))
    assert.deepEqual(map.enemyUnits, duel.difficultyUnits.regular.enemyUnits)
    assert.deepEqual(map.victory, victory)
    assert.ok(!map.difficultyUnits)
    const report = { seed: 42, reason: "max_turns", turns: 50, steps: 100, details: ["开场"],
      positions: [{ faction: "player", x: 1, y: 0 }, { faction: "enemy", x: 3, y: 0 }] }
    return { stdout: "Godot\r\nSTUDIO_DEBUG_BATTLE " + JSON.stringify(report) + "\r\n" }
  })
  const first = run(projectId, input)
  await assert.rejects(run(projectId, input), /正在运行/)
  const report = await first
  assert.equal(report.issues, 1)
  assert.match(report.summary, /僵持.*50 回合.*种子 42/)
  assert.match(report.battleMapImage, /^data:image\/svg\+xml;base64,/)
  assert.equal(existsSync(snapshot), false)
})

test("拒绝非法参数、过期地图、跨档案、场景和单方战场", async t => {
  const run = createDebugBattle(fixture(t))
  await assert.rejects(run("../", input), /有效/)
  await assert.rejects(run(randomUUID(), input), /找不到地图/)
  for (const fields of [{ seed: -1 }, { seed: 0.1 }, { seed: 2147483648 }, { seed: "42" }]) {
    await assert.rejects(run(projectId, { ...input, ...fields }), /种子/)
  }
  for (const fields of [{ mapId: "../" }, { difficulty: "unknown" }, { args: ["--script"] }]) {
    await assert.rejects(run(projectId, { ...input, ...fields }), /有效/)
  }
  await assert.rejects(run(projectId, { ...input, revision: 2 }), /地图已更新/)
  await assert.rejects(run(projectId, { ...input, difficulty: "squire" }), /阵容不存在/)
  for (const fields of [{ mapType: "scene" }, { playerUnits: [] }]) {
    await assert.rejects(createDebugBattle(fixture(t, { ...duel, ...fields }))(projectId, input), /双方阵容/)
  }
})

test("超时、脚本报错和非本次种子的战报均不算通过，释放并发锁并清理快照", async t => {
  const paths = []
  const run = createDebugBattle(fixture(t), async (_, args) => {
    paths.push(args[6])
    if (paths.length === 1) throw Object.assign(new Error(args[6]), { killed: true })
    const report = { seed: paths.length === 2 ? 42 : 43, reason: "victory", turns: 1, steps: 1, details: ["开场"] }
    return { stdout: "STUDIO_DEBUG_BATTLE " + JSON.stringify(report), stderr: paths.length === 2 ? "SCRIPT ERROR: test" : "" }
  })
  await assert.rejects(run(projectId, input), /超时/)
  await assert.rejects(run(projectId, input), /有效的 AI 对战报告/)
  await assert.rejects(run(projectId, input), /有效的 AI 对战报告/)
  assert.ok(paths.every(path => !existsSync(path)))
})

if (process.env.GODOT) test("真实 Godot 双方托管，同种子复现开场、走位和胜负", async t => {
  const run = createDebugBattle(fixture(t))
  const first = await run(projectId, input)
  assert.equal(first.issues, 0)
  assert.match(first.summary, /胜利.*回合.*种子 42/)
  assert.ok(first.details.some(line => line.includes("弓手 (3,0)")))
  assert.ok(first.details.some(line => /移动 \(\d+,\d+\) → \(\d+,\d+\)/.test(line)))
  assert.deepEqual(await run(projectId, input), first)
})
