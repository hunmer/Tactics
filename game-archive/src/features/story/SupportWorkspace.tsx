import { useEffect, useMemo, useState } from "react"
import { Background, Controls, ConnectionMode, ReactFlow, useNodesState, type Node, type ReactFlowInstance } from "@xyflow/react"
import "@xyflow/react/dist/style.css"
import { ArrowLeft, Check, Heart, LayoutGrid, Plus, Save, Search, Trash2, UserPlus, Users } from "lucide-react"
import { Accordion, AccordionContent, AccordionItem, AccordionTrigger } from "@/components/ui/accordion"
import { AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent, AlertDialogDescription, AlertDialogFooter, AlertDialogHeader, AlertDialogTitle } from "@/components/ui/alert-dialog"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { Separator } from "@/components/ui/separator"
import { Textarea } from "@/components/ui/textarea"
import { listAssets, profileBlobUrl } from "@/features/assets/api"
import { supportLayout, cardWidth, cardHeight } from "../../../shared/supportLayout.mjs"
import { Avatar, supportEdgeTypes, Portraits, supportNodeTypes } from "./SupportCard"
import { curveRoutes } from "../../../shared/supportCurves.mjs"
import { studioFetch } from "../../studioFetch.mjs"

type Role = { id: string; name: string; battleName?: string; faction?: string; title?: string; group: string; x: number; y: number }
type Scene = {
  id: string; title: string
  support: { rank: string; required_points: number; min_chapter: number; max_chapter: number; requires_scene: string | null; pair: string[]; requires?: { route?: string; choice?: string } }
  lines: { speaker: string; text: string }[]
}
type Link = { stage_name?: string; source: string; target: string; initial: number; scenes: Scene[] }
type Graph = { nodes: Role[]; edges: Link[] }
type Props = {
  projectId: string
  registerExitGuard: (guard: ((next: string) => void) | null) => void
  onExitTo: (next: string) => void
}
const colors = ["#64748b", "#0d9488", "#7c3aed", "#db2777", "#d97706", "#2563eb"]
const pairKey = (e: Link) => [e.source, e.target].sort().join(":")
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
  const [adding, setAdding] = useState(false)
  const [search, setSearch] = useState("")
  const [confirm, ask] = useState<{ title: string; action: () => void }>()
  const [portraits, setPortraits] = useState(new Map<string, string>())
  useEffect(() => {
    let active = true
    listAssets(projectId, "character").then(({ assets }) => {
      if (!active) return
      const paths = new Map<string, string>()
      for (const asset of assets) {
        const sha = asset.profile?.avatar?.sha256
        if (sha) paths.set(asset.id.replace(/^char_/, ""), profileBlobUrl(projectId, asset.id, "avatar", sha))
      }
      setPortraits(paths)
    }).catch(() => { /* 无素材库权限时仍可用内置立绘 */ })
    return () => { active = false }
  }, [projectId])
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
    registerExitGuard(next => ask({ title: "放弃未保存的修改？", action: () => onExitTo(next) }))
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
    const positions = supportLayout(graph.nodes, graph.edges)
    edit(g => g.nodes.forEach(n => Object.assign(n, positions.get(n.id))))
    setNodes(ns => ns.map(n => ({ ...n, position: positions.get(n.id)! })))
    requestAnimationFrame(() => flow?.fitView({ padding: 32, maxZoom: 1.15, duration: 300 }))
  }
  function addRole() {
    if (!/^[a-zA-Z0-9_-]{1,100}$/.test(id) || id === "narrator" || graph.nodes.some(n => n.id === id))
      return setError("请输入唯一角色 ID（字母、数字、下划线或短横线）")
    const x = Math.max(-200, ...graph.nodes.map(n => n.x)) + 258
    edit(g => g.nodes.push({ id, name: id, group: "", x, y: 0 }))
    setNodes(ns => [...ns, { id, position: { x, y: 0 }, data: {} }])
    void flow?.setCenter(x + cardWidth / 2, cardHeight / 2, { zoom: 1, duration: 250 })
    setAdding(false)
    select(id)
    setId("")
  }
  const routes = useMemo(() => curveRoutes(nodes, graph.edges), [nodes, graph.edges])
  const relations = useMemo(() => {
    const byId = new Map(graph.nodes.map(n => [n.id, [] as Link[]]))
    for (const e of graph.edges) {
      byId.get(e.source)?.push(e)
      byId.get(e.target)?.push(e)
    }
    return byId
  }, [graph])
  const related = relations.get(selected) ?? []
  const highlight = new Set((link ? [link] : related).flatMap(e => [e.source, e.target]))
  const visible = graph.nodes.filter(n => (n.name + " " + n.id).toLowerCase().includes(search.trim().toLowerCase()))
    .sort((a, b) => relations.get(b.id)!.length - relations.get(a.id)!.length || a.name.localeCompare(b.name, "zh"))
  const colorOf = (group: string) => colors[groups.indexOf(group) % colors.length]
  function focus(r: Role) {
    select(r.id)
    void flow?.setCenter(r.x + cardWidth / 2, r.y + cardHeight / 2, { zoom: 1, duration: 250 })
  }
  if (revision === undefined) return <div className="p-6">{error || "正在加载关系图谱…"}</div>
  return <Portraits.Provider value={portraits}>
    <div className="flex h-full min-h-0 flex-1 flex-col text-sm">
      <header className="flex flex-wrap items-center gap-2 border-b px-4 py-3">
        <h2 className="mr-1 font-semibold">关系图谱</h2>
        <Badge variant="secondary">{nodes.length} 位角色</Badge>
        <Badge variant="secondary">{graph.edges.length} 组关系</Badge>
        <span className="ml-auto text-xs text-muted-foreground">{dirty && "有未保存的修改"}</span>
        <Button variant="outline" size="sm" disabled={saving || !nodes.length} onClick={arrangeGroups}>
          <LayoutGrid />自动排列
        </Button>
        <Button variant="outline" size="sm" disabled={saving} onClick={() => setAdding(true)}><UserPlus />添加角色</Button>
        <Button size="sm" disabled={!dirty || saving} onClick={save}>
          {dirty ? <Save /> : <Check />}{saving ? "保存中…" : dirty ? "保存图谱" : "已保存"}
        </Button>
      </header>
      {error && !adding && <p className="bg-destructive/10 px-4 py-2 text-destructive" role="alert">{error}</p>}
      <div className="flex min-h-0 flex-1" inert={saving}>
        <div className="min-w-0 flex-1 bg-muted/30">
          <ReactFlow onInit={setFlow} fitView fitViewOptions={{ padding: 32, maxZoom: 1.15 }}
            nodeTypes={supportNodeTypes} edgeTypes={supportEdgeTypes} connectionMode={ConnectionMode.Loose} minZoom={0.1}
            deleteKeyCode={null} onNodesChange={onNodesChange}
            nodes={nodes.map(n => {
              const r = graph.nodes.find(item => item.id === n.id)!
              return { ...n, type: "support", width: cardWidth, height: cardHeight, data: {
                name: r.name, faction: r.faction, title: r.title, group: r.group, color: colorOf(r.group), count: relations.get(n.id)!.length,
                active: selected === n.id || Boolean(link && highlight.has(n.id)),
                dim: Boolean(selected && n.id !== selected && !highlight.has(n.id)),
              } }
            })}
            edges={graph.edges.map((e, i) => {
              const key = pairKey(e)
              const active = key === selected || e.source === selected || e.target === selected
              return {
                id: key, source: e.source, target: e.target,
                ...routes[i], type: "support", zIndex: active ? 1 : 0,
                label: e.stage_name?.trim() || (e.scenes.length ? e.scenes.length + " 段会话" : "支援"),
                data: { ...routes[i].data, points: e.initial, open: () => select(key), active, dim: Boolean(selected && !active) },
                style: { stroke: active ? "#6366f1" : "#94a3b8", opacity: active ? 1 : selected ? 0.2 : 0.72, strokeWidth: active ? 3 : 1.6 },
              }
            })}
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
            <Background gap={22} size={1.2} /><Controls showInteractive={false} />
          </ReactFlow>
        </div>
        <aside className="flex w-[clamp(18rem,26vw,23rem)] shrink-0 flex-col border-l bg-card">
          <div className="flex h-14 shrink-0 items-center gap-2 border-b px-4">
            {selected ? <Button variant="ghost" size="icon-sm" aria-label="返回角色列表" onClick={() => select("")}><ArrowLeft /></Button> : <Users className="size-4 text-muted-foreground" />}
            <h3 className="font-semibold">{role ? "角色资料" : link ? "支援关系" : "角色列表"}</h3>
            {!selected && <Badge variant="outline" className="ml-auto">按关系数排序</Badge>}
          </div>
          <div key={selected} className="min-h-0 flex-1 space-y-4 overflow-auto p-4">
            {role ? <>
              <div className="flex items-center gap-3">
                <Avatar id={role.id} name={role.name} className="size-14" />
                <div className="min-w-0">
                  <h4 className="truncate text-base font-semibold">{role.name}</h4>
                  <p className="truncate text-xs text-muted-foreground">{role.id}</p>
                </div>
              </div>
              {(["name", "faction", "title", "group"] as const).map(key => <div key={key} className="space-y-2">
                <Label htmlFor={key}>{{ name: "显示名称", faction: "所属阵营", title: "身份 / 职业", group: "角色分组" }[key]}</Label>
                <Input id={key} list={key === "group" ? "support-groups" : undefined} value={role[key] ?? ""}
                  placeholder={key === "group" ? "新建或选择分组" : ""}
                  onChange={e => edit(g => { g.nodes.find(n => n.id === selected)![key] = e.target.value })} />
              </div>)}
              <datalist id="support-groups">{groups.slice(1).map(g => <option key={g}>{g}</option>)}</datalist>
              {role.battleName && <p className="text-xs text-muted-foreground">旧地图匹配名 · {role.battleName}</p>}
              <Separator />
              <h4 className="font-medium">关联角色 · {related.length}</h4>
              {related.map(e => {
                const other = e.source === selected ? e.target : e.source
                return <Button key={pairKey(e)} variant="ghost" className="flex h-12 w-full justify-start px-2" onClick={() => select(pairKey(e))}>
                  <Avatar id={other} name={name(other)} /><span className="truncate">{name(other)}</span>
                  <span className="ml-auto text-rose-500">♥ {e.initial}</span>
                </Button>
              })}
              {!related.length && <Button variant="outline" className="w-full text-destructive" onClick={() => ask({
                title: "移除角色「" + role.name + "」？", action: () => {
                  edit(g => { g.nodes = g.nodes.filter(n => n.id !== selected) })
                  setNodes(ns => ns.filter(n => n.id !== selected))
                  select("")
                },
              })}><Trash2 />移除角色</Button>}
            </> : link ? <>
              <div className="grid grid-cols-[1fr_auto_1fr] items-center gap-2 rounded-xl bg-muted/60 px-2 py-4">
                {[link.source, link.target].map((key, i) => <Button key={key} variant="ghost" className="relative h-auto min-w-0 flex-col px-1"
                  style={{ gridColumn: i * 2 + 1, gridRow: 1 }} onClick={() => focus(graph.nodes.find(n => n.id === key)!)}>
                  <Avatar id={key} name={name(key)} className="size-14" /><span className="max-w-full truncate">{name(key)}</span>
                </Button>)}
                <Heart className="col-start-2 row-start-1 size-5 fill-rose-100 text-rose-500" />
              </div>
              <div className="space-y-2">
                <Label htmlFor="theme">连线标注</Label>
                <Input id="theme" placeholder="支援主题或关系名称" value={link.stage_name ?? ""}
                  onChange={e => updateLink(l => { l.stage_name = e.target.value })} />
              </div>
              <div className="flex items-center justify-between">
                <Label htmlFor="initial">初始亲密度</Label>
                <Input id="initial" className="w-24" type="number" min={0} value={link.initial}
                  onChange={e => updateLink(l => { l.initial = Number(e.target.value) })} />
              </div>
              <Separator />
              <h4 className="font-medium">支援会话 · {link.scenes.length} / 3</h4>
              <Accordion type="single" collapsible>
                {link.scenes.map((scene, i) => {
                  const update = (fn: (s: Scene) => void) => updateLink(l => fn(l.scenes[i]))
                  return <AccordionItem key={scene.id} value={scene.id}>
                    <AccordionTrigger className="items-center gap-2">
                      <Badge variant="secondary">{scene.support.rank}</Badge>
                      <span className="min-w-0 flex-1 truncate">{scene.title}</span>
                      <span className="text-xs text-rose-500">♥ {scene.support.required_points}</span>
                    </AccordionTrigger>
                    <AccordionContent className="space-y-3">
                      <Input aria-label="会话标题" placeholder="会话标题" value={scene.title} onChange={e => update(s => { s.title = e.target.value })} />
                      <div className="grid grid-cols-3 gap-2">{(["required_points", "min_chapter", "max_chapter"] as const).map((key, j) =>
                        <Label key={key} className="block space-y-1.5 text-xs">{["门槛", "起始章", "截止章"][j]}
                          <Input type="number" min={j ? 1 : 0} value={scene.support[key]}
                            onChange={e => update(s => { s.support[key] = Number(e.target.value) })} />
                        </Label>)}</div>
                      <Select value={scene.support.requires?.route ?? scene.support.requires?.choice ?? "any"}
                        onValueChange={value => update(s => {
                          if (value === "any") delete s.support.requires
                          else s.support.requires = value === "B" ? { route: "B" } : { choice: "allow_convoy" }
                        })}>
                        <SelectTrigger className="w-full" aria-label="剧情条件"><SelectValue /></SelectTrigger>
                        <SelectContent>
                          <SelectItem value="any">不限剧情分支</SelectItem><SelectItem value="B">第 11 章 · B 路线</SelectItem>
                          <SelectItem value="allow_convoy">第 10 章 · 放行车队</SelectItem>
                        </SelectContent>
                      </Select>
                      {scene.lines.map((line, j) => <div key={j} className="space-y-2 rounded-xl bg-muted/50 p-2">
                        <div className="flex items-center gap-2">
                          {line.speaker !== "narrator" && <Avatar key={line.speaker} id={line.speaker} name={name(line.speaker)} className="size-7" />}
                          <Select value={line.speaker} onValueChange={v => update(s => { s.lines[j].speaker = v })}>
                            <SelectTrigger className="h-8 min-w-0 flex-1" aria-label="发言人"><SelectValue /></SelectTrigger>
                            <SelectContent>{[link.source, link.target, "narrator"].map(k => <SelectItem key={k} value={k}>{name(k)}</SelectItem>)}</SelectContent>
                          </Select>
                          <Button size="icon-sm" variant="ghost" aria-label="删除台词" onClick={() => update(s => s.lines.splice(j, 1))}><Trash2 /></Button>
                        </div>
                        <Textarea aria-label="台词" className="bg-card" value={line.text} onChange={e => update(s => { s.lines[j].text = e.target.value })} />
                      </div>)}
                      <Button size="sm" variant="outline" onClick={() => update(s => s.lines.push({ speaker: link.source, text: "" }))}><Plus />台词</Button>
                      {i === link.scenes.length - 1 && <Button size="sm" variant="ghost" className="text-destructive" onClick={() =>
                        ask({ title: "删除该级会话？", action: () => updateLink(l => l.scenes.pop()) })}>删除会话</Button>}
                    </AccordionContent>
                  </AccordionItem>
                })}
              </Accordion>
              {link.scenes.length < 3 && <Button variant="outline" className="w-full" onClick={() => updateLink(l => {
                const i = l.scenes.length
                l.scenes.push({ id: "support_" + crypto.randomUUID(), title: "新会话", lines: [{ speaker: l.source, text: "" }],
                  support: { rank: "CBA"[i], pair: [l.source, l.target], min_chapter: 1, max_chapter: 99,
                    required_points: [20, 50, 90][i], requires_scene: l.scenes[i - 1]?.id ?? null } })
              })}><Plus />添加 {"CBA"[link.scenes.length]} 级会话</Button>}
              <Button variant="ghost" className="w-full text-destructive" onClick={() => ask({
                title: "删除这条关系及其全部会话？", action: () => {
                  edit(g => { g.edges = g.edges.filter(e => pairKey(e) !== selected) })
                  select("")
                },
              })}><Trash2 />删除关系</Button>
            </> : <>
              <div className="relative">
                <Search className="absolute left-3 top-2.5 size-4 text-muted-foreground" />
                <Input className="pl-9" placeholder="搜索角色名或 ID" value={search} onChange={e => setSearch(e.target.value)} />
              </div>
              {!visible.length && <p className="text-center text-muted-foreground">{nodes.length ? "没有匹配的角色" : "添加角色开始绘制关系"}</p>}
              {groups.map(group => {
                const members = visible.filter(n => n.group === group)
                return members.length > 0 && <section key={group}>
                  <h4 className="mb-1 flex items-center gap-2 px-2 text-xs font-medium text-muted-foreground">
                    <span style={{ background: colorOf(group) }} className="size-2 rounded-full" />{group || "未分组"} · {members.length}
                  </h4>
                  {members.map(n => <Button key={n.id} variant="ghost" className="h-12 w-full justify-start gap-3 px-2" onClick={() => focus(n)}>
                    <Avatar id={n.id} name={n.name} /><span className="truncate">{n.name}</span>
                    <Badge variant="secondary" className="ml-auto tabular-nums">{relations.get(n.id)!.length}</Badge>
                  </Button>)}
                </section>
              })}
            </>}
          </div>
          {!selected && <p className="border-t px-4 py-3 text-xs leading-5 text-muted-foreground">拖动卡片边缘的圆点连接角色。点击角色编辑分组，点击连线编辑亲密度与会话。</p>}
        </aside>
      </div>
    </div>
    <Dialog open={adding} onOpenChange={open => { setAdding(open); setError(""); setId("") }}>
      <DialogContent className="sm:max-w-sm">
        <DialogHeader><DialogTitle>添加角色</DialogTitle><DialogDescription>选择项目角色或输入战场 characterId。</DialogDescription></DialogHeader>
        <form className="space-y-4" onSubmit={e => { e.preventDefault(); addRole() }}>
          <Input aria-label="角色 ID" placeholder="角色 ID" value={id} onChange={e => setId(e.target.value.trim())} />
          {error && <p role="alert" className="text-destructive">{error}</p>}
          <div className="max-h-60 space-y-1 overflow-auto">
            {[...portraits.keys()].filter(key => !relations.has(key) && key.includes(id)).map(key =>
              <Button type="button" key={key} variant={id === key ? "secondary" : "ghost"} className="w-full justify-start" onClick={() => setId(key)}>
                <Avatar id={key} name={key} className="size-7" />{key}
              </Button>)}
          </div>
          <DialogFooter><Button disabled={!id} type="submit"><Plus />加入图谱</Button></DialogFooter>
        </form>
      </DialogContent>
    </Dialog>
    <AlertDialog open={Boolean(confirm)} onOpenChange={open => { if (!open) ask(undefined) }}>
      <AlertDialogContent>
        <AlertDialogHeader><AlertDialogTitle>{confirm?.title}</AlertDialogTitle>
          <AlertDialogDescription>请确认是否继续此操作。</AlertDialogDescription></AlertDialogHeader>
        <AlertDialogFooter><AlertDialogCancel>取消</AlertDialogCancel><AlertDialogAction onClick={confirm?.action}>确认</AlertDialogAction></AlertDialogFooter>
      </AlertDialogContent>
    </AlertDialog>
  </Portraits.Provider>
}
