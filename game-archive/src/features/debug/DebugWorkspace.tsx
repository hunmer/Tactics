import { useEffect, useMemo, useRef, useState } from "react"
import {
  CircleAlert, CircleCheck, Clapperboard, Database, ExternalLink, History, Lightbulb,
  LoaderCircle, Map as MapIcon, Play, RefreshCw, RotateCcw, ShieldCheck, Swords, type LucideIcon,
} from "lucide-react"
import { Button } from "@/components/ui/button"
import { SearchBox } from "@/features/home/StudioShell"
import { cn } from "@/lib/utils"
import { createGodotDebugSdk, type DebugList, type DebugTarget } from "./godotSdk"

type Kind = DebugTarget["kind"]
const actions: Record<Kind, [title: string, description: string, empty: string]> = {
  battle: ["战场试玩", "检查部署、回合与胜负条件", "请先配置双方阵容"],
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

const groups: { name: string; icon: LucideIcon; color: string; kinds: Kind[]; suggestions: string[] }[] = [
  {
    name: "战场与探索", icon: MapIcon, color: "bg-teal-500/10 text-teal-700 dark:text-teal-300",
    kinds: ["battle", "walk", "world"], suggestions: ["固定种子对比 AI 走位", "批量检查出入口与落点"],
  },
  {
    name: "战斗演出", icon: Swords, color: "bg-orange-500/10 text-orange-700 dark:text-orange-300",
    kinds: ["effect", "stage"], suggestions: ["指定暴击、格挡或闪避", "逐帧对照音效与命中时机"],
  },
  {
    name: "剧情与镜头", icon: Clapperboard, color: "bg-violet-500/10 text-violet-700 dark:text-violet-300",
    kinds: ["cutscene", "flow", "scene", "video"], suggestions: ["遍历分支并定位断线", "从指定台词或镜头开始回放"],
  },
  {
    name: "内容与同步", icon: Database, color: "bg-blue-500/10 text-blue-700 dark:text-blue-300",
    kinds: ["live"], suggestions: ["对比草稿与 live 关卡差异", "定位缺失的贴图与音频引用"],
  },
]

type Run = { key: string; revision: number; label: string; time: string; status: "已启动" | "校验通过" | "失败"; detail: string }
const errorText = (error: unknown) => error instanceof Error ? error.message : String(error)

function Suggestions() {
  return (
    <section className="rounded-2xl border bg-card p-5">
      <h2 className="flex items-center gap-2 text-sm font-bold"><Lightbulb className="size-4 text-amber-500" />建议新增</h2>
      {groups.map(({ name, suggestions, color, icon: Icon }) => (
        <div key={name} className="mt-4">
          <h3 className="flex items-center gap-2 text-[13px] font-semibold">
            <span className={cn("grid size-6 place-items-center rounded-lg", color)}><Icon className="size-3.5" /></span>
            {name}
          </h3>
          <ul className="mt-1 ml-8 list-disc text-xs leading-6 text-muted-foreground marker:text-muted-foreground/50">
            {suggestions.map(text => <li key={text}>{text}</li>)}
          </ul>
        </div>
      ))}
    </section>
  )
}

interface GroupsProps {
  targets: DebugTarget[]
  query: string
  running: string | undefined
  latest?: Run
  onRun: (target: DebugTarget) => void
}

export function DemoGroups({ targets, query, running, latest, onRun }: GroupsProps) {
  const [selected, select] = useState<Partial<Record<Kind, string>>>({})
  const keyword = query.trim().toLocaleLowerCase()
  const matches = (text: string) => text.toLocaleLowerCase().includes(keyword)
  const sections = groups.map(({ name, kinds, icon: Icon, color }) => {
    const rows = kinds.map(kind => {
      const [title, description, empty] = actions[kind]
      const showAll = matches(name) || matches(title) || matches(description)
      const choices = targets.filter(item => item.kind === kind && (showAll || matches(item.label)))
      if (!showAll && !choices.length) return null
      const target = choices.find(item => item.key === selected[kind]) ?? choices[0]
      const active = target && running === target.key
      const check = kind === "live"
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
            <select
              aria-label={`${title}目标`}
              title={target.label}
              value={target.key}
              disabled={!!active}
              onChange={event => select({ ...selected, [kind]: event.target.value })}
              className="h-9 w-full min-w-0 truncate rounded-xl border bg-card px-3 text-[13px] outline-none focus-visible:ring-2 focus-visible:ring-ring/50"
            >
              {choices.map(item => <option key={item.key} value={item.key}>{item.label}</option>)}
            </select>
          ) : <p className="text-[13px] text-muted-foreground">{target?.label ?? empty}</p>}
          <Button
            className="min-w-20 rounded-xl text-[13px]"
            disabled={!target || !!running}
            onClick={() => onRun(target)}
            aria-label={check ? "校验本机 live 战役快照" : `启动${title} ${target?.label ?? ""}`}
          >
            <ActionIcon aria-hidden className={active ? "animate-spin" : ""} />
            {active ? (check ? "校验中" : "启动中") : check ? "校验" : "启动"}
          </Button>
          {!running && latest && latest.key === target?.key && (
            <p className={cn("col-span-full text-xs", latest.status === "失败" ? "text-destructive" : "text-teal-accent")}>
              {latest.status} · {latest.detail}
            </p>
          )}
        </div>
      )
    }).filter(Boolean)
    if (!rows.length) return null
    return (
      <section key={name} className="rounded-2xl border bg-card px-4 pt-4 pb-1 shadow-sm sm:px-5">
        <h2 className="mb-1 flex items-center gap-2.5 font-bold">
          <span className={cn("grid size-8 place-items-center rounded-xl", color)}><Icon className="size-4" /></span>
          {name}
        </h2>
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
  const [revision, refresh] = useState(0)
  const [loading, setLoading] = useState(true)
  const [running, setRunning] = useState<DebugTarget>()
  const [history, setHistory] = useState<Run[]>([])
  const active = useRef<AbortController | null>(null)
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

  async function run(target: DebugTarget) {
    if (loading || active.current) return
    const controller = new AbortController()
    active.current = controller
    setRunning(target)
    const entry = {
      key: target.key, revision, label: `${actions[target.kind][0]} · ${target.label}`,
      time: new Date().toLocaleTimeString("zh-CN", { hour12: false }),
    }
    let result: Run
    try {
      const report = await sdk.run(target, controller.signal)
      result = report
        ? { ...entry, status: "校验通过", detail: `live 快照含 ${report.levelCount} 个关卡` }
        : { ...entry, status: "已启动", detail: "请在 Godot 窗口查看演示" }
    } catch (cause) {
      result = { ...entry, status: "失败", detail: errorText(cause) }
    } finally {
      active.current = null
      setRunning(undefined)
    }
    if (!controller.signal.aborted) setHistory(previous => [result, ...previous].slice(0, 4))
  }

  return (
    <div className="grow shrink-0 bg-background/60 p-4 text-ink sm:p-6">
      <div className="mx-auto flex max-w-[1360px] flex-col gap-5">
        <div className="flex flex-wrap items-center justify-between gap-4">
          <div>
            <h1 className="text-2xl font-bold tracking-tight">调试总台</h1>
            <p className="mt-1.5 text-[13px] text-muted-foreground">演示读取当前档案已保存的内容，在 Studio 服务所在电脑打开 Godot。</p>
          </div>
          <div className="flex w-full items-center gap-2 sm:w-auto">
            <SearchBox value={query} onChange={setQuery} placeholder="搜索功能或演示目标" />
            <Button variant="outline" className="h-11 rounded-xl" disabled={loading || !!running} onClick={() => refresh(revision + 1)}>
              <RefreshCw aria-hidden className={loading ? "animate-spin" : ""} />刷新
            </Button>
          </div>
        </div>
        <div className="grid items-start gap-5 xl:grid-cols-[minmax(0,1fr)_304px]">
          <div className="grid min-w-0 gap-4">
            {loading && !data && <p role="status" className="p-6 text-sm text-muted-foreground">正在读取可用目标…</p>}
            {error && <p role="alert" className="rounded-xl border bg-card p-4 text-sm text-destructive">{error} 请刷新重试。</p>}
            {data?.issues.map(issue => <p key={issue} role="alert" className="text-sm text-destructive">{issue}</p>)}
            {data && (
              <fieldset disabled={loading} className="grid min-w-0 gap-4">
                <DemoGroups targets={data.targets} query={query} running={running?.key}
                  latest={history[0]?.revision === revision ? history[0] : undefined} onRun={run} />
              </fieldset>
            )}
          </div>
          <aside className="grid min-w-0 gap-4 md:grid-cols-2 xl:grid-cols-1">
            <section className="rounded-2xl border bg-card p-5">
              <h2 className="flex items-center gap-2 text-sm font-bold"><History className="size-4 text-navy" />运行记录</h2>
              {!history.length && <p className="mt-3 text-xs leading-5 text-muted-foreground">这里会保留本页最近 4 次结果，可一键重跑。</p>}
              <ol className="mt-2 divide-y">
                {history.map((item, index) => {
                  const target = data?.targets.find(t => t.key === item.key)
                  const Icon = item.status === "失败" ? CircleAlert : item.status === "已启动" ? ExternalLink : CircleCheck
                  return (
                    <li key={index} className="py-2 text-xs">
                      <div className="flex items-center gap-2">
                        <span className={cn("inline-flex items-center gap-1.5 font-semibold", item.status === "失败" ? "text-destructive" : "text-teal-accent")}>
                          <Icon className="size-3.5" />{item.status}
                        </span>
                        <span className="text-muted-foreground tabular-nums">{item.time}</span>
                        <Button variant="ghost" size="icon-xs" className="ml-auto" aria-label={`重跑 ${item.label}`} title={target ? "重新运行" : "目标已不可用"}
                          disabled={loading || !target || !!running} onClick={() => target && run(target)}><RotateCcw /></Button>
                      </div>
                      <p className="mt-1 line-clamp-2 leading-5 font-medium break-all" title={item.label}>{item.label}</p>
                      <p className="mt-1 leading-5 break-words text-muted-foreground">{item.detail}</p>
                    </li>
                  )
                })}
              </ol>
            </section>
            <Suggestions />
          </aside>
        </div>
      </div>
      <div role="status" className="sr-only">{running ? `正在执行 ${running.label}` : history[0] && `${history[0].label} ${history[0].status} ${history[0].detail}`}</div>
    </div>
  )
}
