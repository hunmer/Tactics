import { randomUUID } from "node:crypto"
import { lstatSync, mkdtempSync } from "node:fs"
import { rm } from "node:fs/promises"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { prepareCutsceneRecording } from "./maps.mjs"
import { prepareStoryRecording } from "./story.mjs"
import { renderDebugMovie } from "./debug-movie-render.mjs"

// 只接收目标标识。快照、素材目录、录制驱动和输出路径全部由服务端指定。
function prepare(roots, projectId, body) {
  const map = body?.mapId !== undefined
  const fields = map ? ["mapId", "cutscene", "startStep"] : ["flowId", "nodeId", "startLine", "route"]
  const { resolution = "1280x800", audio = false, ...target } = body ?? {}
  if (typeof audio !== "boolean" || !["1280x800", "1920x1080"].includes(resolution)
    || Object.keys(target).some(key => key !== "revision" && !fields.includes(key))) {
    throw Object.assign(new Error("录制参数无效。"), { status: 400 })
  }
  const options = { ...target, ...roots, projectId }
  if (map) {
    const payload = prepareCutsceneRecording(options)
    const script = payload.document.cutscenes.find(item => item.id === payload.cutscene)
    const start = body.startStep === undefined ? "" : ` · 第 ${body.startStep + 1} 步`
    return { mode: "cutscene", payload, resolution, audio, title: (script.title || script.id) + start }
  }
  const payload = prepareStoryRecording(options)
  const { flow, nodeId, chapters, startLine } = payload
  const node = flow.nodes.find(item => item.id === nodeId)
  const name = node ? chapters[0]?.scenes[0]?.title || node.refId.split("/").pop() : flow.name
  const start = startLine === undefined ? "" : ` · 第 ${startLine + 1} 句`
  return { mode: "story", payload, resolution, audio, title: name + start }
}

function remove(directory) {
  rm(directory, { recursive: true, force: true, maxRetries: 3 }).catch(error => console.warn("清理录制目录失败", error))
}

export function registerDebugMovies(app, { render = renderDebugMovie, ...roots }) {
  const url = "/api/v1/projects/:id/debug/movies"
  const jobs = new Map()
  let busy = false

  function discard(job) {
    jobs.delete(job.state.id)
    clearTimeout(job.timer)
    if (job.file) remove(job.directory)
  }

  async function record(job, { mode, payload }) {
    const { state, projectId, directory } = job
    try {
      const { frames, fps } = await render({
        ...roots, directory, projectId, mode, payload, resolution: state.resolution, audio: state.audio,
        onProgress: ({ phase, frames }) => Object.assign(state, { phase, frames }),
      })
      const file = lstatSync(join(directory, "output.mp4"), { throwIfNoEntry: false })
      if (!file?.isFile() || file.nlink !== 1 || !file.size || !(frames > 0 && fps > 0)) throw new Error("录制未生成有效的 MP4。")
      job.file = file
      Object.assign(state, { phase: "done", frames, fps, bytes: file.size })
    } catch (error) {
      remove(directory)
      state.phase = "failed"
      state.error = error.code ? "导出失败，请检查录制环境和可用磁盘空间。" : error.message
    } finally {
      busy = false
      const ttl = 30 * 60_000
      state.expiresAt = Date.now() + ttl
      job.timer = setTimeout(() => discard(job), ttl).unref()
      if (jobs.size > 4) discard(jobs.values().next().value)
    }
  }

  app.post(url, (req, res, next) => {
    if (!req.is("application/json")) return res.status(415).json({ error: "录制需要 JSON 请求。" })
    if (busy) return res.status(409).json({ error: "已有视频正在导出，请稍后再试。" })
    try {
      const projectId = req.params.id
      const input = prepare(roots, projectId, req.body)
      const directory = mkdtempSync(join(tmpdir(), "studio-godot-preview-"))
      const state = {
        id: randomUUID(), title: input.title, phase: "recording", frames: 0, fps: 30,
        resolution: input.resolution, audio: input.audio, route: input.payload.route,
      }
      const job = { projectId, directory, state }
      busy = true
      jobs.set(state.id, job)
      void record(job, input)
      res.status(202).json(state)
    } catch (error) {
      if (!error.status) return next(error)
      res.status(error.status).json({ error: error.message })
    }
  })

  app.get(url, (req, res) => {
    const job = [...jobs.values()].findLast(item => item.projectId === req.params.id)
    res.set("Cache-Control", "no-store").json(job?.state ?? null)
  })

  function findJob(req, res, next) {
    const job = jobs.get(req.params.jobId)
    res.set("Cache-Control", "no-store")
    if (!job || job.projectId !== req.params.id) return res.status(404).json({ error: "导出记录不存在或已过期，请重新导出。" })
    res.locals.movie = job
    next()
  }
  app.get(url + "/:jobId", findJob, (_req, res) => res.json(res.locals.movie.state))
  app.get(url + "/:jobId/file", findJob, (_req, res) => {
    const job = res.locals.movie
    if (!job.file) return res.status(409).json({ error: "视频尚未导出成功。" })
    const path = join(job.directory, "output.mp4")
    const actual = lstatSync(path, { throwIfNoEntry: false })
    if (!actual?.isFile() || actual.nlink !== 1 || actual.ino !== job.file.ino || actual.dev !== job.file.dev || actual.size !== job.file.size) {
      return res.status(410).json({ error: "录制文件已失效，请重新导出。" })
    }
    res.download(path, `studio-${job.state.id}.mp4`)
  })
}
