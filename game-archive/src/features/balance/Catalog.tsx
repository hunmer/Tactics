import { useEffect, useState } from "react"
import { studioFetch } from "@/studioFetch.mjs"
import { elementLabels, skillTypes } from "../../../shared/battle_skill.mjs"

type Item = { id: string; name: string; slot: string; stats: Record<string, number>; allowed_professions: string[] }
type Skill = {
  id: string; name: string; type: string; element: string; range: number[]; power: number
  mpCost: number; cooldown: number; hitBonus?: number; professionIds?: string[]
  stat?: string; buffValue?: number; buffTurns?: number
}
type Data = { equipment: Item[]; skills: Skill[]; archived: boolean }
const slots: Record<string, string> = { weapon: "武器", shield: "盾牌", staff: "法杖", relic: "遗物" }

interface Props {
  url: string
  skills: boolean
  professions: Record<string, string>
  labels: Record<string, string>
}

export function Catalog({ url, skills, professions, labels }: Props) {
  const [data, setData] = useState<Data>()
  const [error, setError] = useState("")
  const [query, search] = useState("")
  const [job, select] = useState("")
  useEffect(() => {
    const controller = new AbortController()
    studioFetch(url + "/catalog", { signal: controller.signal }).then(async response => {
      const body = await response.json()
      if (!response.ok) throw new Error(body.error)
      setData(body)
    }).catch(e => { if (!controller.signal.aborted) setError(e.message) })
    return () => controller.abort()
  }, [url])

  if (!data) return <p>{error || "正在读取目录…"}</p>
  const stats = Object.keys(labels).filter(key => data.equipment.some(item => item.stats[key] !== undefined))
  const headers = skills
    ? ["技能", "类型", "元素", "威力", "消耗 MP", "冷却", "射程", "命中修正", "增减益", "关联职业"]
    : ["装备", "部位", ...stats.map(key => labels[key]), "适用职业"]
  const jobs = (ids: string[]) => ids.map(id => professions[id] || id).join("、")
  const signed = (n: number) => n > 0 ? "+" + n : String(n)
  const rows = skills ? data.skills.map(s => ({
    id: s.id, jobs: s.professionIds ?? [],
    cells: [s.name, skillTypes[s.type], elementLabels[s.element], s.power, s.mpCost, s.cooldown,
      s.range?.join("–"), s.hitBonus, s.stat && s.buffValue != null ? `${labels[s.stat] ?? s.stat} ${signed(s.buffValue)} · ${s.buffTurns} 回合` : "—",
      jobs(s.professionIds ?? []) || "未分配"],
  })) : data.equipment.map(item => ({
    id: item.id, jobs: item.allowed_professions,
    cells: [item.name, slots[item.slot] ?? item.slot, ...stats.map(k => item.stats[k] ? signed(item.stats[k]) : "—"),
      jobs(item.allowed_professions) || "通用"],
  }))
  const filtered = rows.filter(row =>
    (!job || row.jobs.includes(job) || (!skills && !row.jobs.length)) &&
    [row.id, ...row.cells].join(" ").toLowerCase().includes(query.trim().toLowerCase()))
  return <div className="space-y-4">
    <div className="flex flex-wrap items-center gap-3">
      <input type="search" className="rounded-lg border bg-background px-3 py-2" placeholder="搜索名称、类型或 ID" value={query} onChange={e => search(e.target.value)}/>
      <select className="rounded-lg border bg-background px-3 py-2" aria-label="筛选职业" value={job} onChange={e => select(e.target.value)}>
        <option value="">全部职业</option>
        {Object.entries(professions).map(([id, name]) => <option key={id} value={id}>{name}</option>)}
      </select>
      <span className="text-muted-foreground">{skills ? (data.archived ? "档案技能" : "内置技能") : "内置装备加成"} · {filtered.length} / {rows.length} · 各体系共用，只读</span>
    </div>
    <div className="max-h-[58vh] overflow-auto rounded-xl border">
      <table className="w-full whitespace-nowrap text-right tabular-nums [&_td]:p-3 [&_th]:p-3 [&_tr]:border-b [&_tbody_tr:hover]:bg-muted/50">
        <thead className="sticky top-0 z-10 bg-muted"><tr>{headers.map((h,i) => <th className={i ? "" : "text-left"} key={h}>{h}</th>)}</tr></thead>
        <tbody>{filtered.map(row => <tr key={row.id}>
          <th className="sticky left-0 bg-card text-left font-medium">{row.cells[0]}<small className="block text-muted-foreground">{row.id}</small></th>
          {row.cells.slice(1).map((value,i) => <td key={i}>{value ?? "—"}</td>)}
        </tr>)}</tbody>
      </table>
      {!filtered.length && <p className="p-6 text-center text-muted-foreground">没有符合条件的条目</p>}
    </div>
  </div>
}
