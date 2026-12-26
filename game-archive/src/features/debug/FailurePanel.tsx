import { useRef, useState } from "react"
import { flushSync } from "react-dom"
import type { Run } from "./DebugReportDialog"

// 浏览器只截总台实际渲染的故障面板。没有 Godot 视口时，不能把检查结果当成游戏画面。
export async function panelPng(panel: HTMLElement) {
  const width = panel.offsetWidth
  const height = panel.offsetHeight
  if (!width || !height) throw new Error("总台面板不可见。")
  const content = new XMLSerializer().serializeToString(panel)
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}"><foreignObject width="100%" height="100%">${content}</foreignObject></svg>`
  const image = new Image()
  image.src = "data:image/svg+xml;charset=utf-8," + encodeURIComponent(svg)
  await image.decode()
  const canvas = document.createElement("canvas")
  const scale = Math.min(2, 1800 / width, 1400 / height)
  canvas.width = Math.ceil(width * scale)
  canvas.height = Math.ceil(height * scale)
  const context = canvas.getContext("2d")
  if (!context) throw new Error("浏览器无法保存总台截图。")
  context.drawImage(image, 0, 0, canvas.width, canvas.height)
  const dataUrl = canvas.toDataURL("image/png")
  if (!dataUrl.startsWith("data:image/png;base64,")) throw new Error("截图编码失败。")
  return dataUrl
}

export function useFailurePanel() {
  const [item, setItem] = useState<Run>()
  const panel = useRef<HTMLDivElement>(null)

  async function snapshot(run: Run) {
    flushSync(() => setItem(run))
    if (!panel.current) throw new Error("总台已关闭。")
    const dataUrl = await panelPng(panel.current)
    return { dataUrl, label: run.report?.battleMapImage ? "总台截图 · 僵持时的单位位置" : "总台截图 · 检查结果" }
  }

  // 只用文本和服务端生成的地形缩略图，不复制页面凭据或外部资源。
  const map = item?.report?.battleMapImage
  const rows = item?.report?.details ?? []
  const excerpt = item?.battleMap ? rows.slice(-4) : rows.slice(0, Math.min(4, item?.report?.issues ?? 0))
  const view = item && (
    <aside className="relative overflow-hidden rounded-xl border border-amber-500/40">
      <div ref={panel} style={{
        boxSizing: "border-box", width: "100%", padding: "16px 52px 16px 20px", background: "#fff9ed", color: "#523819",
        font: "14px/1.6 system-ui, sans-serif", overflowWrap: "anywhere", maxHeight: 600, overflow: "hidden",
      }}>
        <div style={{ fontWeight: 700, color: "#9a480c" }}>调试总台 · {item.status} · {item.time}</div>
        <div style={{ fontWeight: 600, marginTop: 6 }}>{item.label}</div>
        <div>{item.detail}</div>
        {map && /^data:image\/svg\+xml;base64,[A-Za-z0-9+/]+=*$/.test(map) &&
          <img alt="僵持时的单位位置" src={map} style={{ display: "block", width: "100%", height: 220, objectFit: "contain" }} />}
        {excerpt.map((line, i) => <div key={i} style={{ fontSize: 13, marginTop: 3 }}>{line}</div>)}
      </div>
      <button type="button" className="absolute top-3 right-4 cursor-pointer text-lg text-amber-900" aria-label="收起最近问题" onClick={() => setItem(undefined)}>×</button>
    </aside>
  )
  return { snapshot, view, clear: () => setItem(undefined) }
}
