import { validWorldPoints, type WorldPoint, type Position } from "../../../shared/worldMap.mjs"
import { useEffect, useState } from "react"
import { Button } from "@/components/ui/button"
import { Input } from "@/components/ui/input"
import { getStory, type StoryFlow } from "../story/api"
import { requestJson } from "./api"
import { fetchResourceDirListing, resourceFileUrl, saveTextResource, uploadResourceFile } from "./resourceApi.mjs"

const imagePath = "world_map/map.png"
const pointsPath = "world_map/points.json"
type Point = WorldPoint & { key: string }

export function WorldMapEditor({ projectId }: { projectId: string }) {
  const [flows, setFlows] = useState<StoryFlow[]>([])
  const [points, setPoints] = useState<Point[]>([])
  const [image, setImage] = useState("")
  const [selected, select] = useState(0)
  const [destination, setDestination] = useState("")
  const [moving, setMoving] = useState(false)
  const [busy, setBusy] = useState(true)
  const [notice, notify] = useState("读取中…")
  const point = points[selected]
  const flow = flows.find(f => f.id === point?.flowId)

  const end = points.find(p => p.key === destination)
  const via = point?.routes?.find(r => r.to === destination)?.via
    ?? end?.routes?.find(r => r.to === point?.key)?.via.slice().reverse() ?? []

  useEffect(() => {
    let active = true
    async function load() {
      const [dir, story] = await Promise.all([fetchResourceDirListing(projectId, "world_map"), getStory(projectId)])
      const file = dir?.files.find(f => f.path === pointsPath)
      const data = file ? await requestJson<WorldPoint[]>(resourceFileUrl(projectId, pointsPath, file.sha256)) : []
      if (!validWorldPoints(data)) throw new Error("地图标注或路线格式错误")
      if (!active) return
      setPoints(data.map(p => ({ ...p, key: p.key ?? crypto.randomUUID() })))
      setFlows(story.document.flows)
      setImage(dir?.files.find(f => f.path === imagePath)?.sha256 ?? "")
      setBusy(false)
      notify("")
    }
    void load().catch(e => { if (active) notify(String(e)) })
    return () => { active = false }
  }, [projectId])

  function update(next: Point[]) {
    setPoints(next)
    notify("有未保存的标注")
  }
  function edit(fields: Partial<Point>) {
    update(points.map((p, i) => i === selected ? { ...p, ...fields } : p))
  }
  function choose(index: number) {
    select(index)
    setMoving(false)
    setDestination("")
  }
  function changePath(next: Position[]) {
    if (!end) return
    update(points.map(p => {
      if (p === point) {
        const routes = (p.routes ?? []).filter(r => r.to !== end.key)
        if (next.length) routes.push({ to: end.key, via: next })
        return { ...p, routes }
      }
      return p === end ? { ...p, routes: p.routes?.filter(r => r.to !== point.key) } : p
    }))
  }
  function removePoint() {
    update(points.filter(p => p !== point).map(p => ({ ...p, routes: p.routes?.filter(r => r.to !== point.key) })))
    choose(0)
  }
  async function preview() {
    setBusy(true)
    notify("正在启动 Godot…")
    try {
      await requestJson(`/api/v1/projects/${encodeURIComponent(projectId)}/world-map/godot-preview`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ points, startKey: end ? point.key : undefined }),
      })
      notify("已启动 Godot，预览不会保存修改")
    } catch (e) { notify(String(e)) }
    finally { setBusy(false) }
  }

  async function save(file?: File) {
    setBusy(true)
    try {
      if (file) {
        const bitmap = await createImageBitmap(file)
        bitmap.close()
        if (file.type !== "image/png") throw new Error("请选择 PNG 底图")
        const { entry } = await uploadResourceFile(projectId, imagePath, await file.arrayBuffer(), file.type)
        setImage(entry.sha256)
        notify("底图已上传，标注需单独保存")
      } else {
        await saveTextResource(projectId, pointsPath, JSON.stringify(points, null, 2) + "\n")
        notify("标注已保存")
      }
    } catch (e) { notify(String(e)) }
    finally { setBusy(false) }
  }

  return <fieldset disabled={busy} className="min-w-0 space-y-3 rounded-xl border bg-card p-4 text-sm">
    <div className="flex flex-wrap items-center gap-3">
      <h2 className="font-semibold">世界地图 · {points.length} 处</h2>
      <label className="cursor-pointer underline">{image ? "替换底图" : "上传 PNG 底图"}
        <input hidden type="file" accept="image/png" onChange={e => {
          const file = e.target.files?.[0]
          e.target.value = ""
          if (file) void save(file)
        }} />
      </label>
      <span role="status" className="ml-auto">{notice}</span>
      <Button size="sm" variant="outline" disabled={!image || points.some(p => !p.text.trim())} onClick={() => void preview()}>在 Godot 预览</Button>
      <Button size="sm" disabled={!image || points.some(p => !p.text.trim())} onClick={() => void save()}>保存标注</Button>
    </div>
    {image && <>
      <p>{end ? "按行走顺序点击底图添加途经点，点击金色控制点可移除。路线可双向通行。" : moving ? "点击底图设置当前位置" : "点击底图新增标注，点击编号或从下方列表选择标注。"}</p>
      <div className="relative">
        <img className="block w-full cursor-crosshair" alt="世界地图" draggable={false} src={resourceFileUrl(projectId, imagePath, image)}
          onClick={e => {
            if (busy) return
            const rect = e.currentTarget.getBoundingClientRect()
            const pos = { x: (e.clientX - rect.left) / rect.width, y: (e.clientY - rect.top) / rect.height }
            if (end) changePath([...via, pos])
            else if (moving) edit(pos)
            else {
              select(points.length)
              update([...points, { ...pos, key: crypto.randomUUID(), text: "新地点", flowId: "" }])
            }
            setMoving(false)
          }} />
        {end && <>
          <svg viewBox="0 0 100 100" preserveAspectRatio="none" className="pointer-events-none absolute inset-0 size-full">
            {["#402d1a", "#ffdb76"].map((stroke, i) => <polyline key={stroke}
              points={[point, ...via, end].map(p => `${p.x * 100},${p.y * 100}`).join(" ")}
              fill="none" stroke={stroke} strokeWidth={i ? 2 : 5} strokeLinejoin="round"
              strokeDasharray={via.length ? undefined : "6 4"} vectorEffect="non-scaling-stroke" />)}
          </svg>
          {via.map((v, index) => <button key={index} title={`移除途经点 ${index + 1}`}
            className="absolute z-20 size-3 -translate-x-1/2 -translate-y-1/2 rounded-full border-2 border-stone-900 bg-amber-300 hover:bg-red-500"
            style={{ left: v.x * 100 + "%", top: v.y * 100 + "%" }}
            onClick={() => changePath(via.filter((_, i) => i !== index))} />)}
        </>}
        {points.map((p, i) => <button key={i} title={p.text} aria-pressed={selected === i}
          className={`absolute ${end ? "pointer-events-none size-4" : "size-6"} -translate-x-1/2 -translate-y-1/2 rounded-full border border-white bg-stone-800 text-xs text-white shadow aria-pressed:z-10 aria-pressed:bg-red-700 ${p === end ? "bg-blue-700" : ""}`}
          style={{ left: p.x * 100 + "%", top: p.y * 100 + "%" }}
          onClick={() => choose(i)}>{i + 1}</button>)}
      </div>
    </>}
    {point && <div className="flex flex-wrap items-end gap-3">
      <label>标注
        <select className="block h-9 max-w-48 rounded border bg-background" value={selected} onChange={e => choose(+e.target.value)}>
          {points.map((p, i) => <option key={i} value={i}>{i + 1} · {p.text}</option>)}
        </select>
      </label>
      <label>显示文本<Input maxLength={48} value={point.text} onChange={e => edit({ text: e.target.value })} /></label>
      <label>关联的分支
        <select className="block h-9 max-w-72 rounded border bg-background" value={point.flowId} onChange={e => edit({ flowId: e.target.value })}>
          <option value="">仅标注</option>
          {!flow && point.flowId && <option value={point.flowId}>分支已删除 · {point.flowId}</option>}
          {flows.map(f => <option key={f.id} value={f.id}>{f.name}{f.nodes.some(n => n.kind === "map") ? "" : "（暂无地图）"}</option>)}
        </select>
      </label>
      <Button variant="outline" onClick={() => { setDestination(""); setMoving(!moving) }}>{moving ? "取消移动" : "移动"}</Button>
      <Button variant="outline" onClick={removePoint}>删除标注</Button>
    </div>}
    {point && points.length > 1 && <div className="flex flex-wrap items-center gap-3 border-t pt-3">
      <label>从当前标注到
        <select className="ml-2 h-9 max-w-56 rounded border bg-background" value={destination}
          onChange={e => { setMoving(false); setDestination(e.target.value) }}>
          <option value="">选择路线终点</option>
          {points.map((p, i) => p !== point && <option key={p.key} value={p.key}>
            {i + 1} · {p.text}{point.routes?.some(r => r.to === p.key) || p.routes?.some(r => r.to === point.key) ? "（已设路线）" : ""}
          </option>)}
        </select>
      </label>
      {end && <>
        <span>{via.length} 个途经点</span>
        <Button size="sm" variant="outline" disabled={!via.length} onClick={() => changePath(via.slice(0, -1))}>撤销末点</Button>
        <Button size="sm" variant="outline" disabled={!via.length} onClick={() => changePath([])}>恢复自动路线</Button>
        <Button size="sm" onClick={() => setDestination("")}>结束绘制</Button>
      </>}
    </div>}
  </fieldset>
}
