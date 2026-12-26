import { useState } from "react"
import { Download } from "lucide-react"
import { Button } from "@/components/ui/button"
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger } from "@/components/ui/dropdown-menu"
import { Dialog, DialogContent, DialogDescription, DialogTitle } from "@/components/ui/dialog"
import { cn } from "@/lib/utils"
import type { DebugOptions, DebugReport, DebugTarget } from "./godotSdk"
import { downloadReport, type ReportSource } from "./reportExport"

export type Run = {
  key: string
  kind: DebugTarget["kind"]
  startedAt: string
  durationMs: number
  revision: number
  label: string
  time: string
  status: "已启动" | "校验通过" | "完成" | "需核对" | "失败"
  detail: string
  options: DebugOptions
  report?: DebugReport
  battleMap?: string
  screenshot?: { dataUrl: string; label: string }
  captureError?: string
}

export function ExportMenu({ source, disabled }: { source: ReportSource; disabled?: boolean }) {
  return (
    <DropdownMenu>
      <DropdownMenuTrigger asChild>
        <Button variant="outline" size="sm" disabled={disabled || !source.runs.length} className="rounded-xl">
          <Download />导出报告
        </Button>
      </DropdownMenuTrigger>
      <DropdownMenuContent align="end">
        <DropdownMenuItem onSelect={() => downloadReport(source, "html")}>HTML · 离线查看</DropdownMenuItem>
        <DropdownMenuItem onSelect={() => downloadReport(source, "json")}>JSON · 完整数据</DropdownMenuItem>
      </DropdownMenuContent>
    </DropdownMenu>
  )
}

export function DebugReportDialog({ item, history, close, trigger, projectId }: {
  item: Run; history: Run[]; close: () => void; trigger: HTMLElement | null; projectId: string
}) {
  const [differencesOnly, setDifferencesOnly] = useState(false)
  const [query, setQuery] = useState("")
  const previous = item.battleMap && history.includes(item) && history.slice(history.indexOf(item) + 1)
    .find(run => run.battleMap === item.battleMap && run.report)
  const rows = item.report?.details ?? []
  const before = previous ? previous.report?.details ?? [] : []
  const entries = Array.from({ length: Math.max(rows.length, before.length) }, (_, i) => ({
    i, text: rows[i], old: before[i], changed: !!previous && rows[i] !== before[i],
  }))
  const changes = entries.filter(row => row.changed).length
  const visible = entries.filter(({ text, old, changed }) =>
    (!differencesOnly || changed) && [text, old].some(value => value?.toLowerCase().includes(query.trim().toLowerCase())))
  return (
    <Dialog open onOpenChange={open => { if (!open) close() }}>
      <DialogContent
        onCloseAutoFocus={event => {
          if (!trigger?.isConnected) return
          event.preventDefault()
          trigger.focus()
        }}
        className={cn("max-h-[88dvh] grid-rows-[auto_auto_minmax(0,1fr)] overflow-hidden sm:max-w-2xl", previous && "sm:max-w-5xl")}>
        <div className="min-w-0 space-y-2 pr-6">
          <DialogTitle className="text-base leading-6 break-words">{item.label}</DialogTitle>
          <DialogDescription>{item.time} · {item.durationMs} ms · {item.detail}</DialogDescription>
          {previous && <p className="text-sm text-muted-foreground">上次 · {previous.time} · {previous.label} · {previous.detail}</p>}
        </div>
        <div className="flex flex-wrap items-center gap-3 text-sm">
          {entries.length > 0 && <input type="search" placeholder="筛选明细" aria-label="筛选明细" className="h-9 min-w-0 grow rounded-lg border bg-transparent px-3"
            value={query} onChange={event => setQuery(event.target.value)} />}
          {previous && <label className="flex items-center gap-2">
            <input type="checkbox" checked={differencesOnly} onChange={event => setDifferencesOnly(event.target.checked)} />
            只看差异（{changes} 行）
          </label>}
          <ExportMenu source={{ projectId, title: item.label, createdAt: item.startedAt, runs: [item], planned: 1, stopped: false }} />
          {item.screenshot && <a className="text-teal-accent underline underline-offset-4" download={`studio-${item.kind}.png`}
            href={item.screenshot.dataUrl}>下载截图</a>}
        </div>
        <div className="min-w-0 overflow-auto rounded-xl border text-[13px] leading-5">
          {item.captureError && <p className="p-3 text-muted-foreground">{item.captureError}</p>}
          {item.screenshot && <figure className="border-b p-3">
            <figcaption className="mb-2 font-medium">{item.screenshot.label}</figcaption>
            <img src={item.screenshot.dataUrl} alt={item.screenshot.label} className="w-full rounded-lg" />
          </figure>}
          {previous && <div className="sticky top-0 grid grid-cols-2 border-b bg-muted px-3 py-2 font-semibold"><span>本次</span><span>上次同地图</span></div>}
          <ol className="divide-y">
            {visible.map(({ i, text, old, changed }) => (
              <li key={i} className={cn("grid gap-3 px-3 py-2 break-words", previous && "grid-cols-2", changed && "bg-amber-500/10")}>
                <span>{text ?? "—"}</span>
                {previous && <span>{old ?? "—"}</span>}
              </li>
            ))}
          </ol>
          {!visible.length && (entries.length > 0 || !item.screenshot) && <p className="p-5 text-center text-muted-foreground">{!entries.length ? "没有更多明细" : differencesOnly && !changes ? "两次行动记录完全一致" : "没有匹配的明细"}</p>}
        </div>
      </DialogContent>
    </Dialog>
  )
}
