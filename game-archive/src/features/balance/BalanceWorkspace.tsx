import { useEffect, useState } from "react"
import { Check, Plus, Save, Trash2 } from "lucide-react"
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogTitle } from "@/components/ui/dialog"
import { GrowthChart } from "./GrowthChart"
import { Catalog } from "./Catalog"
import { studioFetch } from "@/studioFetch.mjs"

const growthDefaults = { hp: 70, mp: 20, str: 45, mag: 15, skl: 45, spd: 45, luk: 40, def: 30, res: 25 }
const labels = { hp: "生命", mp: "法力", str: "力量", mag: "魔攻", skl: "技巧", spd: "速度", luk: "幸运", def: "防御", res: "魔防", mov: "移动" }
type Stat = keyof typeof labels
type Growth = keyof typeof growthDefaults
type Profession = {
  id: string
  name: string
  weaponType: string
  growths?: Partial<Record<Growth, number>>
  mp?: number
} & Record<"hp" | "power" | "agility" | "skl" | "luk" | "def" | "res" | "mov", number>
type Column = { name: string; values: Record<string, { base: number; growth: number }> }
interface System {
  columns?: Column[]
  name: string
  table: { professions: Profession[], experience: { first: number, step: number, maxLevel: number } }
}
interface Document {
  revision: number
  active: number
  systems: System[]
}
interface Props {
  projectId: string
  registerExitGuard: (guard: ((next: string) => void) | null) => void
  onExitTo: (next: string) => void
}

function baseKey(p: Profession, stat: Stat) {
  const physical = ["sword", "lance", "axe", "bow"].includes(p.weaponType)
  if (stat === "str" || stat === "mag") return (stat === "str") === physical ? "power" : null
  return stat === "spd" ? "agility" : stat
}

function statValues(p: Profession, stat: Stat) {
  const key = baseKey(p, stat)
  const base = key ? p[key] ?? (p.weaponType === "staff" ? 24 : ["anima", "dark"].includes(p.weaponType) ? 30 : 12) : 0
  const growth = stat === "mov" ? 0 : p.growths?.[stat] ?? growthDefaults[stat]
  return { base, growth }
}

const stats = Object.keys(labels) as Stat[]
const zero = { base: 0, growth: 0 }
function seriesFor(s: System) {
  const cap = Math.max(2, Math.min(999, Math.trunc(s.table.experience.maxLevel)))
  function value(id: string, label: string, level: number) {
    const row = s.table.professions.find(p => p.id === id)
    if (!row || level > cap) return
    const stat = stats.find(k => labels[k] === label)
    const column = s.columns?.find(c => c.name === label)
    if (!stat && !column) return
    const { base, growth } = stat ? statValues(row, stat) : column?.values[id] ?? zero
    return Number((base + (level - 1) * growth / 100).toFixed(2))
  }
  const { first, step } = s.table.experience
  const next = (n: number) => n >= cap ? undefined : first + (n - 1) * step
  const total = (n: number) => n > cap ? undefined : (n - 1) * (2 * first + (n - 2) * step) / 2
  return { name: s.name, cap, value, next, total }
}

function delta(value: number, reference?: number) {
  if (reference === undefined) return <small className="ml-1 text-muted-foreground">—</small>
  const diff = Number((value - reference).toFixed(2))
  return <small className={"ml-1 " + (diff > 0 ? "text-emerald-600" : diff < 0 ? "text-orange-600" : "text-muted-foreground")}>
    ({diff > 0 ? "+" : ""}{diff})
  </small>
}

const button = "inline-flex items-center justify-center gap-1.5 rounded-lg border px-3 py-2 hover:bg-muted disabled:opacity-50"
const field = "rounded-md border bg-background px-2 py-1.5 tabular-nums focus:ring-2 focus:ring-primary/40"
const tabs = ["等级对比", "一级基础值", "成长率 (%)", "经验表", "成长曲线", "装备表", "技能表"]

async function request(url: string, doc?: Document): Promise<Document> {
  const res = await studioFetch(url, doc ? {
    method: "PUT", headers: { "Content-Type": "application/json" }, body: JSON.stringify(doc),
  } : {})
  const data = await res.json()
  if (!res.ok) throw new Error(data.error ?? "数值表请求失败")
  return data
}

export function BalanceWorkspace({ projectId, registerExitGuard, onExitTo }: Props) {
  const url = "/api/v1/projects/" + encodeURIComponent(projectId) + "/balance"
  const [dialog, show] = useState<{
    title: string
    detail: string
    initial?: string
    taken?: string[]
    submit: (name: string) => void
  }>()
  const [doc, setDoc] = useState<Document>()
  const [index, select] = useState(0)
  const [tab, setTab] = useState(0)
  const [compare, setCompare] = useState(-1)
  const [level, setLevel] = useState(1)
  const [dirty, setDirty] = useState(false)
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState("")

  useEffect(() => {
    let cancelled = false
    request(url).then(data => {
      if (!cancelled) { setDoc(data); select(data.active) }
    }).catch(e => { if (!cancelled) setError(e.message) })
    return () => { cancelled = true }
  }, [url])

  useEffect(() => {
    if (!dirty) return
    const warn = (e: BeforeUnloadEvent) => { e.preventDefault(); e.returnValue = true }
    window.addEventListener("beforeunload", warn)
    registerExitGuard(next => {
      if (!saving) show({ title: "放弃修改？", detail: "离开后未保存的数值将丢失。", submit: () => onExitTo(next) })
    })
    return () => { window.removeEventListener("beforeunload", warn); registerExitGuard(null) }
  }, [dirty, saving, registerExitGuard, onExitTo])

  if (!doc) return <p className="p-6">{error || "正在读取数值表…"}</p>
  const system = doc.systems[index]
  const { professions, experience: xp } = system.table
  const current = seriesFor(system)
  const cap = current.cap
  const reference = index !== compare && doc.systems[compare] ? seriesFor(doc.systems[compare]) : null
  const columns = system.columns ?? []
  const names = [...Object.values(labels), ...columns.map(c => c.name)]
  const jobs = Object.fromEntries(professions.map(p => [p.id, p.name]))
  const lv = Math.min(cap, level)
  function experience(n: number, key: "next" | "total") {
    const value = current[key](n)
    if (value == null) return "已满级"
    return <>{value}{reference && delta(value, reference[key](n))}</>
  }

  function edit(change: (draft: Document, current: System) => void) {
    const draft = structuredClone(doc!)
    change(draft, draft.systems[index])
    setDoc(draft)
    setDirty(true)
    setError("")
  }

  function add() {
    show({
      title: "新建体系", detail: "复制「" + system.name + "」的基础值、成长率、经验规则和自定义属性。",
      initial: "", taken: doc!.systems.map(s => s.name.trim()),
      submit(name) {
        edit(d => d.systems.push({ ...structuredClone(system), name }))
        setCompare(index)
        select(doc!.systems.length)
      },
    })
  }

  function remove() {
    show({
      title: "删除「" + system.name + "」？", detail: "保存全部后生效。",
      submit() {
        setCompare(-1)
        edit(d => {
          d.systems.splice(index, 1)
          if (index < d.active) d.active--
          select(d.active)
        })
      },
    })
  }

  function changeColumn(i?: number) {
    const initial = i == null ? "" : columns[i].name
    show({
      title: i == null ? "添加自定义属性" : "重命名属性", detail: "自定义属性仅用于分析，同名属性可跨体系对比。",
      initial, taken: names.filter(n => n !== initial),
      submit(name) {
        edit((_, s) => {
          const list = s.columns ??= []
          if (i == null) list.push({ name, values: {} })
          else list[i].name = name
        })
      },
    })
  }

  function cell(p: Profession, i: number, label: string) {
    if (tab === 0) {
      const value = current.value(p.id, label, lv)!
      return <>{value}{reference && delta(value, reference.value(p.id, label, lv))}</>
    }
    const stat = stats.find(k => labels[k] === label)
    if (!stat) {
      const ci = columns.findIndex(c => c.name === label)
      const entry = columns[ci].values[p.id] ?? zero
      const key = tab === 1 ? "base" : "growth"
      return <input className={field + " w-18 text-right"} aria-label={p.name + label} type="number" min={0}
        max={tab === 2 ? 100 : undefined} value={entry[key]} onChange={e => edit((_, s) => {
          s.columns![ci].values[p.id] = { ...entry, [key]: Number(e.target.value) }
        })}/>
    }
    const key = baseKey(p, stat)
    const { base, growth } = statValues(p, stat)
    if (tab === 1 ? !key : stat === "mov") return "—"
    return <input type="number" className={field + " w-18 text-right"} aria-label={p.name + labels[stat]}
      min={0} max={tab === 2 ? 100 : undefined} value={tab === 1 ? base : growth}
      onChange={e => edit((_, s) => {
        const row = s.table.professions[i]
        if (tab === 1 && key) row[key] = Number(e.target.value)
        if (tab === 2 && stat !== "mov") row.growths = { ...row.growths, [stat]: Number(e.target.value) }
      })} />
  }

  return <fieldset disabled={saving} className="min-w-0 space-y-5 overflow-auto p-5 text-sm sm:p-7">
    <div className="flex flex-wrap items-center gap-3">
      <h1 className="mr-2 text-xl font-semibold">数值表</h1>
      <select aria-label="数值体系" className={field + " max-w-60"} value={index} onChange={e => { select(Number(e.target.value)); setCompare(-1) }}>
        {doc.systems.map((s, i) => <option key={i} value={i}>{s.name}{doc.active === i ? " · 已启用" : ""}</option>)}
      </select>
      <button className={button} onClick={add}><Plus size={15}/>新建体系</button>
      {index !== doc.active && <>
        <button className={button} onClick={() => edit(d => { d.active = index })}><Check size={15}/>设为启用</button>
        <button className={button} onClick={remove} aria-label="删除体系"><Trash2 size={15}/></button>
      </>}
      <span className="ml-auto text-muted-foreground">{dirty ? "未保存" : doc.revision ? "已保存" : "默认配置"}</span>
      <button className="inline-flex items-center gap-2 rounded-lg bg-primary px-4 py-2 text-primary-foreground disabled:opacity-50"
        disabled={!dirty} onClick={async () => {
          setSaving(true)
          try { setDoc(await request(url, doc)); setDirty(false); setError("") }
          catch (e) { setError(String(e)) }
          finally { setSaving(false) }
        }}><Save size={15}/>{saving ? "保存中…" : "保存全部"}</button>
    </div>
    {error && <p role="alert" className="text-destructive">{error}</p>}
    <div className="flex flex-wrap items-center gap-3">
      <label>体系名称 <input className={field + " w-40"} value={system.name} onChange={e => edit((_, s) => { s.name = e.target.value })}/></label>
      <span className="text-muted-foreground">保存后，预览和新发布的战役使用「{doc.systems[doc.active].name}」。</span>
    </div>
    <div className="flex flex-wrap gap-1 border-b">
      {tabs.map((title, i) => <button key={title} aria-pressed={tab === i} onClick={() => setTab(i)}
        className={"border-b-2 px-4 py-2 " + (tab === i ? "border-primary font-semibold" : "border-transparent text-muted-foreground hover:bg-muted")}>{title}</button>)}
    </div>
    {tab >= 5 ? <Catalog key={tab} url={url} skills={tab === 6} professions={jobs} labels={labels}/> : <>
    {(tab === 0 || tab === 3 || tab === 4) && doc.systems.length > 1 && <div className="flex flex-wrap items-center gap-3">
      <label>对照体系 <select className={field} value={compare} onChange={e => setCompare(Number(e.target.value))}>
        <option value={-1}>不对比</option>
        {doc.systems.map((s, i) => i !== index && <option key={i} value={i}>{s.name}</option>)}
      </select></label>
      {reference && <span className="text-muted-foreground">{tab !== 3 && lv > reference.cap ? "当前等级超出对照上限 " + reference.cap :
        "差值为当前体系减去对照体系，横线表示缺少对应数值。"} 自定义属性按名称匹配。</span>}
    </div>}
    {(tab === 0 || tab === 4) && <div className="flex flex-wrap items-center gap-5 rounded-xl bg-muted/60 p-4 tabular-nums">
      <label>等级 <input className={field + " w-20"} type="number" min={1} max={cap} value={lv}
        onChange={e => setLevel(Math.max(1, Math.min(cap, Math.trunc(Number(e.target.value)))))} /></label>
      <input aria-label="预览等级" className="min-w-36 flex-1 accent-primary" type="range" min={1} max={cap} value={lv} onChange={e => setLevel(Number(e.target.value))}/>
      <span>满级 <b>{cap}</b>{reference && delta(cap, reference.cap)}</span><span>升级所需 <b>{experience(lv, "next")}</b></span><span>累计经验 <b>{experience(lv, "total")}</b></span>
    </div>}
    {tab === 4 ? <GrowthChart key={index} series={reference ? [current, reference] : [current]} labels={names}
      jobs={professions} level={lv} setLevel={setLevel}/> : <>
    {(tab === 1 || tab === 2) && <div className="flex flex-wrap items-center gap-2">
      <button className={button} onClick={() => changeColumn()}><Plus size={15}/>自定义属性</button>
      {columns.map((col, i) => <span className="inline-flex items-center gap-2 rounded-lg bg-muted px-3 py-2" key={col.name}>
        <button title="重命名" onClick={() => changeColumn(i)}>{col.name}</button>
        <button aria-label={"删除" + col.name} onClick={() => {
          show({ title: "删除「" + col.name + "」？", detail: "将同时删除该列所有职业数值。",
            submit: () => edit((_, s) => s.columns!.splice(i, 1)) })
        }}><Trash2 size={14}/></button>
      </span>)}
      <span className="text-muted-foreground">自定义列只用于分析，不参与战斗。点击列名可重命名。</span>
    </div>}
    {tab === 3 ? <div className="flex flex-wrap gap-4">
      {(["first", "step", "maxLevel"] as const).map((key, i) => <label key={key}>{["一级升二级", "每级递增", "等级上限"][i]} <input
        className={field + " w-26"} type="number" min={[1, 0, 2][i]} max={i === 2 ? 999 : 1000000} value={xp[key]}
        onChange={e => edit((_, s) => { s.table.experience[key] = Number(e.target.value) })}/></label>)}
    </div> : <p className="text-muted-foreground">{[
      "从一级逐级成长的期望值，不含装备和难度修正。实战随机加点，直接放置的高等级单位不补算成长。",
      "物理职业以力量为主，法术职业以魔攻为主。横线表示该项初始为零。",
      "每次升级时，各属性独立按此概率增加 1 点。移动力固定。",
    ][tab]}</p>}
    <div className="overflow-auto rounded-xl border">
      <table className="w-full whitespace-nowrap text-right tabular-nums [&_td]:px-3 [&_td]:py-2.5 [&_th]:px-3 [&_th]:py-3 [&_tr]:border-b [&_tbody_tr:hover]:bg-muted/50">
        <thead className="bg-muted"><tr>
          <th className="sticky left-0 bg-muted text-left">{tab === 3 ? "等级" : "职业"}</th>
          {(tab === 3 ? ["升级所需经验", "达到该等级累计经验"] : names).map(label => <th key={label}>{label}</th>)}
        </tr></thead>
        <tbody>{tab === 3 ? Array.from({ length: cap }, (_, i) =>
          <tr key={i} className={i + 1 === lv ? "bg-primary/10" : ""}><td className="text-left">Lv. {i + 1}</td><td>{experience(i + 1, "next")}</td><td>{experience(i + 1, "total")}</td></tr>
        ) : professions.map((p, i) => <tr key={p.id}>
          <th className="sticky left-0 bg-card text-left font-medium">{p.name}</th>
          {names.map(name => <td key={name}>{cell(p, i, name)}</td>)}
        </tr>)}</tbody>
      </table>
    </div>
    </>}
    </>}
    {dialog && <Dialog open onOpenChange={open => { if (!open) show(undefined) }}>
      <DialogContent>
        <DialogTitle>{dialog.title}</DialogTitle>
        <DialogDescription>{dialog.detail}</DialogDescription>
        <form className="space-y-4" onSubmit={e => {
          e.preventDefault()
          const input = e.currentTarget.elements.namedItem("entry") as HTMLInputElement | null
          const name = input?.value.trim() ?? ""
          if (input && (!name || dialog.taken?.includes(name))) {
            input.setCustomValidity("请输入不重复的名称。")
            input.reportValidity()
            return
          }
          show(undefined)
          dialog.submit(name)
        }}>
          {dialog.initial !== undefined && <input className={field + " w-full"} name="entry" required autoFocus
            aria-label="名称" placeholder="输入名称" defaultValue={dialog.initial} onChange={e => e.target.setCustomValidity("")}/>}
          <DialogFooter>
            <button type="button" className={button} onClick={() => show(undefined)}>取消</button>
            <button type="submit" className="rounded-lg bg-primary px-4 py-2 text-primary-foreground">确定</button>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>}
  </fieldset>
}
