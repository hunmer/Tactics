import { useEffect, useState } from "react"
import { Button } from "@/components/ui/button"
import { Input } from "@/components/ui/input"
import { buildingOccupiedCells, isBlockCellEmpty } from "../../../shared/battlefield.mjs"
import { getMap, listMaps } from "./api"
import type { MapMeta } from "./types"
import type { MapEditorPanelsProps } from "./MapEditorPanels"

type Door = {
  id: string; x: number; y: number; arrivalX: number; arrivalY: number
  buildingId?: string; targetMapId?: string; targetDoorId?: string
}
type Draft = { indoor?: boolean; doors?: Door[] }
const selectStyle = "w-full min-w-0 rounded-md border bg-background p-2 text-sm"
const empty = (): Door => ({ id: "", x: 0, y: 0, arrivalX: 0, arrivalY: 0 })

export function DoorPanel({ projectId, mapId, document, docBuildings, assets, applyEdit, selectedMapItem, grid, editorTab }: MapEditorPanelsProps) {
  const { indoor, doors = [] } = document as Draft
  const [editing, setEditing] = useState("")
  const [form, setForm] = useState<Door>(empty)
  const [maps, setMaps] = useState<MapMeta[]>([])
  const [targets, setTargets] = useState<Door[]>([])
  const [error, setError] = useState("")
  const [refresh, setRefresh] = useState(0)
  const selected = selectedMapItem?.kind === "cell" ? selectedMapItem : null
  const patch = (value: Partial<Door>) => setForm(prev => ({ ...prev, ...value }))
  function edit(door?: Door) {
    setEditing(door?.id ?? "")
    setForm(door ?? empty())
    setError("")
  }
  useEffect(() => {
    if (editorTab !== "doors") return
    let live = true
    listMaps(projectId).then(items => { if (live) setMaps(items.filter(m => m.id !== mapId)) })
      .catch(e => { if (live) setError(e.message) })
    return () => { live = false }
  }, [projectId, mapId, refresh, editorTab])
  useEffect(() => {
    const controller = new AbortController()
    setTargets([])
    if (form.targetMapId) getMap(projectId, form.targetMapId, controller.signal)
      .then(r => { if (!controller.signal.aborted) setTargets((r.document as Draft).doors ?? []) })
      .catch(e => { if (!controller.signal.aborted) setError(e.message) })
    return () => controller.abort()
  }, [projectId, form.targetMapId, refresh])
  function save() {
    const door = { ...form, id: form.id.trim() }
    if (!door.id || doors.some(d => d.id !== editing && d.id === door.id)) return setError("请填写不重复的出入口名称")
    if (doors.some(d => d.id !== editing && d.x === door.x && d.y === door.y)) return setError("该格已有出入口")
    if (door.targetMapId && !targets.some(d => d.id === door.targetDoorId)) return setError("请选择已保存的目标出入口")
    for (const [x, y] of [[door.x, door.y], [door.arrivalX, door.arrivalY]]) {
      if (![x, y].every(Number.isInteger) || !grid[y]?.[x] || ["wall", "water"].includes(grid[y][x]) ||
          isBlockCellEmpty((document as { block_layout?: object }).block_layout ?? {}, x, y)) return setError("请使用地图内可通行的格子")
    }
    if (door.buildingId) {
      const building = docBuildings.find(b => b.instance_id === door.buildingId)
      if (!building) return setError("请选择地图上已有的房屋")
      const footprint = assets.find(a => a.id === building.asset_id)?.footprint
      if (footprint) {
        const cells = buildingOccupiedCells(building, { [building.asset_id]: footprint })
        if (cells.some(([x, y]) => (x === door.x && y === door.y) || (x === door.arrivalX && y === door.arrivalY)))
          return setError("触发格和抵达格都应放在房屋外")
        if (!cells.some(([x, y]) => Math.abs(x - door.x) + Math.abs(y - door.y) === 1))
          return setError("触发格应紧邻房屋")
      }
    }
    if (!door.targetMapId) { delete door.targetMapId; delete door.targetDoorId }
    if (!door.buildingId) delete door.buildingId
    const next = editing ? doors.map(d => d.id === editing ? door : d) : [...doors, door]
    if (applyEdit("设置出入口", doc => ({ ...doc, doors: next }))) edit()
  }
  return <section className="grid gap-3 rounded-lg border p-3 text-sm">
    <label className="flex items-center gap-2 font-medium">
      <input type="checkbox" checked={!!indoor} onChange={e => {
        const checked = e.target.checked
        applyEdit("切换室内环境", doc => ({ ...doc, indoor: checked }))
      }} />室内地图（关闭背景、日照和天气）
    </label>
    <div className="flex items-center justify-between"><strong>房门与出入口</strong>
      <Button size="sm" variant="outline" onClick={() => edit()}>新增</Button>
    </div>
    {doors.map(d => <button key={d.id} className="rounded border p-2 text-left hover:bg-muted" onClick={() => edit(d)}>
      {d.id} ({d.x}, {d.y}) → {d.targetMapId ? (maps.find(m => m.id === d.targetMapId)?.name ?? "找不到地图") + " / " + d.targetDoorId : "仅作抵达点"}
    </button>)}
    <p className="text-xs text-muted-foreground">先在目标地图添加出入口并保存，再给本图房门选择目标。双向通行需在两张图分别绑定。触发格紧邻房屋，抵达格是从其他地图返回时的落点。坐标从 0 开始。</p>
    {selectedMapItem?.kind === "building" && <button className="text-left text-xs underline"
      onClick={() => patch({ buildingId: selectedMapItem.instanceId })}>绑定选中建筑 {selectedMapItem.instanceId}</button>}
    <Input aria-label="出入口名称" placeholder="出入口名称，如客栈正门" value={form.id} onChange={e => patch({ id: e.target.value })} />
    <select aria-label="绑定房屋" className={selectStyle} value={form.buildingId ?? ""} onChange={e => patch({ buildingId: e.target.value })}>
      <option value="">独立出入口（不绑定房屋）</option>
      {docBuildings.map(b => <option key={b.instance_id} value={b.instance_id}>{b.instance_id} ({b.x}, {b.y})</option>)}
    </select>
    {(["触发格", "抵达格"] as const).map((label, i) => {
      const x = i ? "arrivalX" : "x", y = i ? "arrivalY" : "y"
      return <div className="grid gap-1" key={label}>
        <div className="flex items-center justify-between">{label}
          <button className="text-xs underline disabled:opacity-50" disabled={!selected}
            onClick={() => selected && patch({ [x]: selected.x, [y]: selected.y })}>使用选中格{selected && ` (${selected.x}, ${selected.y})`}</button>
        </div>
        <div className="flex gap-2">{([x, y] as const).map(k => <Input key={k} type="number" min={0} aria-label={label + k}
          value={form[k]} onChange={e => patch({ [k]: Number(e.target.value) })} />)}</div>
      </div>
    })}
    <div className="flex justify-between">目标地图<button className="text-xs underline" onClick={() => setRefresh(r => r + 1)}>刷新列表</button></div>
    <select aria-label="目标地图" className={selectStyle} value={form.targetMapId ?? ""} onChange={e => patch({ targetMapId: e.target.value, targetDoorId: "" })}>
      <option value="">仅作抵达点</option>
      {maps.map(m => <option key={m.id} value={m.id}>{m.name} · {m.id.slice(0, 6)}</option>)}
    </select>
    {form.targetMapId && <select aria-label="目标出入口" className={selectStyle} value={form.targetDoorId ?? ""} onChange={e => patch({ targetDoorId: e.target.value })}>
      <option value="">{targets.length ? "选择目标出入口" : "目标图暂无已保存的出入口"}</option>
      {targets.map(d => <option key={d.id} value={d.id}>{d.id} ({d.arrivalX}, {d.arrivalY})</option>)}
    </select>}
    {error && <p className="text-destructive" role="alert">{error}</p>}
    <div className="flex gap-2">
      <Button size="sm" onClick={save}>{editing ? "更新出入口" : "添加出入口"}</Button>
      {editing && <Button size="sm" variant="outline" onClick={() => {
        if (applyEdit("删除出入口", doc => ({ ...doc, doors: doors.filter(d => d.id !== editing) }))) edit()
      }}>删除</Button>}
    </div>
  </section>
}
