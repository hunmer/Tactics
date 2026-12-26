import { execFile } from "node:child_process"
import { mkdtemp, rm, writeFile } from "node:fs/promises"
import { tmpdir } from "node:os"
import { join, resolve } from "node:path"
import { promisify } from "node:util"
import { isUUID } from "./content_publish_core.mjs"
import { resolveGodotBinary } from "./godot-preview.mjs"
import { listLevelEnvelopes } from "./levels.mjs"
import { mapPath, readMapEnvelope } from "./map-storage.mjs"
import { renderMapThumbnail } from "./mapThumbnail.mjs"
import { hasBattleSides, prepareMapPreview } from "./maps.mjs"

const MARKER = "STUDIO_DEBUG_BATTLE "
const outcomes = { victory: "我方胜利", defeat: "敌方胜利", max_turns: "僵持，达到回合上限", max_steps: "僵持，达到行动上限" }

function failure(message, status = 400) {
  return Object.assign(new Error(message), { status })
}

function battlefield(mapsRoot, assetsRoot, projectId, { mapId, revision, difficulty }) {
  const map = readMapEnvelope(mapPath(mapsRoot, projectId, mapId))
  if (map?.id !== mapId) throw failure("找不到地图草稿。", 404)
  if (map.revision !== revision) throw failure("地图已更新，请刷新目标后重试。", 409)
  const units = map.document.difficultyUnits?.[difficulty]
  if (difficulty !== "veteran" && !units) throw failure("该阵容不存在，请刷新目标后重试。")
  const level = listLevelEnvelopes(mapsRoot, projectId).find(entry => entry.document?.mapId === mapId)
  const { document, error } = prepareMapPreview({ ...map.document, ...units }, level, "battle", assetsRoot, projectId)
  if (error) throw failure(error)
  if (document.mapType === "scene" || !hasBattleSides(document)) throw failure("AI 对战需要配齐双方阵容的战场。")
  return document
}

function parseReport({ stdout, stderr }, seed, document) {
  const lines = stdout.split(/\r?\n/).filter(line => line.startsWith(MARKER))
  const report = lines.length === 1 && JSON.parse(lines[0].slice(MARKER.length))
  if (stderr?.includes("SCRIPT ERROR:") || report?.seed !== seed || !Object.hasOwn(outcomes, report.reason)
    || !Number.isSafeInteger(report.turns) || report.turns < 1 || !Number.isSafeInteger(report.steps) || report.steps < 0
    || !Array.isArray(report.details) || !report.details.length || !report.details.every(line => typeof line === "string")) {
    throw failure("未取得有效的 AI 对战报告。", 503)
  }
  const result = {
    summary: `${outcomes[report.reason]} · ${report.turns} 回合 · ${report.steps} 步 · 种子 ${seed}`,
    details: report.details,
    issues: report.reason.startsWith("max_") ? 1 : 0,
  }
  // 托管进程没有视口。僵持时按最后一回合的存活单位生成工作台地图视图。
  if (result.issues && Array.isArray(report.positions) && report.positions.length) {
    const field = { ...document, playerUnits: [], enemyUnits: [] }
    for (const unit of report.positions) {
      if (unit.faction === "player") field.playerUnits.push(unit)
      if (unit.faction === "enemy") field.enemyUnits.push(unit)
    }
    result.battleMapImage = renderMapThumbnail(field) ?? undefined
  }
  return result
}

export function createDebugBattle({ gameRoot, godotBin, mapsRoot, assetsRoot }, run = promisify(execFile)) {
  const binary = resolveGodotBinary(godotBin)
  let busy = false
  return async (projectId, input) => {
    if (!isUUID(projectId) || !isUUID(input?.mapId) || Object.keys(input).length !== 4
      || !Number.isSafeInteger(input.revision) || input.revision < 1
      || !["squire", "regular", "veteran"].includes(input.difficulty)) throw failure("请选择有效的地图、修订和阵容。")
    const { seed } = input
    if (!Number.isInteger(seed) || seed < 0 || seed > 2147483647) throw failure("种子必须是 0 到 2147483647 之间的整数。")
    if (busy) throw failure("另一场 AI 对战正在运行，请稍后重试。", 409)
    busy = true
    let directory
    try {
      const document = battlefield(mapsRoot, assetsRoot, projectId, input)
      directory = await mkdtemp(join(tmpdir(), "studio-ai-"))
      const path = join(directory, "map.json")
      await writeFile(path, JSON.stringify(document), { mode: 0o600 })
      const result = await run(binary, [
        "--headless", "--path", gameRoot, "--script", "res://tools/studio_debug_battle.gd", "--",
        path, String(seed), "--studio-balance=" + resolve(mapsRoot, projectId, "balance.json"),
      ], { windowsHide: true, timeout: 30_000, maxBuffer: 2 * 1024 * 1024 })
      return parseReport(result, seed, document)
    } catch (error) {
      if (error.status) throw error
      if (error.killed) throw failure("AI 对战超时，请检查战场规模后重试。", 504)
      if (["ENOENT", "EACCES"].includes(error.code)) throw failure("无法启动 Godot，请检查 GODOT_BIN。", 503)
      if (error.code === 2) throw failure("Godot 无法载入战场，请检查单位、部署和关卡设置。")
      throw failure("AI 对战失败，请检查战场数据和 Godot 工程配置。", 503)
    } finally {
      busy = false
      if (directory) await rm(directory, { recursive: true, force: true })
    }
  }
}
