import { useState } from "react"

type Series = {
  name: string
  cap: number
  value: (id: string, label: string, level: number) => number | undefined
}
interface Props {
  series: Series[]
  labels: string[]
  jobs: { id: string; name: string }[]
  level: number
  setLevel: (level: number) => void
}

export function GrowthChart({ series, labels, jobs, level, setLevel }: Props) {
  const [attribute, setAttribute] = useState(labels[0])
  const [selected, setSelected] = useState(jobs.slice(0, 2).map(p => p.id))
  const label = labels.includes(attribute) ? attribute : labels[0]
  const cap = series[0].cap
  const colors = ["#0d9488", "#6366f1", "#d97706", "#db2777"]
  const lines = selected.flatMap((id, i) => series.flatMap((s, j) => {
    const end = Math.min(cap, s.cap)
    const first = s.value(id, label, 1)
    const last = s.value(id, label, end)
    if (first == null || last == null) return []
    return [{ name: jobs.find(p => p.id === id)?.name + " · " + s.name, color: colors[i], dashed: !!j,
      first, last, end, current: level <= end ? s.value(id, label, level) : undefined }]
  }))
  const max = Math.max(1, ...lines.map(l => Math.ceil(l.last)))
  const x = (n: number) => 70 + 800 * (n - 1) / (cap - 1)
  const y = (n: number) => 256 - n / max * 224
  const ticks = Array.from({ length: Math.min(6, cap) }, (_, i) => 1 + Math.round(i * (cap - 1) / Math.min(5, cap - 1)))
  return <div className="space-y-4 rounded-xl border p-4">
    <div className="flex flex-wrap items-center gap-3">
      <label>成长属性 <select className="rounded-lg border bg-background px-3 py-2" value={label} onChange={e => setAttribute(e.target.value)}>
        {labels.map(name => <option key={name}>{name}</option>)}
      </select></label>
      <span className="text-muted-foreground">最多勾选 4 个职业。实线为当前体系，虚线为对照体系，曲线止于各自等级上限。</span>
    </div>
    <div className="flex flex-wrap gap-2">{jobs.map(job => {
      const active = selected.includes(job.id)
      return <button key={job.id} aria-pressed={active} disabled={!active && selected.length >= 4}
        className="rounded-full border px-3 py-1 disabled:opacity-40" style={active ? { borderColor: colors[selected.indexOf(job.id)], fontWeight: 600 } : {}}
        onClick={() => setSelected(active ? selected.filter(id => id !== job.id) : [...selected, job.id])}>{job.name}</button>
    })}</div>
    {!lines.length ? <p>请选择职业</p> : <>
      <svg viewBox="0 0 920 300" className="w-full cursor-crosshair text-xs text-muted-foreground" role="img" aria-label={label + "随等级变化的期望值"}
        onClick={e => {
          const svg = e.currentTarget
          const point = new DOMPoint(e.clientX, e.clientY).matrixTransform(svg.getScreenCTM()!.inverse())
          setLevel(Math.max(1, Math.min(cap, 1 + Math.round((point.x - 70) * (cap - 1) / 800))))
        }}>
        {[0, 1, 2, 3, 4].map(i => <g key={i}>
          <line x1="70" x2="870" y1={y(max*i/4)} y2={y(max*i/4)} stroke="currentColor" opacity=".18"/>
          <text x="59" y={y(max*i/4)+4} textAnchor="end" fill="currentColor">{max*i/4}</text>
        </g>)}
        {ticks.map(n => <text key={n} x={x(n)} y="280" textAnchor="middle" fill="currentColor">Lv. {n}</text>)}
        <line x1={x(level)} x2={x(level)} y1="20" y2="256" stroke="currentColor" strokeDasharray="3 4"/>
        {lines.map(l => <g key={l.name + l.dashed} stroke={l.color}>
          <line x1={x(1)} y1={y(l.first)} x2={x(l.end)} y2={y(l.last)} strokeWidth={l.dashed ? 2 : 3} strokeDasharray={l.dashed ? "6 5" : undefined}/>
          {l.current != null && <circle cx={x(level)} cy={y(l.current)} r={l.dashed ? 7 : 4} fill={l.dashed ? "none" : l.color} strokeWidth="2"/>}
        </g>)}
      </svg>
      <div className="flex flex-wrap gap-4 tabular-nums"><b>Lv. {level}</b>{lines.map(l => <span key={l.name + l.dashed} className="border-l-4 pl-2" style={{ borderColor: l.color, borderLeftStyle: l.dashed ? "dashed" : "solid" }}>
        {l.name} <b>{l.current ?? "超出上限"}</b>
      </span>)}</div>
    </>}
  </div>
}
