import { AsyncLocalStorage } from "node:async_hooks"
import { closeSync, constants, fstatSync, lstatSync, openSync, readSync } from "node:fs"
import { tmpdir } from "node:os"
import { basename, dirname, join } from "node:path"
import { isDebugPng } from "../shared/debugPng.mjs"
import { isUUID } from "./content_publish_core.mjs"

const requests = new AsyncLocalStorage()
const sameFile = (a, b) => a.dev === b.dev && a.ino === b.ino

// 只从启动器分配的临时目录读取两个固定文件。拒绝目录替换、符号链接和硬链接。
function readOutput(job, name, limit) {
  const dir = lstatSync(job.directory)
  if (!dir.isDirectory() || !sameFile(dir, job.root)) throw new Error("截图目录已被替换。")
  const path = join(job.directory, name)
  const file = lstatSync(path, { throwIfNoEntry: false })
  if (!file) return null
  if (!file.isFile() || file.nlink !== 1 || file.size > limit) throw new Error("截图文件无效。")
  const fd = openSync(path, constants.O_RDONLY | (constants.O_NOFOLLOW ?? 0))
  try {
    const actual = fstatSync(fd)
    if (!sameFile(file, actual) || file.size !== actual.size || !sameFile(dir, lstatSync(job.directory))) {
      throw new Error("截图文件已被替换。")
    }
    const bytes = Buffer.alloc(file.size)
    if (readSync(fd, bytes) !== bytes.length) throw new Error("截图不完整。")
    return bytes
  } finally {
    closeSync(fd)
  }
}

function inspect(job, exit) {
  let error
  try {
    // Godot 先写图片，再原子提交 JSON。没有 JSON 时，轮询不可读取尚未写完的图片。
    const bytes = readOutput(job, "failure.json", 64 * 1024)
    if (!bytes) {
      if (!exit) return null
      if (exit.code === 0 && !exit.signal) return { status: "closed" }
      error = `Godot 异常退出（${exit.signal || "退出码 " + exit.code}）。`
    } else {
      const failure = JSON.parse(bytes.toString("utf8"))
      if (typeof failure?.error !== "string" || !failure.error.trim()) throw new Error()
      error = failure.error.trim()
      if (typeof failure.captureError === "string" && failure.captureError.trim()) {
        return { status: "failed", error, captureError: failure.captureError.trim() }
      }
    }
  } catch {
    return { status: "failed", error: "Godot 失败报告无效。", captureError: "无法安全读取截图记录。" }
  }
  try {
    const png = readOutput(job, "failure.png", 8 * 1024 * 1024)
    if (isDebugPng(png)) return { status: "failed", error, dataUrl: "data:image/png;base64," + png.toString("base64") }
  } catch {
    // 无论图片是否可用，都要保留首次错误。
  }
  return { status: "failed", error, captureError: "未取得有效的失败截图。" }
}

// 特效预览的入口只传快照，其余入口额外核对档案 ID。
export function beginDebugCapture(projectId, directory) {
  const request = requests.getStore()
  if (!request) return
  if (projectId !== undefined && request.projectId !== projectId) throw new Error("预览档案不匹配。")
  return request.begin(directory)
}

export function createDebugCaptures({ limit = 12, ttlMs = 5 * 60_000 } = {}) {
  const running = new Map()
  const finished = new Map()

  function check(key, job, exit) {
    if (running.get(key) !== job) return
    const result = inspect(job, exit)
    if (!result) return { status: "running" }
    running.delete(key)
    if (finished.size >= limit) {
      const oldest = finished.keys().next().value
      clearTimeout(finished.get(oldest).timer)
      finished.delete(oldest)
    }
    const timer = setTimeout(() => finished.delete(key), ttlMs).unref()
    finished.set(key, { result, timer })
    return result
  }

  function begin(key, directory) {
    if (running.has(key) || finished.has(key)) throw new Error("截图 ID 已使用。")
    if (dirname(directory) !== tmpdir() || !/^studio-godot-preview-[a-zA-Z0-9]+$/.test(basename(directory))) {
      throw new Error("无效的截图目录。")
    }
    const root = lstatSync(directory)
    if (!root.isDirectory()) throw new Error("无效的截图目录。")
    const job = { directory, root }
    running.set(key, job)
    return {
      finish(code, signal) { check(key, job, { code, signal }) },
      cancel() { if (running.get(key) === job) running.delete(key) },
    }
  }

  function middleware(request, response, next) {
    const captureId = request.headers["x-studio-debug-capture"]
    if (request.method !== "POST" || captureId === undefined) return next()
    const projectId = request.params.id
    if (!isUUID(projectId) || !isUUID(captureId)) return response.status(400).json({ error: "无效的档案或截图 ID。" })
    const key = projectId + "/" + captureId
    if (running.has(key) || finished.has(key)) return response.status(409).json({ error: "截图 ID 已使用。" })
    return requests.run({ projectId, begin: directory => begin(key, directory) }, next)
  }

  function read(projectId, captureId) {
    if (!isUUID(projectId) || !isUUID(captureId)) return null
    const key = projectId + "/" + captureId
    return running.has(key) ? check(key, running.get(key)) : finished.get(key)?.result ?? null
  }

  return { middleware, read }
}
