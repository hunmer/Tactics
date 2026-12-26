import { useEffect, useMemo, useState } from "react"
import { CircleAlert, CircleCheck, Download, LoaderCircle, RefreshCw } from "lucide-react"
import { Button } from "@/components/ui/button"
import { selectMovieRoute, type MovieRouteGraph, type MovieRouteSelection } from "../../../shared/movieRoute.mjs"
import { createGodotDebugSdk, type DebugMovie, type MovieOptions, type DebugTarget } from "./godotSdk"

const phases = { recording: "正在录制", encoding: "正在编码", verifying: "正在校验", done: "导出完成", failed: "导出失败" }
const errorText = (cause: unknown) => cause instanceof Error ? cause.message : String(cause)
const pending = (movie: DebugMovie | null) => !!movie && movie.phase !== "done" && movie.phase !== "failed"
const resolutionLabels = { "1280x800": "1280 × 800", "1920x1080": "1920 × 1080 · 1080p" }
const control = "h-8 min-w-0 max-w-full truncate rounded-lg border bg-card px-2 disabled:opacity-60"

type RouteProps = {
  graph: MovieRouteGraph
  plan: MovieRouteSelection
  custom: boolean
  disabled: boolean
  choose: (ids?: string[]) => void
}

export function MovieRouteControls({ graph, plan, custom, disabled, choose }: RouteProps) {
  const { choices, route, error } = plan
  return (
    <div className="col-span-full min-w-0 space-y-2 rounded-xl bg-muted/45 px-3 py-2.5 text-xs leading-5">
      <div className="flex flex-wrap items-center gap-2">
        <span className="font-medium">录制路线</span>
        {!!choices.length && (
          <select aria-label="故事录制路线" className={control} disabled={disabled} value={custom ? "custom" : "auto"}
            onChange={e => choose(e.target.value === "custom" ? route : undefined)}>
            <option value="auto">自动选第一项</option>
            <option value="custom">自订分支</option>
          </select>
        )}
        <span className="text-muted-foreground">{route.length} 个节点 · 仅用于导出</span>
      </div>
      {custom && <div className="grid gap-2 @min-[520px]:grid-cols-2">
        {choices.map(({ index, options }) => (
          <label key={index} className="grid min-w-0 gap-1">
            <span className="break-words">{index ? `第 ${index} 步 · ${graph.steps.get(route[index - 1])?.label} 后的分支` : "起点"}</span>
            <select className={control} disabled={disabled} value={route[index]}
              onChange={e => choose([...route.slice(0, index), e.target.value])}>
              {options.map(({ id, label }) => <option key={id} value={id}>{label}</option>)}
            </select>
          </label>
        ))}
      </div>}
      {!!route.length && <p className="max-h-24 overflow-y-auto break-words text-muted-foreground">
        {route.map(id => graph.steps.get(id)?.label).join(" → ")}
      </p>}
      {error && <p role="alert" className="text-destructive">{error}</p>}
    </div>
  )
}

export function useMovieExport(projectId: string, running: boolean) {
  const sdk = useMemo(() => createGodotDebugSdk(projectId), [projectId])
  const [movie, setMovie] = useState<DebugMovie | null>()
  const [error, setError] = useState("")
  const [starting, setStarting] = useState(false)
  const [saving, setSaving] = useState(false)
  const [refresh, setRefresh] = useState(0)
  const [resolution, setResolution] = useState<DebugMovie["resolution"]>("1280x800")
  const [audio, setAudio] = useState(false)
  const [selection, setSelection] = useState<{ graph: MovieRouteGraph; ids: string[] }>()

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

  async function start(target: DebugTarget, options: MovieOptions) {
    setError("")
    setStarting(true)
    try {
      setMovie(await sdk.exportMovie(target, { ...options, resolution, audio }))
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
  const disabled = running || busy
  function routeFor(graph: MovieRouteGraph) {
    // 搜索、切组保留选择，切换流程或刷新文档后不沿用其他图的节点。
    const custom = selection?.graph === graph
    const plan = selectMovieRoute(graph, custom ? selection.ids : undefined)
    return {
      ids: custom ? plan.route : undefined,
      error: plan.error,
      view: <MovieRouteControls graph={graph} plan={plan} custom={custom} disabled={disabled}
        choose={ids => setSelection(ids && { graph, ids })} />,
    }
  }
  const settings = (
    <div className="mt-3 flex flex-wrap items-center gap-x-4 gap-y-2 text-xs">
      <span className="font-medium">MP4 · 30 fps</span>
      <select aria-label="导出分辨率" className={control} disabled={disabled} value={resolution}
        onChange={e => setResolution(e.target.value as DebugMovie["resolution"])}>
        {Object.entries(resolutionLabels).map(([value, label]) => <option key={value} value={value}>{label}</option>)}
      </select>
      <label className="flex cursor-pointer items-center gap-1.5">
        <input type="checkbox" className="accent-teal-700" disabled={disabled} checked={audio} onChange={e => setAudio(e.target.checked)} />
        游戏原声
      </label>
      <span className="text-muted-foreground">{!audio && "静音 · "}自动推进对白</span>
    </div>
  )
  const Icon = busy ? LoaderCircle : movie?.phase === "done" ? CircleCheck : CircleAlert
  const panel = (starting || movie || error) && (
    <div className="mt-2 mb-1 space-y-2 text-xs leading-5">
      {(starting || movie) && (
        <div role="status" className="flex flex-wrap items-center gap-2 rounded-xl bg-muted/60 px-3 py-2.5">
          <Icon aria-hidden className={busy ? "size-4 animate-spin" : movie?.error ? "size-4 text-destructive" : "size-4 text-teal-accent"} />
          {starting ? "正在准备录制…" : movie && <>
            <div className="min-w-0 flex-1 basis-48 break-words">
              <p className="font-semibold">{phases[movie.phase]} · {movie.title}</p>
              <p className="text-muted-foreground">
                {resolutionLabels[movie.resolution]} · {movie.audio ? "游戏原声" : "静音"}
                {movie.route && ` · ${movie.route.length} 个节点`}
              </p>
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
  return { start, disabled, settings, routeFor, panel }
}
