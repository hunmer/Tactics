import { useEffect, useMemo, useState } from "react"
import { Button } from "@/components/ui/button"
import { Input } from "@/components/ui/input"
import { isBlockCellEmpty, isStandableTerrain } from "../../../shared/battlefield.mjs"
import { portalsProblem } from "../../../shared/portal.mjs"
import { getMap, listMaps } from "./api"
import type { MapMeta } from "./types"
import type { MapEditorPanelsProps } from "./MapEditorPanels"
import { PortalLandingPicker } from "./PortalLandingPicker"
import { landingMap, type Cell } from "./portalLanding"

type Portal = Cell & { id: string; label: string; to: Cell & { map: string } }
type Draft = { id?: string; playerUnits?: Cell[]; indoor?: boolean; portals?: Portal[]; block_layout?: object }
const empty = (): Portal => ({ id: "", label: "", x: 0, y: 0, to: { map: "", x: 0, y: 0 } })
const selectStyle = "w-full min-w-0 rounded-md border bg-background p-2 text-sm"

export function PortalPanel({ projectId, mapId, document, assets, applyEdit, selectedMapItem, grid, editorTab }: MapEditorPanelsProps) {
  const draft = document as Draft
  const { indoor, portals = [] } = draft
  const [maps, setMaps] = useState<MapMeta[]>([])
  const [target, setTarget] = useState<Draft>()
  const [editing, setEditing] = useState("")
  const [form, setForm] = useState(empty)
  const [error, setError] = useState("")
  const selected = selectedMapItem?.kind === "cell" ? selectedMapItem : null
  const active = editorTab === "portals"

  useEffect(() => {
    if (!active) return
    let live = true
    listMaps(projectId).then(items => {
      if (live) setMaps(items.filter(m => m.documentId))
    }).catch(e => { if (live) setError(e.message) })
    return () => { live = false }
  }, [projectId, active])

  const needsId = !draft.id || maps.some(m => m.id !== mapId && m.documentId === draft.id)
  const destination = maps.find(m => m.documentId === form.to.map)
  useEffect(() => {
    setTarget(undefined)
    if (!active || !destination || destination.id === mapId) return
    const controller = new AbortController()
    getMap(projectId, destination.id, controller.signal)
      .then(r => { if (!controller.signal.aborted) setTarget(r.document as Draft) })
      .catch(e => { if (!controller.signal.aborted) setError(e.message) })
    return () => controller.abort()
  }, [active, destination, mapId, projectId])
  const other = destination?.id === mapId ? draft : target?.id === form.to.map ? target : undefined
  const landing = useMemo(() => active && other ? landingMap(other, assets) : null, [active, other, assets])
  function pick(cell: Cell) {
    patch({ to: { ...form.to, ...cell } })
    setError("")
  }
  const patch = (value: Partial<Portal>) => setForm(prev => ({ ...prev, ...value }))
  function edit(portal?: Portal) {
    setEditing(portal?.id ?? "")
    setForm(portal ?? empty())
    setError("")
  }
  function save() {
    if (needsId) return setError("请先分配独立地图 ID")
    const portal = { ...form, id: form.id.trim(), label: form.label.trim() }
    if (editing && !portals.some(p => p.id === editing)) return setError("入口已变更，请重新选择")
    const next = editing ? portals.map(p => p.id === editing ? portal : p) : [...portals, portal]
    const problem = portalsProblem(next, grid[0].length, grid.length)
    if (problem) return setError(problem.message)
    if (!other || other.id !== portal.to.map) return setError("请选择已保存的目标地图")
    if (maps.filter(m => m.documentId === portal.to.map).length > 1) return setError("目标地图 ID 重复，请先修改")
    if (!other.playerUnits?.length) return setError("请先在目标地图放置我方角色作为出生点")
    const tile = grid[portal.y]?.[portal.x]
    if (!tile || !isStandableTerrain(tile) || isBlockCellEmpty(draft.block_layout, portal.x, portal.y))
      return setError("门口应在地图内的可通行格")
    if (!landing || landing.reason(portal.to)) return setError("请在目标地图选择可通行的落点")
    if (applyEdit("设置出入口", doc => ({ ...doc, portals: next }))) edit()
  }
  function coordinates(cell: Cell, update: (value: Cell) => void) {
    return <div className="flex gap-2">{(["x", "y"] as const).map(axis =>
      <label key={axis} className="flex min-w-0 items-center gap-1">{axis}
        <Input type="number" min={0} value={cell[axis]} onChange={e => update({ x: cell.x, y: cell.y, [axis]: Number(e.target.value) })} />
      </label>)}</div>
  }
  return <section className="grid min-w-0 gap-3 rounded-lg border p-3 text-sm">
    {needsId && <div className="grid gap-1">
      <p>本图 ID 缺失或重复。重新分配后请保存地图，复核其他地图的入口。</p>
      <Button variant="outline" onClick={() => applyEdit("分配地图 ID", doc => ({
        ...doc, id: "scene_" + mapId.replaceAll("-", ""),
      }))}>分配独立地图 ID</Button>
    </div>}
    <label className="flex items-center gap-2">
      <input type="checkbox" checked={!!indoor} onChange={e => {
        const checked = e.target.checked
        applyEdit("切换室内环境", doc => ({ ...doc, indoor: checked }))
      }} />室内地图（关闭远景、日照和天气）
    </label>
    <p className="text-xs text-muted-foreground">出入口只在场景模式生效。返回路线需在目标地图另设入口。</p>
    {portals.map(p => <div className="flex items-center gap-1" key={p.id}>
      <Button className="min-w-0 flex-1" variant={editing === p.id ? "default" : "outline"} onClick={() => edit(p)}>
        <span className="truncate">{p.label} ({p.x}, {p.y})</span>
      </Button>
      <Button variant="ghost" onClick={() => {
        if (applyEdit("删除出入口", doc => ({ ...doc, portals: portals.filter(item => item.id !== p.id) }))) edit()
      }}>删除</Button>
    </div>)}
    <strong>{editing ? "编辑出入口" : "新增出入口"}</strong>
    <label>入口 ID<Input maxLength={128} value={form.id} onChange={e => patch({ id: e.target.value })} /></label>
    <label>交互提示<Input maxLength={32} placeholder="进入老酒馆" value={form.label} onChange={e => patch({ label: e.target.value })} /></label>
    <div>本图门口格{coordinates(form, patch)}</div>
    <Button variant="outline" disabled={!selected} onClick={() => selected && patch({ x: selected.x, y: selected.y })}>
      {selected ? `使用选中格 (${selected.x}, ${selected.y})` : "可在画布上选取门口格"}
    </Button>
    <label>目标地图<select className={selectStyle} value={form.to.map} onChange={e => { setError(""); patch({ to: { map: e.target.value, x: 0, y: 0 } }) }}>
      <option value="">请选择地图</option>
      {form.to.map && !destination && <option value={form.to.map}>{form.to.map}（未找到）</option>}
      {maps.map(m => <option key={m.id} value={m.documentId}>{m.name} · {m.documentId}</option>)}
    </select></label>
    {!!other?.portals?.length && <select aria-label="使用目标入口坐标" className={selectStyle} value="" onChange={e => {
      const p = other.portals?.find(p => p.id === e.target.value)
      if (p) pick({ x: p.x, y: p.y })
    }}>
      <option value="">使用目标入口坐标…</option>
      {other.portals.map(p => <option key={p.id} value={p.id}>{p.label} ({p.x}, {p.y})</option>)}
    </select>}
    {landing && <PortalLandingPicker key={form.to.map} map={landing} value={form.to} onPick={pick} />}
    <div>目标落点格{coordinates(form.to, pick)}</div>
    {error && <p role="alert" className="text-destructive">{error}</p>}
    <div className="flex gap-2"><Button onClick={save}>保存入口</Button><Button variant="outline" onClick={() => edit()}>重置</Button></div>
  </section>
}
