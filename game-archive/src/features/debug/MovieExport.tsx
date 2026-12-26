import { useEffect, useMemo, useState } from "react"
import { CircleAlert, CircleCheck, Download, LoaderCircle, RefreshCw } from "lucide-react"
import { Button } from "@/components/ui/button"
import { createGodotDebugSdk, type DebugMovie, type DebugOptions, type DebugTarget } from "./godotSdk"

const phases = { recording: "正在录制", encoding: "正在编码", verifying: "正在校验", done: "导出完成", failed: "导出失败" }
const errorText = (cause: unknown) => cause instanceof Error ? cause.message : String(cause)
const pending = (movie: DebugMovie | null) => !!movie && movie.phase !== "done" && movie.phase !== "failed"

export function useMovieExport(projectId: string) {
  const sdk = useMemo(() => createGodotDebugSdk(projectId), [projectId])
  const [movie, setMovie] = useState<DebugMovie | null>()
  const [error, setError] = useState("")
  const [starting, setStarting] = useState(false)
  const [saving, setSaving] = useState(false)
  const [refresh, setRefresh] = useState(0)

  // 重进总台时接续本档案最近一次导出。离开页面只停止轮询，后台录制继续。
  useEffect(() => {
    if (starting || (movie !== undefined && !pending(movie))) return
    const controller = new AbortController()
    let timer: number
    async function check() {
      try {
        const next = await sdk.movieStatus(movie?.id, controller.signal)
        if (controller.signal.aborted) return
        setMovie(next)
      } catch (cause) {
        if (!controller.signal.aborted) setError(errorText(cause))
      }
    }
    if (movie) timer = window.setTimeout(check, 1500)
    else void check()
    return () => {
      controller.abort()
      window.clearTimeout(timer)
    }
  }, [sdk, starting, movie, refresh])

  useEffect(() => {
    if (!movie?.expiresAt) return
    const timer = window.setTimeout(() => setMovie(null), Math.max(0, movie.expiresAt - Date.now()))
    return () => window.clearTimeout(timer)
  }, [movie])

  async function start(target: DebugTarget, options: DebugOptions) {
    setError("")
    setStarting(true)
    try {
      setMovie(await sdk.exportMovie(target, options))
    } catch (cause) {
      setError(errorText(cause))
    } finally {
      setStarting(false)
    }
  }

  async function download() {
    if (!movie) return
    setSaving(true)
    setError("")
    try {
      const file = await sdk.downloadMovie(movie.id)
      const link = document.createElement("a")
      link.download = `Studio-${movie.title.replace(/[\\/:*?"<>|]/g, "-").slice(0, 60)}-${movie.id.slice(0, 8)}.mp4`
      link.href = URL.createObjectURL(file)
      link.click()
      window.setTimeout(() => URL.revokeObjectURL(link.href), 30_000)
    } catch (cause) {
      setError(errorText(cause))
    } finally {
      setSaving(false)
    }
  }

  const busy = starting || pending(movie ?? null) || saving
  const Icon = busy ? LoaderCircle : movie?.phase === "done" ? CircleCheck : CircleAlert
  const panel = (
    <div className="mt-2 mb-1 space-y-2 text-xs leading-5">
      <p className="text-muted-foreground">MP4 · 1280 × 800 · 30 fps · 静音 · 自动推进对白，分支取第一项</p>
      {(starting || movie) && (
        <div role="status" className="flex flex-wrap items-center gap-2 rounded-xl bg-muted/60 px-3 py-2.5">
          <Icon aria-hidden className={busy ? "size-4 animate-spin" : movie?.error ? "size-4 text-destructive" : "size-4 text-teal-accent"} />
          {starting ? "正在准备录制…" : movie && <>
            <div className="min-w-0 flex-1 basis-48 break-words">
              <p className="font-semibold">{phases[movie.phase]} · {movie.title}</p>
              {movie.error ? <p className="text-destructive">{movie.error}</p> : (
                <p className="text-muted-foreground tabular-nums">
                  已录制 {(movie.frames / movie.fps).toFixed(1)} 秒
                  {movie.bytes && ` · ${(movie.bytes / 1048576).toFixed(2)} MB`}
                  {movie.expiresAt && ` · 请在 ${new Date(movie.expiresAt).toLocaleTimeString()} 前下载`}
                </p>
              )}
            </div>
            {movie.phase === "done" && <Button size="sm" disabled={saving} className="rounded-lg" onClick={download}>
              <Download />{saving ? "下载中" : "下载 MP4"}
            </Button>}
          </>}
        </div>
      )}
      {error && <div role="alert" className="flex flex-wrap items-center gap-2 text-destructive">
        {error}
        <Button size="xs" variant="outline" onClick={() => { setError(""); setMovie(undefined); setRefresh(refresh + 1) }}><RefreshCw />刷新导出状态</Button>
      </div>}
    </div>
  )
  return { start, busy, panel }
}
