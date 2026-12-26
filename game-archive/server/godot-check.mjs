import { execFile } from "node:child_process"
import { existsSync } from "node:fs"
import { join, resolve } from "node:path"
import { promisify } from "node:util"
import { isUUID } from "./content_publish_core.mjs"
import { resolveGodotBinary } from "./godot-preview.mjs"

const MARKER = "STUDIO_DEBUG_CHECK "

export function createGodotCheck({ gameRoot, godotBin, database, releasesRoot }, run = promisify(execFile)) {
  const binary = resolveGodotBinary(godotBin)
  let busy = false
  return async function check(projectId) {
    if (!isUUID(projectId)) throw new Error("档案 ID 无效。")
    if (busy) throw new Error("Godot 正在校验其他请求，请稍后重试。")
    busy = true
    try {
      const { stdout, stderr } = await run(binary, [
        "--headless", "--path", gameRoot, "--script", "res://tools/studio_debug_check.gd", "--", projectId,
      ], {
        windowsHide: true, timeout: 30_000, maxBuffer: 256 * 1024,
        env: { ...process.env, STUDIO_DATABASE: resolve(database), STUDIO_RELEASES_ROOT: resolve(releasesRoot) },
      })
      const lines = stdout.split(/\r?\n/).filter(line => line.startsWith(MARKER))
      // 无窗口进程可能输出系统证书或日志目录告警，校验只依赖脚本与 SDK 的结果。
      if (lines.length === 1 && !stderr?.includes("SCRIPT ERROR:")) {
        const report = JSON.parse(lines[0].slice(MARKER.length))
        if (report?.projectId === projectId && report.version === "live" && Number.isSafeInteger(report.levelCount) && report.levelCount > 0) {
          return { version: report.version, levelCount: report.levelCount }
        }
      }
    } catch (error) {
      if (error.killed) throw new Error("Godot 校验超时，请稍后重试。")
      if (["ENOENT", "EACCES"].includes(error.code)) throw new Error("无法启动 Godot，请检查 GODOT_BIN。")
      if (error.code === 2) {
        if (!existsSync(join(releasesRoot, projectId, "live", "manifest.json"))) {
          throw new Error("未找到 live 快照，请确认已发布战役并重新保存有效关卡。")
        }
        throw new Error("Godot SDK 校验失败，请检查战役关卡和素材后重新保存。")
      }
    } finally {
      busy = false
    }
    throw new Error("未取得有效的 Godot 校验结果，请检查工作室的 Godot 工程配置。")
  }
}
