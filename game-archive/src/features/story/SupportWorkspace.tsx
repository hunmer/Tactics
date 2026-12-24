import { useEffect, useState } from "react"
import { Background, Controls, Position, ReactFlow, useNodesState, type Node, type ReactFlowInstance } from "@xyflow/react"
import "@xyflow/react/dist/style.css"
import { studioFetch } from "../../studioFetch.mjs"

type Role = { id: string; name: string; battleName?: string; group: string; x: number; y: number }
type Scene = {
  id: string; title: string
  support: { rank: string; required_points: number; min_chapter: number; max_chapter: number; requires_scene: string | null; pair: string[]; requires?: { route?: string; choice?: string } }
  lines: { speaker: string; text: string }[]
}
type Link = { source: string; target: string; initial: number; scenes: Scene[] }
type Graph = { nodes: Role[]; edges: Link[] }
type Props = {
  projectId: string
  registerExitGuard: (guard: ((next: string) => void) | null) => void
  onExitTo: (next: string) => void
}
const colors = ["#64748b", "#0d9488", "#7c3aed", "#db2777", "#d97706", "#2563eb"]
const pairKey = (e: Link) => [e.source, e.target].sort().join(":")
const field = "min-w-0 w-full rounded border bg-background px-2 py-1.5"
const button = "rounded border px-3 py-1.5 hover:bg-muted disabled:opacity-40"

async function request(url: string, body?: object): Promise<{ revision: number; document: Graph }> {
  const response = await studioFetch(url, body && {
    method: "PUT", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body),
  })
  const data = await response.json()
  if (!response.ok) throw new Error(data.error ?? "读取关系图谱失败")
  return data
}

export function SupportWorkspace({ projectId, registerExitGuard, onExitTo }: Props) {
  const url = "/api/v1/projects/" + projectId + "/supports"
  const [revision, setRevision] = useState<number>()
  const [graph, setGraph] = useState<Graph>({ nodes: [], edges: [] })
  const [nodes, setNodes, onNodesChange] = useNodesState<Node>([])
  const [flow, setFlow] = useState<ReactFlowInstance>()
  const [selected, select] = useState("")
  const [dirty, setDirty] = useState(false)
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState("")
  const [id, setId] = useState("")
  const groups = ["", ...new Set(graph.nodes.map(n => n.group).filter(Boolean))]
  const role = graph.nodes.find(n => n.id === selected)
  const link = graph.edges.find(e => pairKey(e) === selected)
  const name = (key: string) => graph.nodes.find(n => n.id === key)?.name ?? "旁白"

  useEffect(() => {
    let active = true
    request(url).then(data => {
      if (!active) return
      setGraph(data.document)
      setRevision(data.revision)
      setNodes(data.document.nodes.map(({ id, x, y }) => ({ id, position: { x, y }, data: {} })))
    }).catch(e => setError(e.message))
    return () => { active = false }
  }, [url, setNodes])

  useEffect(() => {
    if (!dirty) return
    registerExitGuard(next => { if (confirm("放弃未保存的关系图谱修改？")) onExitTo(next) })
    const warn = (e: BeforeUnloadEvent) => e.preventDefault()
    window.addEventListener("beforeunload", warn)
    return () => { registerExitGuard(null); window.removeEventListener("beforeunload", warn) }
  }, [dirty, registerExitGuard, onExitTo])

  function edit(change: (draft: Graph) => void) {
    const draft = structuredClone(graph)
    change(draft)
    setGraph(draft)
    setDirty(true)
    setError("")
  }
  function updateLink(change: (edge: Link) => void) {
    edit(g => change(g.edges.find(e => pairKey(e) === selected)!))
  }
  async function save() {
    setSaving(true)
    try {
      const data = await request(url, { revision, document: graph })
      setRevision(data.revision)
      setDirty(false)
      setError("")
    } catch (e) { setError(String(e)) }
    finally { setSaving(false) }
  }
  function arrangeGroups() {
    const positions = new Map<string, { x: number; y: number }>()
    groups.filter(group => graph.nodes.some(n => n.group === group)).forEach((group, column) => {
      graph.nodes.filter(n => n.group === group).forEach((n, row) => {
        positions.set(n.id, { x: column * 320, y: row * 110 })
      })
    })
    edit(g => g.nodes.forEach(n => Object.assign(n, positions.get(n.id))))
    setNodes(ns => ns.map(n => ({ ...n, position: positions.get(n.id)! })))
    requestAnimationFrame(() => flow?.fitView({ padding: 0.15 }))
  }
  function addRole() {
    if (!/^[a-zA-Z0-9_-]{1,100}$/.test(id) || id === "narrator" || graph.nodes.some(n => n.id === id))
      return setError("请输入唯一角色 ID（字母、数字、下划线或短横线）")
    const x = Math.max(-200, ...graph.nodes.map(n => n.x)) + 200
    edit(g => g.nodes.push({ id, name: id, group: "", x, y: 0 }))
    setNodes(ns => [...ns, { id, position: { x, y: 0 }, data: {} }])
    void flow?.setCenter(x + 75, 30, { zoom: 1, duration: 250 })
    select(id)
    setId("")
  }
  if (revision === undefined) return <div className="p-6">{error || "正在加载关系图谱…"}</div>
  return <div className="flex h-full min-h-0 flex-1 flex-col text-sm">
    <header className="flex items-center gap-3 border-b px-4 py-3">
      <strong>关系图谱</strong>
      <span className="text-muted-foreground">{nodes.length} 位角色 · {graph.edges.length} 组关系</span>
      <button className={button} disabled={saving || groups.length < 2} onClick={arrangeGroups}>按组排列</button>
      <span className="ml-auto text-red-500" role="alert">{error}</span>
      <button className="rounded bg-primary px-4 py-2 text-primary-foreground disabled:opacity-60"
        disabled={!dirty || saving} onClick={save}>{saving ? "保存中…" : dirty ? "保存图谱" : "已保存"}</button>
    </header>
    <div className="flex min-h-0 flex-1" inert={saving}>
      <div className="min-w-0 flex-1">
        <ReactFlow onInit={setFlow} fitView deleteKeyCode={null} onNodesChange={onNodesChange}
          nodes={nodes.map(n => {
            const r = graph.nodes.find(item => item.id === n.id)!
            const color = colors[groups.indexOf(r.group) % colors.length]
            return { ...n, sourcePosition: Position.Right, targetPosition: Position.Left,
              style: { borderColor: color, borderLeftWidth: 5, outline: selected === n.id ? "2px solid " + color : "" },
              data: { label: <><b>{r.name}</b><div style={{ color }}>{r.group || "未分组"}</div></> } }
          })}
          edges={graph.edges.map(e => ({
            ...e, id: pairKey(e), label: "♥ " + e.initial, interactionWidth: 22,
            style: { stroke: pairKey(e) === selected ? "#e11d48" : "#94a3b8", strokeWidth: pairKey(e) === selected ? 4 : 1.5 },
          }))}
          onNodeClick={(_, n) => select(n.id)} onEdgeClick={(_, e) => select(e.id)} onPaneClick={() => select("")}
          onNodeDragStop={(_, _node, moved) => edit(g => {
            for (const n of moved) Object.assign(g.nodes.find(r => r.id === n.id)!, n.position)
          })}
          onConnect={({ source, target }) => {
            if (source === target) return
            const edge = { source, target, scenes: [], initial: 0 }
            if (!graph.edges.some(e => pairKey(e) === pairKey(edge))) edit(g => g.edges.push(edge))
            select(pairKey(edge))
          }}>
          <Background /><Controls />
        </ReactFlow>
      </div>
      <aside className="w-80 space-y-4 overflow-auto border-l p-4">
        <div className="flex gap-2">
          <input className={field} placeholder="战场 characterId" value={id} onChange={e => setId(e.target.value.trim())} />
          <button className={button + " shrink-0"} onClick={addRole}>添加角色</button>
        </div>
        {role ? <>
          <strong>{role.id}</strong>
          {role.battleName && <p className="text-muted-foreground">旧地图匹配名 · {role.battleName}</p>}
          {(["name", "group"] as const).map(key => <label key={key} className="block">{key === "name" ? "角色名" : "分组 · 输入新组或选择已有组"}
            <input className={field} list={key === "group" ? "support-groups" : undefined} value={role[key]}
              onChange={e => edit(g => { g.nodes.find(n => n.id === selected)![key] = e.target.value })} />
          </label>)}
          <datalist id="support-groups">{groups.slice(1).map(g => <option key={g}>{g}</option>)}</datalist>
          {graph.edges.filter(e => [e.source, e.target].includes(selected)).map(e =>
            <button className={button + " block w-full"} key={pairKey(e)} onClick={() => select(pairKey(e))}>
              {name(e.source === selected ? e.target : e.source)} · ♥ {e.initial}</button>)}
          <button className={button} disabled={graph.edges.some(e => [e.source, e.target].includes(selected))}
            onClick={() => {
              edit(g => { g.nodes = g.nodes.filter(n => n.id !== selected) })
              setNodes(ns => ns.filter(n => n.id !== selected))
              select("")
            }}>移除孤立角色</button>
        </> : link ? <>
          <h3 className="font-semibold">{name(link.source)} × {name(link.target)}</h3>
          <label className="block">初始亲密度<input className={field} type="number" min={0} value={link.initial}
            onChange={e => updateLink(l => { l.initial = Number(e.target.value) })} /></label>
          {link.scenes.map((scene, i) => {
            const update = (fn: (s: Scene) => void) => updateLink(l => fn(l.scenes[i]))
            return <details key={scene.id} className="space-y-2 rounded border p-2">
              <summary className="cursor-pointer">{scene.support.rank} · {scene.title}　♥ {scene.support.required_points}</summary>
              <input className={field} placeholder="标题" value={scene.title} onChange={e => update(s => { s.title = e.target.value })} />
              <div className="flex gap-1">{(["required_points", "min_chapter", "max_chapter"] as const).map((key, j) =>
                <label key={key}>{["门槛", "起始章", "截止章"][j]}<input type="number" className={field} value={scene.support[key]}
                  onChange={e => update(s => { s.support[key] = Number(e.target.value) })} /></label>)}</div>
              <select className={field} aria-label="剧情条件" value={scene.support.requires?.route ?? scene.support.requires?.choice ?? ""}
                onChange={e => update(s => {
                  if (!e.target.value) delete s.support.requires
                  else s.support.requires = e.target.value === "B" ? { route: "B" } : { choice: "allow_convoy" }
                })}>
                <option value="">不限剧情分支</option><option value="B">第 11 章 · B 路线</option>
                <option value="allow_convoy">第 10 章 · 放行车队</option>
              </select>
              {scene.lines.map((line, j) => <div key={j}>
                <div className="flex"><select className={field} value={line.speaker} onChange={e => update(s => { s.lines[j].speaker = e.target.value })}>
                  {[link.source, link.target, "narrator"].map(k => <option key={k} value={k}>{name(k)}</option>)}
                </select><button className={button} aria-label="删除台词" onClick={() => update(s => s.lines.splice(j, 1))}>×</button></div>
                <textarea className={field} value={line.text} onChange={e => update(s => { s.lines[j].text = e.target.value })} />
              </div>)}
              <button className={button} onClick={() => update(s => s.lines.push({ speaker: link.source, text: "" }))}>＋ 台词</button>
              {i === link.scenes.length - 1 && <button className={button} onClick={() => {
                if (confirm("删除该级会话？")) updateLink(l => l.scenes.pop())
              }}>删除会话</button>}
            </details>
          })}
          {link.scenes.length < 3 && <button className={button} onClick={() => updateLink(l => {
            const i = l.scenes.length
            l.scenes.push({ id: "support_" + crypto.randomUUID(), title: "新会话", lines: [{ speaker: l.source, text: "" }],
              support: { rank: "CBA"[i], pair: [l.source, l.target], min_chapter: 1, max_chapter: 99,
                required_points: [20, 50, 90][i], requires_scene: l.scenes[i - 1]?.id ?? null } })
          })}>＋ { "CBA"[link.scenes.length] } 级会话</button>}
          <button className={button + " block text-red-500"} onClick={() => {
            if (!confirm("删除这条关系及其全部会话？")) return
            edit(g => { g.edges = g.edges.filter(e => pairKey(e) !== selected) })
            select("")
          }}>删除关系</button>
        </> : <>
          <p className="leading-6 text-muted-foreground">拖动角色调整位置，从右侧端点拖到另一角色左侧建立双向关系。点击角色分组，点击连线编辑亲密度与会话。</p>
          {groups.map((group, i) => <div key={group}>
            <b style={{ color: colors[i % colors.length] }}>{group || "未分组"}</b>
            <div className="mt-2 flex flex-wrap gap-1">{graph.nodes.filter(n => n.group === group).map(n =>
              <button key={n.id} className={button} onClick={() => { select(n.id); void flow?.setCenter(n.x + 75, n.y + 30, { zoom: 1 }) }}>{n.name}</button>)}</div>
          </div>)}
        </>}
      </aside>
    </div>
  </div>
}
