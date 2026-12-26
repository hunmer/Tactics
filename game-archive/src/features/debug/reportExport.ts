import { strToU8 } from "fflate"
import { isDebugPngDataUrl } from "../../../shared/debugPng.mjs"
import type { Run } from "./DebugReportDialog"

export type ReportSource = {
  projectId: string
  title: string
  createdAt: string
  runs: Run[]
  planned: number
  stopped: boolean
}

function text(value: unknown) {
  return String(value).replaceAll("&", "&amp;").replaceAll("<", "&lt;").replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;").replaceAll("'", "&#39;")
}

function runHtml(run: Run, index: number) {
  const { report, screenshot, captureError, status } = run
  const tone = status === "失败" ? "error" : status === "需核对" ? "warn" : ""
  return `<article>
<h2><b class="${tone}">${text(status)}</b> ${index + 1}. ${text(run.label)}</h2>
<div>${text(run.startedAt)} · ${text(run.durationMs)} ms · ${text(run.kind)} · ${text(run.key)}</div>
<div>输入 <code>${text(JSON.stringify(run.options))}</code></div>
<p>${text(run.detail)}</p>
${report && report.summary !== run.detail ? `<p>${text(report.summary)}</p>` : ""}
${captureError ? `<p class="warn">截图 · ${text(captureError)}</p>` : ""}
${screenshot ? `<figure><img alt="${text(screenshot.label)}" src="${screenshot.dataUrl}"><figcaption>${text(screenshot.label)}</figcaption></figure>` : ""}
${report ? `<details${tone ? " open" : ""}><summary>明细 ${report.details.length} 行 · ${text(report.issues)} 项问题</summary>
<ol>${report.details.map(row => `<li>${text(row)}</li>`).join("")}</ol></details>` : ""}
</article>`
}

export function serializeReport(source: ReportSource, format: "html" | "json") {
  const runs = source.runs.map(run => run.screenshot && !isDebugPngDataUrl(run.screenshot.dataUrl)
    ? { ...run, screenshot: undefined, captureError: run.captureError || "截图不是有效的 PNG，已略过" } : run)
  const count = (status: Run["status"]) => runs.filter(run => run.status === status).length
  const summary = {
    executed: runs.length, remaining: Math.max(0, source.planned - runs.length),
    completed: count("完成") + count("校验通过"), launched: count("已启动"), review: count("需核对"), failed: count("失败"),
  }
  if (format === "json") return JSON.stringify({ ...source, summary, runs }, null, 2)
  return `<!doctype html>
<html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; img-src data:; base-uri 'none'">
<title>${text(source.title)}</title>
<style>
body{margin:auto;max-width:960px;padding:4vw;font:15px/1.65 system-ui,sans-serif;background:#f4f7f7;color:#203138;overflow-wrap:anywhere}
header,article{padding:20px 24px;background:white;border:1px solid #dce5e4;border-radius:14px;margin-bottom:14px}
header{border-top:5px solid #08766a}h1,h2{margin:0 0 10px;line-height:1.4}h1{font-size:23px}h2{font-size:17px}
div,figcaption{font-size:13px;color:#566871}b,summary{color:#08766a}b{margin-right:10px}.error{color:#b03427}.warn{color:#975000}
figure{margin:12px 0}img{display:block;max-width:100%;height:auto}summary{cursor:pointer;font-weight:600}
li{border-top:1px solid #e4ebeb;padding:5px 0}li,p{white-space:pre-wrap}
</style></head><body>
<header><h1>${text(source.title)}</h1><div>档案 ${text(source.projectId)} · ${text(source.createdAt)}</div>
<p>${source.stopped ? "已停止 · " : ""}已执行 ${runs.length} / ${text(source.planned)} · 未执行 ${summary.remaining}</p>
<strong>完成 ${summary.completed} · 已启动 ${summary.launched} · 需核对 ${summary.review} · 失败 ${summary.failed}</strong></header>
${runs.map(runHtml).join("\n")}
</body></html>`
}

export function downloadReport(source: ReportSource, format: "html" | "json"): void {
  const type = format === "json" ? "application/json" : "text/html"
  const blob = new Blob([strToU8(serializeReport(source, format))], { type: type + ";charset=utf-8" })
  const link = document.createElement("a")
  link.href = URL.createObjectURL(blob)
  link.download = `studio-report-${source.createdAt.replace(/[^0-9]/g, "")}.${format}`
  try { link.click() } finally { setTimeout(() => URL.revokeObjectURL(link.href), 1000) }
}
