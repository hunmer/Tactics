import { spawn } from "node:child_process"
import { once } from "node:events"
import { lstat, rm, writeFile } from "node:fs/promises"
import { join, resolve } from "node:path"
import { createInterface } from "node:readline"
import { REPO_ROOT } from "../game-paths.mjs"
import { isUUID } from "./content_publish_core.mjs"
import { writePreviewSources } from "./godot-preview.mjs"

const FPS = 30
const TIMEOUT = 18 * 60_000 // Godot 600 秒，编码 300 秒，解码 120 秒，留出清理时间。
class MovieError extends Error {}

function diagnostic(line) {
  const message = line.match(/\[studio-record\]\s*(.+)/)?.[1]?.trim()
  if (message) return /[\\/]|[a-z]:/i.test(message) ? "Godot 无法读取录制所需的文件。" : message.slice(0, 240)
  if (line.includes("Hidden recording requires Windows")) return "隐藏录制仅支持 Windows。"
  if (line.includes("Install ffprobe")) return "原声或 1080p 导出需要 FFprobe，请检查 FFmpeg 工具安装。"
  if (line.includes("Movie resolution mismatch")) return "录制尺寸与所选分辨率不符，请检查图形环境。"
  if (line.includes("Movie duration mismatch") || line.includes("Unexpected movie tracks")) return "音视频轨道或时长校验失败，请检查剧情媒体。"
  if (line.includes("Install ffmpeg") || line.includes("Specify the Godot GUI")) return "请检查 FFmpeg 和 GODOT_BIN 配置。"
  if (line.includes("subprocess.TimeoutExpired:")) return "录制超时，请缩短片段。"
  if (line.includes("SCRIPT ERROR:")) return "Godot 录制脚本发生错误。"
}

async function record(args, onProgress, launch) {
  const child = launch("python3", ["-u", "-X", "utf8", "tools/record_game.py", ...args], {
    cwd: REPO_ROOT, windowsHide: true, timeout: TIMEOUT, stdio: ["ignore", "pipe", "pipe"],
  })
  let error, encoded, verified, done
  createInterface({ input: child.stderr }).on("line", line => { error ??= diagnostic(line) })
  createInterface({ input: child.stdout }).on("line", line => {
    const match = line.match(/^STUDIO_MOVIE (recording|encoding|verifying|done) (\d+)$/)
    if (!match) return
    const phase = match[1], frames = Number(match[2])
    if (phase === "done") {
      done = frames
      return
    }
    if (phase === "encoding") encoded = frames
    if (phase === "verifying") verified = frames
    onProgress?.({ phase, frames })
  })
  const [code] = await once(child, "close")
  if (child.killed) throw new MovieError("录制超时，请缩短片段。")
  if (error) throw new MovieError(error)
  if (code !== 0 || !Number.isSafeInteger(done) || done < 1 || done !== encoded || done !== verified) {
    throw new MovieError("未取得完整且通过解码校验的视频，请检查剧情和录制环境。")
  }
  return done
}

export async function renderDebugMovie({
  gameRoot, godotBin, assetsRoot, projectId, directory, mode, payload, onProgress, resolution = "1280x800", audio = false,
}, launch = spawn) {
  if (!isUUID(projectId) || !["story", "cutscene"].includes(mode)) throw new MovieError("录制档案或模式无效。")
  if (typeof audio !== "boolean" || !["1280x800", "1920x1080"].includes(resolution)) throw new MovieError("录制参数无效。")
  const folder = resolve(directory)
  const input = join(folder, "input.json")
  const output = join(folder, "output.mp4")
  const privateFiles = []
  try {
    await writePreviewSources(folder, assetsRoot, projectId)
    privateFiles.push(join(folder, "sources.json"))
    await writeFile(input, JSON.stringify(payload), { mode: 0o600, flag: "wx" })
    privateFiles.push(input)
    const frames = await record([
      output, "--progress", "--window", "hidden", "--fps", String(FPS), "--game-root", resolve(gameRoot),
      "--resolution", resolution, ...(audio ? ["--audio"] : []),
      ...(godotBin ? ["--godot", godotBin] : []),
      "--driver", "res://tools/record_studio_story.gd", "--arg", mode, "--arg", input, "--arg=--studio-assets-root=" + folder,
    ], onProgress, launch)
    const file = await lstat(output).catch(() => null)
    if (!file?.isFile() || file.nlink !== 1 || !file.size) throw new MovieError("未生成有效的视频文件。")
    return { frames, fps: FPS }
  } catch (error) {
    if (error instanceof MovieError) throw error
    if (error.code === "ENOENT" && error.syscall?.startsWith("spawn")) throw new MovieError("无法启动 Python 3，请检查 python3 命令。")
    throw new MovieError("无法准备或执行录制，请检查工作室目录和录制环境。")
  } finally {
    await Promise.all(privateFiles.map(file => rm(file, { force: true }))).catch(() => {
      throw new MovieError("无法清理录制临时文件。")
    })
  }
}
