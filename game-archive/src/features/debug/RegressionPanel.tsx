import { useState } from "react"
import { Camera, ChevronDown, ListChecks, Play, Square } from "lucide-react"
import { Button } from "@/components/ui/button"
import { cn } from "@/lib/utils"
import { ExportMenu, type Run } from "./DebugReportDialog"
import type { DebugTarget } from "./godotSdk"
import { needsReview, type RegressionMode, type TestCase } from "./regression"
import type { ReportSource } from "./reportExport"

export const modes = { quick: "快速回归", all: "全部阵容", checks: "仅检查" }
export type Batch = ReportSource & { current?: string }

type Props = {
  mode: RegressionMode
  select: (mode: RegressionMode) => void
  plan: TestCase[]
  batch?: Batch
  busy: boolean
  capture: boolean
  toggle: (enabled: boolean) => void
  start: () => void
  stop: () => void
  stopping: boolean
  show: (item: Run) => void
  rerun: (targets: DebugTarget[]) => void
  targets: DebugTarget[]
}

export function RegressionPanel({ mode, select, plan, batch, busy, start, stop, stopping, capture, toggle, show, rerun, targets }: Props) {
  const [filter, setFilter] = useState(false)
  const problems = batch?.runs.filter(needsReview) ?? []
  const failed = problems.filter(run => run.status === "失败").length
  const rows = filter ? problems : batch?.runs
  const ai = plan.find(t => t.target.kind === "autoBattle")
  const aiCount = plan.filter(t => t.target.kind === "autoBattle").length
  const live = plan.some(t => t.target.kind === "live")
  const retry = problems.flatMap(run => targets.filter(t => t.key === run.key))
  return (
    <section aria-label="批量回归" className="min-w-0 rounded-2xl border bg-card p-4 shadow-sm sm:px-5">
      <div className="flex flex-wrap items-center gap-3">
        <h2 className="mr-auto flex items-center gap-2 text-sm font-bold"><ListChecks className="size-5 text-teal-accent" />批量回归</h2>
        <label className="flex cursor-pointer items-center gap-1.5 text-[13px]" title="预览失败时保留 Godot 画面，无画面时保留总台问题面板">
          <input className="accent-teal-700" type="checkbox" checked={capture} disabled={busy} onChange={e => toggle(e.target.checked)} />
          失败自动截图
        </label>
        <select aria-label="回归范围" value={mode} disabled={busy} onChange={e => select(e.target.value as RegressionMode)}
          className="h-9 rounded-xl border bg-card px-2 text-[13px]">
          {Object.entries(modes).map(([key, label]) => <option key={key} value={key}>{label}</option>)}
        </select>
        {batch?.current ? (
          <Button variant="outline" className="rounded-xl" onClick={stop} disabled={stopping}>
            <Square />{stopping ? "本项结束后停止" : "停止回归"}
          </Button>
        ) : (
          <Button className="rounded-xl" disabled={busy || !plan.length || (ai && !Number.isInteger(ai.options.seed))}
            onClick={() => { setFilter(false); start() }}>
            <Play />一键回归 · {plan.length} 项
          </Button>
        )}
      </div>
      <p className="mt-2 text-xs leading-5 text-muted-foreground">
        出入口、剧情分支、素材引用{live ? "、战役校验与关卡差异" : "（当前无 live 快照）"}
        {ai && ` · ${aiCount === 1 ? ai.target.label : aiCount + " 个 AI 阵容"} · ${Number.isInteger(ai.options.seed) ? "种子 " + ai.options.seed : "请修正 AI 种子"}`}
      </p>
      {batch && (
        <div className="mt-3 border-t pt-3">
          <div className="flex flex-wrap items-center gap-2 text-xs" role="status">
            <strong>{batch.current ? "回归中" : batch.stopped ? "已停止" : "回归结束"} · {batch.runs.length} / {batch.planned}</strong>
            <span className="text-teal-accent">通过 {batch.runs.length - problems.length}</span>
            <span className={cn(problems.length > failed && "text-amber-700 dark:text-amber-300")}>需核对 {problems.length - failed}</span>
            <span className={cn(failed && "text-destructive")}>失败 {failed}</span>
            {batch.stopped && <span>未执行 {batch.planned - batch.runs.length}</span>}
            <span className="mr-auto min-w-0 truncate text-muted-foreground">{batch.current}</span>
            {!batch.current && retry.length > 0 && (
              <Button variant="outline" size="sm" className="rounded-xl" disabled={busy}
                onClick={() => { setFilter(false); rerun(retry) }}>重跑问题项</Button>
            )}
            <ExportMenu source={batch} disabled={!!batch.current} />
          </div>
          {batch.current && <progress className="mt-2 h-1 w-full accent-teal-600" aria-label="回归进度" max={batch.planned} value={batch.runs.length} />}
          <details key={batch.createdAt} className="group mt-2 text-xs" open={!!problems.length}>
            <summary className="flex w-fit cursor-pointer list-none items-center gap-1 font-medium text-muted-foreground">
              <ChevronDown className="size-4 group-open:rotate-180" />逐项结果
            </summary>
            {problems.length > 0 && <label className="mt-3 flex items-center gap-2">
              <input type="checkbox" checked={filter} onChange={e => setFilter(e.target.checked)} />只看问题
            </label>}
            <ol className="mt-1 max-h-72 divide-y overflow-auto">
              {rows?.map(item => (
                <li key={item.key}>
                  <button type="button" className="flex w-full cursor-pointer items-center gap-3 rounded-lg p-2 text-left hover:bg-muted"
                    onClick={() => show(item)}>
                    <span className={cn("shrink-0 font-medium", needsReview(item) ? "text-destructive" : "text-teal-accent")}>{item.status}</span>
                    <span className="min-w-0 grow"><span className="block font-medium">{item.label}</span>
                      <span className="mt-1 block break-words text-muted-foreground">{item.detail}</span></span>
                    {item.screenshot && <Camera className="size-4 shrink-0" aria-label="有截图" />}
                    <span className="shrink-0 text-muted-foreground tabular-nums">{item.durationMs} ms</span>
                    <span className="shrink-0 text-teal-accent">查看</span>
                  </button>
                </li>
              ))}
            </ol>
          </details>
        </div>
      )}
    </section>
  )
}
