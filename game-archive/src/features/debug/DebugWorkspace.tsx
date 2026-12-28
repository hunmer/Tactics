import { useEffect, useMemo, useRef, useState } from "react"
import {
  Boxes, CircleAlert, CircleCheck, Clapperboard, Database, ExternalLink, Film, History,
  LoaderCircle, Map as MapIcon, Play, RefreshCw, RotateCcw, ShieldCheck, Swords, type LucideIcon,
} from "lucide-react"
import { Button } from "@/components/ui/button"
import { SearchBox } from "@/features/home/StudioShell"
import { cn } from "@/lib/utils"
import { getStoryChapterSource } from "../story/api"
import { useFailurePanel } from "./FailurePanel"
import { useMovieExport } from "./MovieExport"
import { modes, RegressionPanel, type Batch } from "./RegressionPanel"
import { executeTest, needsReview, previewResult, regressionPlan, runRegression, withEvidence, type RegressionMode, type TestCase } from "./regression"
import { DebugReportDialog, ExportMenu, type Run } from "./DebugReportDialog"
import { createGodotDebugSdk, outcomes, type DebugList, type DebugOptions, type DebugTarget } from "./godotSdk"

type Kind = DebugTarget["kind"]
const actions: Record<Kind, [title: string, description: string, empty: string]> = {
  godotScene: ["快捷打开场景", "在编辑器中打开原场景，或运行测试。UI 布局预览使用示例数据。", "未找到场景，请检查 STUDIO_GAME_ROOT 和工程目录"],
  battle: ["战场试玩", "检查部署、回合与胜负条件", "请先配置双方阵容"],
  autoBattle: ["AI 对战", "固定种子，自动对比同地图上次走位", "请先配置双方阵容"],
  portals: ["出入口检查", "批量检查落点、阻挡与返回路线", "暂无地图"],
  outcome: ["指定交锋结果", "预览暴击、格挡或闪避", "请先保存特效图集"],
  frameStep: ["逐帧检查", "对照音效与命中时机，空格播放或暂停，→ 前进一帧", "请先保存特效图集"],
  branches: ["分支遍历", "追踪章节、选项与连线，定位断线", "暂无剧情"],
  replay: ["定点回放", "从指定台词或镜头开始播放", "需要含台词的对话或带镜头的剧场"],
  diff: ["关卡差异", "对比草稿与 live 的修订、绑定和正文", "需先发布战役并生成 live 快照"],
  media: ["缺失引用", "定位找不到的贴图、语音和背景音乐", "暂无素材"],
  walk: ["场景漫步", "自由移动，调节天气与昼夜", "地图需要我方出生点"],
  world: ["世界地图", "从全图或指定标注开始探索", "请先上传世界地图底图"],
  effect: ["技能特效", "自动开战，查看命中和收尾", "请先保存特效图集"],
  stage: ["沉浸舞台", "检查镜头、背景与双方站位", "请先保存舞台素材"],
  cutscene: ["地图剧场", "直接播放指定剧场，检查走位和字幕", "请在有出生点的地图添加剧场"],
  flow: ["故事流程", "按已保存的连线试玩整段流程", "请先保存含对话或视频的流程"],
  scene: ["单幕对话", "单独检查立绘、台词与转场", "流程中暂无对话节点"],
  video: ["过场视频", "单独检查视频加载与播放", "流程中暂无视频节点"],
  live: ["战役校验", "用 Godot 内容 SDK 核对清单和文件", "需先发布战役并生成 live 快照"],
}

const groups: { name: string; icon: LucideIcon; color: string; kinds: Kind[] }[] = [
  {
    name: "Godot 工程", icon: Boxes, color: "bg-sky-500/10 text-sky-700 dark:text-sky-300",
    kinds: ["godotScene"],
  },
  {
    name: "战场与探索", icon: MapIcon, color: "bg-teal-500/10 text-teal-700 dark:text-teal-300",
    kinds: ["battle", "autoBattle", "walk", "world", "portals"],
  },
  {
    name: "战斗演出", icon: Swords, color: "bg-orange-500/10 text-orange-700 dark:text-orange-300",
    kinds: ["effect", "outcome", "frameStep", "stage"],
  },
  {
    name: "剧情与镜头", icon: Clapperboard, color: "bg-violet-500/10 text-violet-700 dark:text-violet-300",
    kinds: ["cutscene", "replay", "flow", "scene", "video", "branches"],
  },
  {
    name: "内容与同步", icon: Database, color: "bg-blue-500/10 text-blue-700 dark:text-blue-300",
    kinds: ["live", "diff", "media"],
  },
]

const errorText = (error: unknown) => error instanceof Error ? error.message : String(error)
const control = "h-9 w-full min-w-0 truncate rounded-xl border bg-card px-3 text-[13px] outline-none focus-visible:ring-2 focus-visible:ring-ring/50"
const checks = new Set<Kind>(["live", "portals", "branches", "diff", "media"])
const movieKinds = new Set<Kind>(["cutscene", "replay", "flow", "scene", "video"])

function ReplayOptions({ projectId, target }: { projectId: string; target: Extract<DebugTarget, { kind: "replay" }> }) {
  const [lines, setLines] = useState<string[]>([])
  useEffect(() => {
    if (!("chapterId" in target)) return
    let current = true
    getStoryChapterSource(projectId, target.chapterId).then(({ chapter }) => {
      const scene = chapter.scenes.find(s => s.id === target.sceneId)
      if (current) setLines(scene?.lines?.map(line => line.text ?? "") ?? [])
    }).catch(() => { /* 句数来自目录，原文暂不可读时仍能定位。 */ })
    return () => { current = false }
  }, [projectId, target])
  if ("steps" in target) return target.steps.map(({ index, op, focus, actor, text, line }) => (
    <option key={index} value={index}>
      第 {index + 1} 步 · {{ camera: "镜头", follow: "跟随", say: "台词" }[op]} {focus || actor} {text || (line === undefined ? "" : `第 ${line + 1} 句`)}
    </option>
  ))
  return Array.from({ length: target.lineCount }, (_, index) =>
    <option key={index} value={index}>第 {index + 1} 句 {lines[index]}</option>)
}

function runLabel(target: DebugTarget, options: DebugOptions) {
  if (target.kind === "godotScene") return `${options.editor ? "编辑器打开" : "运行场景"} · ${target.label}`
  const label = `${actions[target.kind][0]} · ${target.label}`
  if (options.outcome) return label + " · " + outcomes[options.outcome]
  if (options.start !== undefined) return label + ` · 第 ${options.start + 1} ${"steps" in target ? "步" : "句"}`
  if (options.seed !== undefined) return label + " · 种子 " + options.seed
  return label
}

function statusColor(item: Run) {
  return item.status === "失败" ? "text-destructive" : item.status === "需核对" ? "text-amber-700 dark:text-amber-300" : "text-teal-accent"
}

interface GroupsProps {
  projectId: string
  group?: string
  onReport: (item: Run) => void
  aiKey?: string
  chooseAi: (value: string) => void
  seed: string
  setSeed: (value: string) => void
  targets: DebugTarget[]
  query: string
  running: string | undefined
  latest?: Run
  onRun: (target: DebugTarget, options: DebugOptions) => void
}

function SceneGrid({ targets, running, onRun, latest, onReport, nested = false }: Pick<GroupsProps, "targets" | "running" | "onRun" | "latest" | "onReport"> & { nested?: boolean }) {
  const [title, description, empty] = actions.godotScene
  return (
    <div className="py-3">
      {!nested && <>
        <h3 className="text-sm font-semibold">{title}
          <span className="ml-2 text-xs font-normal text-muted-foreground tabular-nums">{targets.length}</span>
        </h3>
        <p className="mt-1 text-xs leading-5 text-muted-foreground">{targets.length ? description : empty}</p>
      </>}
      {targets.length > 0 && (
        <ul className="mt-3 grid grid-cols-1 gap-3 @min-[480px]:grid-cols-2 @min-[730px]:grid-cols-3 @min-[980px]:grid-cols-4">
          {targets.map(target => (
            <li key={target.key} className="@container flex min-w-0 flex-col gap-3 rounded-xl border bg-background/60 p-3">
              <div className="grow">
                <p className="break-all text-[13px] font-semibold">
                  {target.kind === "godotScene" && target.scene === "test/FontTest.tscn" && <span className="mr-2 text-teal-accent">字体测试</span>}
                  {target.label}
                </p>
                <p className="mt-1 text-xs leading-5 text-muted-foreground">{target.description}</p>
              </div>
              <div className="grid grid-cols-[3fr_2fr] gap-2">
                <Button size="sm" variant="outline" className="gap-1 px-1 text-xs has-[>svg]:px-1" disabled={!!running}
                  aria-label={`在 Godot 编辑器中打开 ${target.label}`} onClick={() => onRun(target, { editor: true })}>
                  <ExternalLink aria-hidden className="hidden size-3.5 @min-[196px]:block" />在编辑器中打开
                </Button>
                <Button size="sm" className="gap-1 px-1 text-xs has-[>svg]:px-1" disabled={!!running}
                  aria-label={`运行场景 ${target.label}`} onClick={() => onRun(target, {})}>
                  <Play aria-hidden className="hidden size-3.5 @min-[196px]:block" />运行
                </Button>
              </div>
              {running === target.key && <p role="status" className="text-xs text-muted-foreground">正在打开…</p>}
              {!running && latest?.key === target.key && (
                <p className={cn("text-xs", statusColor(latest))}>
                  {latest.status} · {latest.detail}
                  {needsReview(latest) && <button type="button" className="ml-2 cursor-pointer underline" onClick={() => onReport(latest)}>查看报告</button>}
                </p>
              )}
            </li>
          ))}
        </ul>
      )}
    </div>
  )
}

export function DemoGroups({ targets, projectId, group, query, running, latest, onRun, onReport, aiKey, chooseAi, seed, setSeed }: GroupsProps) {
  const movie = useMovieExport(projectId, !!running)
  const [selected, select] = useState<Partial<Record<Kind, string>>>({})
  const [outcome, setOutcome] = useState<keyof typeof outcomes>("critical")
  const [replay, setReplay] = useState<{ key: string; index: number }>()
  const keyword = query.trim().toLocaleLowerCase()
  const matches = (text: string) => text.toLocaleLowerCase().includes(keyword)
  const sections = groups.map(({ name, kinds, icon: Icon, color }) => {
    if (group && name !== group) return null
    let showMovieSettings = false
    const rows = kinds.map(kind => {
      const [title, description, empty] = actions[kind]
      const showAll = matches(name) || matches(title) || matches(description)
        || (movieKinds.has(kind) && matches("导出 MP4 1080p 分辨率 游戏原声 静音"))
        || (kind === "flow" && matches("录制路线 自订分支 起点"))
      const choices = targets.filter(item => item.kind === kind && (showAll || matches(item.label) || matches(item.description ?? "")))
      if (!showAll && !choices.length) return null
      if (kind === "godotScene") {
        const layouts = choices.filter(item => item.kind === "godotScene" && item.scene.startsWith("res://ui/"))
        const playable = choices.filter(item => item.kind === "godotScene" && !item.scene.startsWith("res://ui/"))
        const props = { running, onRun, latest, onReport }
        return <div key={kind}>
          {(playable.length > 0 || !layouts.length) && <SceneGrid targets={playable} {...props} />}
          {layouts.length > 0 && <details key={keyword} open={!!keyword} className="py-2">
            <summary className="cursor-pointer text-sm font-semibold">UI 布局预览（{layouts.length}）</summary>
            <SceneGrid targets={layouts} nested {...props} />
          </details>}
        </div>
      }
      const target = choices.find(item => item.key === (kind === "autoBattle" ? aiKey : selected[kind])) ?? choices[0]
      if (target && movieKinds.has(kind)) showMovieSettings = true
      const route = target?.kind === "flow" && target.graph ? movie.routeFor(target.graph) : undefined
      const active = target && running === target.key
      const check = checks.has(kind)
      const verb = kind === "live" ? "校验" : kind === "diff" ? "对比" : check ? "检查" : kind === "autoBattle" ? "运行" : "启动"
      const badSeed = kind === "autoBattle" && (!/^\d+$/.test(seed) || Number(seed) > 2147483647)
      const options: DebugOptions = {}
      if (kind === "autoBattle") options.seed = Number(seed)
      if (kind === "outcome") options.outcome = outcome
      if (target?.kind === "replay") {
        const index = target.key === replay?.key ? replay.index : -1
        options.start = "steps" in target
          ? target.steps.find(step => step.index === index)?.index ?? target.steps[0].index
          : index >= 0 && index < target.lineCount ? index : 0
      }
      const ActionIcon = active ? LoaderCircle : check ? ShieldCheck : Play
      return (
        <div key={kind} className="grid grid-cols-[minmax(0,1fr)_auto] items-center gap-3 py-3 sm:grid-cols-[minmax(10rem,0.9fr)_minmax(0,1.1fr)_auto]">
          <div className="col-span-2 sm:col-span-1">
            <h3 className="text-sm font-semibold">{title}
              {!check && <span className="ml-2 text-xs font-normal text-muted-foreground tabular-nums">{choices.length}</span>}
            </h3>
            <p className="mt-1 text-xs leading-5 text-muted-foreground">{description}</p>
          </div>
          {target && !check ? (
            <div className="grid min-w-0 gap-2">
              <select
                aria-label={`${title}目标`}
                title={target.label}
                value={target.key}
                disabled={!!active}
                onChange={event => kind === "autoBattle" ? chooseAi(event.target.value) : select({ ...selected, [kind]: event.target.value })}
                className={control}
              >
                {choices.map(item => <option key={item.key} value={item.key}>{item.label}</option>)}
              </select>
              {kind === "autoBattle" && (
                <label className="flex items-center gap-2 text-xs whitespace-nowrap text-muted-foreground">
                  随机种子
                  <input aria-invalid={badSeed} className={cn(control, "text-foreground")} type="number" min="0" max="2147483647"
                    disabled={!!active} value={seed} onChange={event => setSeed(event.target.value)} />
                </label>
              )}
              {badSeed && <p className="text-xs text-destructive">请输入 0 到 2147483647 的整数</p>}
              {kind === "outcome" && (
                <select aria-label="交锋结果" className={control} disabled={!!active} value={outcome}
                  onChange={event => setOutcome(event.target.value as keyof typeof outcomes)}>
                  {Object.entries(outcomes).map(([key, name]) => <option key={key} value={key}>{name}</option>)}
                </select>
              )}
              {target.kind === "replay" && (
                <select aria-label="回放起点" className={control} disabled={!!active} value={options.start}
                  onChange={event => setReplay({ key: target.key, index: Number(event.target.value) })}>
                  <ReplayOptions key={target.key} projectId={projectId} target={target} />
                </select>
              )}
            </div>
          ) : <p className="text-[13px] text-muted-foreground">{target?.label ?? empty}</p>}
          <div className="flex flex-col-reverse gap-2 @min-[660px]:flex-row">
            {target && movieKinds.has(kind) && (
              <Button variant="outline" className="rounded-xl text-[13px]" disabled={movie.disabled || !!route?.error}
                aria-label={`导出 MP4 ${runLabel(target, options)}`} onClick={() => movie.start(target, { start: options.start, route: route?.ids })}>
                <Film aria-hidden />导出 MP4
              </Button>
            )}
            <Button
              className="min-w-20 rounded-xl text-[13px]"
              disabled={!target || !!running || badSeed}
              onClick={() => onRun(target, options)}
              aria-label={kind === "live" ? "校验本机 live 战役快照" : `${verb}${title} ${target?.label ?? ""}`}
            >
              <ActionIcon aria-hidden className={active ? "animate-spin" : ""} />
              {verb}{active && "中"}
            </Button>
          </div>
          {route?.view}
          {!running && latest && latest.key === target?.key && (
            <p className={cn("col-span-full text-xs", statusColor(latest))}>
              {latest.status} · {latest.detail}
              {(latest.report || needsReview(latest)) && <button type="button" className="ml-2 cursor-pointer underline underline-offset-4" onClick={() => onReport(latest)}>查看报告</button>}
            </p>
          )}
        </div>
      )
    }).filter(Boolean)
    if (!rows.length) return null
    return (
      <section key={name} className="@container rounded-2xl border bg-card px-4 pt-4 pb-1 shadow-sm sm:px-5">
        <h2 className="mb-1 flex items-center gap-2.5 font-bold">
          <span className={cn("grid size-8 place-items-center rounded-xl", color)}><Icon className="size-4" /></span>
          {name}
        </h2>
        {showMovieSettings && movie.settings}
        {kinds.includes("cutscene") && movie.panel}
        <div className="divide-y">{rows}</div>
      </section>
    )
  }).filter(Boolean)
  return sections.length ? sections : <p className="rounded-2xl border border-dashed p-8 text-center text-sm text-muted-foreground">没有匹配的功能或目标，试试其他关键词。</p>
}

export function DebugWorkspace({ projectId }: { projectId: string }) {
  const sdk = useMemo(() => createGodotDebugSdk(projectId), [projectId])
  const [data, setData] = useState<DebugList>()
  const [error, setError] = useState("")
  const [query, setQuery] = useState("")
  const [group, setGroup] = useState("")
  const [dialog, setDialog] = useState<{ item: Run; trigger: HTMLElement | null }>()
  const [mode, setMode] = useState<RegressionMode>("quick")
  const [aiKey, chooseAi] = useState<string>()
  const [seed, setSeed] = useState("42")
  const [batch, setBatch] = useState<Batch>()
  const [stopping, setStopping] = useState(false)
  const [capture, setCapture] = useState(true)
  const failure = useFailurePanel()
  const stop = useRef<AbortController | null>(null)
  const monitors = useRef(new Set<AbortController>())
  const validSeed = /^\d+$/.test(seed) && Number(seed) <= 2147483647
  const plan = regressionPlan(data?.targets ?? [], mode, aiKey, validSeed ? Number(seed) : NaN)
  const [revision, refresh] = useState(0)
  const [loading, setLoading] = useState(true)
  const [running, setRunning] = useState<DebugTarget>()
  const [history, setHistory] = useState<Run[]>([])
  const active = useRef<AbortController | null>(null)
  useEffect(() => () => {
    for (const monitor of monitors.current) monitor.abort()
    monitors.current.clear()
  }, [sdk])
  useEffect(() => {
    let current = true
    setLoading(true)
    setError("")
    sdk.list().then(result => {
      if (current) setData(result)
    }).catch(cause => {
      if (current) {
        setData(undefined)
        setError(errorText(cause))
      }
    }).finally(() => {
      if (current) setLoading(false)
    })
    return () => {
      current = false
      active.current?.abort()
    }
  }, [sdk, revision])

  function showReport(item: Run, trigger = document.activeElement) {
    setDialog({ item, trigger: trigger instanceof HTMLElement ? trigger : null })
  }

  function watch(id: string, item: Run) {
    const controller = new AbortController()
    monitors.current.add(controller)
    const signal = controller.signal
    let attempts = 0
    let timer: ReturnType<typeof setTimeout>
    signal.addEventListener("abort", () => clearTimeout(timer), { once: true })
    async function poll() {
      if (signal.aborted) return
      let update: Run
      try {
        const state = await sdk.capture(id, signal)
        if (signal.aborted) return
        attempts = 0
        if (state.status === "running") {
          timer = setTimeout(poll, 2000)
          return
        }
        update = await withEvidence(previewResult(item, state), failure.snapshot)
      } catch (error) {
        if (signal.aborted) return
        if (++attempts < 3) {
          timer = setTimeout(poll, 2000)
          return
        }
        update = { ...item, captureError: "无法继续监测预览。" + errorText(error) }
      }
      monitors.current.delete(controller)
      if (signal.aborted) return
      setHistory(prev => needsReview(update)
        ? [update, ...prev.filter(run => run !== item)].slice(0, 4)
        : prev.map(run => run === item ? update : run))
      setDialog(prev => prev?.item === item ? { ...prev, item: update } : prev)
    }
    timer = setTimeout(poll, 1000)
  }

  function execution(controller: AbortController) {
    return { sdk, signal: controller.signal, revision, label: runLabel, snapshot: capture ? failure.snapshot : undefined, watch }
  }

  async function run(target: DebugTarget, options: DebugOptions) {
    if (loading || active.current) return
    const trigger = document.activeElement
    const controller = new AbortController()
    active.current = controller
    setRunning(target)
    failure.clear()
    try {
      const result = await executeTest({ target, options }, execution(controller))
      if (controller.signal.aborted) return
      setHistory(previous => [result, ...previous].slice(0, 4))
      if (result.report || needsReview(result)) showReport(result, trigger)
    } catch (cause) {
      if (!controller.signal.aborted) setError(errorText(cause))
    } finally {
      active.current = null
      setRunning(undefined)
    }
  }

  async function batchRun(cases: TestCase[], title: string) {
    if (!cases.length || loading || active.current) return
    const controller = new AbortController()
    active.current = controller
    stop.current = new AbortController()
    setStopping(false)
    failure.clear()
    const base = { projectId, title, createdAt: new Date().toISOString(), planned: cases.length }
    try {
      const result = await runRegression(cases, execution(controller), stop.current.signal, (runs, target) => {
        if (controller.signal.aborted || !target) return
        setRunning(target)
        setBatch({ ...base, runs, current: actions[target.kind][0] + " · " + target.label, stopped: false })
      })
      if (!controller.signal.aborted) setBatch({ ...base, ...result })
    } catch (cause) {
      if (!controller.signal.aborted) {
        setBatch(prev => prev && { ...prev, current: undefined, stopped: true })
        setError(errorText(cause))
      }
    } finally {
      stop.current = null
      active.current = null
      setRunning(undefined)
    }
  }

  return (
    <div className="grow shrink-0 bg-background/60 p-4 text-ink sm:p-6">
      <div className="mx-auto flex max-w-[1360px] flex-col gap-5">
        <div className="flex flex-wrap items-center justify-between gap-4">
          <div>
            <h1 className="text-2xl font-bold tracking-tight">调试总台</h1>
            <p className="mt-1.5 text-[13px] text-muted-foreground">使用当前档案已保存的内容。演示在本机 Godot 窗口打开，检查报告在这里查看。</p>
          </div>
          <div className="flex w-full items-center gap-2 sm:w-auto">
            <SearchBox value={query} onChange={setQuery} placeholder="搜索功能、场景或演示目标" />
            <Button variant="outline" className="h-11 rounded-xl" disabled={loading || !!running} onClick={() => refresh(revision + 1)}>
              <RefreshCw aria-hidden className={loading ? "animate-spin" : ""} />刷新
            </Button>
          </div>
        </div>
        {data && <RegressionPanel mode={mode} select={setMode} plan={plan} targets={data.targets}
          batch={batch} busy={loading || !!running} capture={capture} toggle={setCapture}
          start={() => batchRun(plan, modes[mode])} stop={() => { setStopping(true); stop.current?.abort() }} stopping={stopping}
          rerun={targets => batch && batchRun(targets.map(target => ({
            target, options: batch.runs.find(run => run.key === target.key)!.options,
          })), "重跑问题项")} show={showReport} />}
        {failure.view}
        <nav className="flex flex-wrap gap-2" aria-label="调试分组">
          {[{ name: "", kinds: groups.flatMap(section => section.kinds) }, ...groups].map(({ name, kinds }) => (
            <Button key={name} size="sm" variant={group === name ? "default" : "outline"} className="rounded-xl"
              aria-pressed={group === name} onClick={() => setGroup(name)}>
              {name || "全部"} <span className="text-xs tabular-nums opacity-70">{kinds.length}</span>
            </Button>
          ))}
        </nav>
        <div className="grid items-start gap-5 xl:grid-cols-[minmax(0,1fr)_304px]">
          <div className="grid min-w-0 gap-4">
            {loading && !data && <p role="status" className="p-6 text-sm text-muted-foreground">正在读取可用目标…</p>}
            {error && <p role="alert" className="rounded-xl border bg-card p-4 text-sm text-destructive">{error} 请刷新重试。</p>}
            {data?.issues.map(issue => <p key={issue} role="alert" className="text-sm text-destructive">{issue}</p>)}
            {data && (
              <fieldset disabled={loading || !!batch?.current} className="grid min-w-0 gap-4">
                <DemoGroups key={projectId} projectId={projectId} group={group} aiKey={aiKey} chooseAi={chooseAi} seed={seed} setSeed={setSeed} onReport={showReport} targets={data.targets} query={query} running={running?.key}
                  latest={history[0]?.revision === revision ? history[0] : undefined} onRun={run} />
              </fieldset>
            )}
          </div>
          <aside className="min-w-0 xl:sticky xl:top-4">
            <section className="rounded-2xl border bg-card p-5">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <h2 className="flex items-center gap-2 text-sm font-bold"><History className="size-4 text-navy" />运行记录</h2>
                {history.length > 0 && <ExportMenu source={{
                  projectId, title: "最近运行记录", createdAt: history[0].startedAt, runs: history, planned: history.length, stopped: false,
                }} />}
              </div>
              {!history.length && <p className="mt-3 text-xs leading-5 text-muted-foreground">这里会保留本页最近 4 次结果，可一键重跑。</p>}
              <ol className="mt-2 divide-y">
                {history.map((item, index) => {
                  const target = data?.targets.find(t => t.key === item.key)
                  const Icon = item.status === "失败" || item.status === "需核对" ? CircleAlert : item.status === "已启动" ? ExternalLink : CircleCheck
                  return (
                    <li key={index} className="py-2 text-xs">
                      <div className="flex items-center gap-2">
                        <span className={cn("inline-flex items-center gap-1.5 font-semibold", statusColor(item))}>
                          <Icon className="size-3.5" />{item.status}
                        </span>
                        <span className="text-muted-foreground tabular-nums">{item.time}</span>
                        <Button variant="ghost" size="icon-xs" className="ml-auto" aria-label={`重跑 ${item.label}`} title={target ? "重新运行" : "目标已不可用"}
                          disabled={loading || !target || !!running} onClick={() => target && run(target, item.options)}><RotateCcw /></Button>
                      </div>
                      <p className="mt-1 line-clamp-2 leading-5 font-medium break-all" title={item.label}>{item.label}</p>
                      <p className="mt-1 leading-5 break-words text-muted-foreground">{item.detail}</p>
                      <button type="button" className="mt-2 cursor-pointer font-medium text-teal-accent underline underline-offset-4" onClick={() => showReport(item)}>{item.screenshot ? "查看报告与截图" : "查看报告"}</button>
                    </li>
                  )
                })}
              </ol>
            </section>
          </aside>
        </div>
      </div>
      {dialog && <DebugReportDialog {...dialog} projectId={projectId} history={history} close={() => setDialog(undefined)} />}
      <div role="status" className="sr-only">{running ? `正在执行 ${running.label}` : history[0] && `${history[0].label} ${history[0].status} ${history[0].detail}`}</div>
    </div>
  )
}
