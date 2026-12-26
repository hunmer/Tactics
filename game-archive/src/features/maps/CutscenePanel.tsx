// CutscenePanel.tsx — 地图「剧场」面板：一张地图挂多个剧场（演员走位 + 面对面对话 + 镜头）。
// 数据即地图文档顶层 cutscenes（schema 见 shared/cutscene.mjs，与 Godot cutscene_script.gd
// 同一契约）。v0：元数据用表单，cast/steps 用 JSON 文本框 + 即时校验；辅助插入选中格、
// captions 台词行；「在 Godot 测试」直接用当前编辑快照启动场景测试并播放该剧场。
import { useEffect, useMemo, useRef, useState } from "react"
import { Button } from "@/components/ui/button"
import { Input } from "@/components/ui/input"
import { Textarea } from "@/components/ui/textarea"
import {
  CUTSCENE_TRIGGERS,
  CUTSCENE_WEATHERS,
  cutsceneProblem,
  cutscenesProblem,
  cutsceneTemplate,
  missingCutsceneActors,
  type Cutscene,
} from "../../../shared/cutscene.mjs"
import { getStory, getStoryChapterSource, type StoryChapter, type StoryChapterSource } from "../story/api"
import type { BattlefieldDocument } from "./shared"
import type { ApplyEdit } from "./useMapEditor"

const TRIGGER_LABELS: Record<string, string> = { manual: "手动（测试 / 后续事件触发）", on_enter: "首次进入场景时", story: "章回流程播到所选幕时" }
const TRIGGER_BADGES: Record<string, string> = { manual: "手动", on_enter: "进入时", story: "章回" }
const OP_HELP = [
  ["cinematic", "{ on }", "黑边与隐藏界面"],
  ["camera", "{ focus, seconds? }", "镜头移到演员或 [x, y]"],
  ["follow", "{ actor | null }", "镜头跟随演员 / 停止"],
  ["move", "{ actor, to, async?, run? }", "走到 [x, y] 或演员身旁"],
  ["face", "{ actor, to }", "转向演员或格子"],
  ["say", "{ line | text, actor?, style? }", "气泡 bubble / 对话框 box"],
  ["wait", "{ seconds }", "停顿"],
  ["join", "{}", "等待 async 走位"],
  ["place", "{ actor, to | null }", "直接落位 / 退场"],
  ["weather", "{ mode, level? }", `${CUTSCENE_WEATHERS.join(" / ")}，迷雾和沙尘暴可设 1–5 级，默认 3 级`],
] as const

interface CutscenePanelProps {
  projectId: string
  document: BattlefieldDocument
  applyEdit: ApplyEdit
  selectedCell: { x: number; y: number } | null
  isScene: boolean
  previewing: boolean
  onPreview: (cutsceneId: string) => void
}

function cutscenesOf(document: BattlefieldDocument): Cutscene[] {
  const list = (document as { cutscenes?: unknown }).cutscenes
  return Array.isArray(list) ? (list as Cutscene[]) : []
}

function withCutscenes(document: BattlefieldDocument, list: Cutscene[]): BattlefieldDocument {
  const { cutscenes: _old, ...rest } = document as { cutscenes?: unknown }
  return (list.length ? { ...rest, cutscenes: list } : rest) as BattlefieldDocument
}

function bodyText(cutscene: Cutscene | undefined): string {
  if (!cutscene) return ""
  return JSON.stringify({ cast: cutscene.cast ?? {}, steps: cutscene.steps }, null, 2)
    // 每个步骤压成一行，长剧场更易读。
    .replace(/\{\n\s+"op"[^{}]*?\n\s+\}/g, (block) => block.replace(/\n\s*/g, " ").replace("{ ", "{").replace(" }", "}"))
}

/** 文本框内容 + 元数据 → 待应用剧场；JSON 或 schema 有误时返回 { error }。 */
function parseBody(base: Cutscene, text: string): { cutscene: Cutscene } | { error: string } {
  let raw: unknown
  try {
    raw = JSON.parse(text)
  } catch (error) {
    return { error: `JSON 无法解析：${error instanceof Error ? error.message : String(error)}` }
  }
  if (raw === null || typeof raw !== "object" || Array.isArray(raw)) return { error: "需要 { cast, steps } 对象" }
  const { cast, steps, ...extra } = raw as { cast?: Record<string, string>; steps?: unknown }
  if (Object.keys(extra).length) return { error: `只允许 cast 与 steps，多出：${Object.keys(extra).join(", ")}` }
  const next: Cutscene = { ...base, steps: steps as Cutscene["steps"] }
  if (cast && Object.keys(cast).length) next.cast = cast
  else delete next.cast
  const problem = cutsceneProblem(next)
  return problem ? { error: `${problem.path || "剧场"}：${problem.message}` } : { cutscene: next }
}

export function CutscenePanel({ projectId, document, applyEdit, selectedCell, isScene, previewing, onPreview }: CutscenePanelProps) {
  const cutscenes = cutscenesOf(document)
  const [selectedId, setSelectedId] = useState<string | null>(cutscenes[0]?.id ?? null)
  const selected = cutscenes.find((cutscene) => cutscene.id === selectedId) ?? cutscenes[0]
  const [text, setText] = useState(() => bodyText(selected))
  const [chapters, setChapters] = useState<StoryChapter[]>([])
  const [source, setSource] = useState<StoryChapterSource | null>(null)
  const textarea = useRef<HTMLTextAreaElement>(null)
  const [editError, setEditError] = useState("")

  // 切换剧场或外部改动（撤销/重做）时重置文本框。
  const savedBody = bodyText(selected)
  useEffect(() => setText(savedBody), [savedBody])

  useEffect(() => {
    let alive = true
    getStory(projectId).then((story) => alive && setChapters(story.source.chapters)).catch(() => alive && setChapters([]))
    return () => { alive = false }
  }, [projectId])

  const chapterId = selected?.captions?.chapter ?? ""
  useEffect(() => {
    let alive = true
    setSource(null)
    if (chapterId) {
      getStoryChapterSource(projectId, chapterId).then(({ chapter }) => alive && setSource(chapter)).catch(() => alive && setSource(null))
    }
    return () => { alive = false }
  }, [projectId, chapterId])

  const parsed = useMemo(() => (selected ? parseBody(selected, text) : null), [selected, text])
  const pending = selected !== undefined && text !== savedBody
  const missing = selected ? missingCutsceneActors("cutscene" in (parsed ?? {}) ? (parsed as { cutscene: Cutscene }).cutscene : selected, document) : []
  const lines = source?.scenes.find((scene) => scene.id === selected?.captions?.scene)?.lines ?? []

  // 编辑器 applyEdit 只拦截地形错误：剧场列表先按 schema 整体校验（含 id 重复），不合法不写入。
  function commit(label: string, list: Cutscene[], nextId: string | null): void {
    const problem = cutscenesProblem(list)
    if (problem) {
      setEditError(`${label}未生效：${problem.message}（${problem.path}）`)
      return
    }
    setEditError("")
    if (applyEdit(label, (doc) => withCutscenes(doc, list))) setSelectedId(nextId)
  }

  function replace(label: string, next: Cutscene) {
    commit(label, cutscenes.map((cutscene) => (cutscene.id === selected?.id ? next : cutscene)), next.id)
  }

  function create() {
    let index = cutscenes.length + 1
    while (cutscenes.some((cutscene) => cutscene.id === `cutscene_${index}`)) index++
    const next = cutsceneTemplate(`cutscene_${index}`, document)
    commit("新建剧场", [...cutscenes, next], next.id)
  }

  function remove() {
    if (!selected) return
    const list = cutscenes.filter((cutscene) => cutscene.id !== selected.id)
    commit("删除剧场", list, list[0]?.id ?? null)
  }

  function insert(snippet: string) {
    const element = textarea.current
    const start = element?.selectionStart ?? text.length
    const end = element?.selectionEnd ?? text.length
    setText(text.slice(0, start) + snippet + text.slice(end))
    requestAnimationFrame(() => {
      element?.focus()
      element?.setSelectionRange(start + snippet.length, start + snippet.length)
    })
  }

  function setMeta(patch: Partial<Cutscene>) {
    if (!selected) return
    const next = { ...selected, ...patch }
    if (patch.captions === undefined && "captions" in patch) delete next.captions
    replace("修改剧场", next)
  }

  return (
    <section aria-labelledby="cutscene-heading" className="grid gap-3 text-sm">
      <div className="flex items-center justify-between gap-2">
        <h3 id="cutscene-heading" className="font-semibold">剧场</h3>
        <Button type="button" size="sm" variant="outline" onClick={create}>新建剧场</Button>
      </div>
      {!isScene && (
        <p className="rounded-md border bg-accent/40 p-2 text-xs">剧场目前只在场景地图（自由移动）上播放与测试；战斗地图可先编写。</p>
      )}
      {cutscenes.length === 0 ? (
        <p className="text-xs text-muted-foreground">本图还没有剧场。剧场让地图上的角色走位、面对面对话、镜头跟随，台词可直接引用故事章节。</p>
      ) : (
        <>
          <div role="listbox" aria-label="剧场列表" className="grid gap-1">
            {cutscenes.map((cutscene) => (
              <button
                key={cutscene.id}
                type="button"
                role="option"
                aria-selected={cutscene.id === selected?.id}
                className="flex items-center justify-between rounded-md border px-2 py-1 text-left aria-selected:border-primary aria-selected:bg-accent"
                onClick={() => setSelectedId(cutscene.id)}
              >
                <span className="truncate">{cutscene.title || cutscene.id}</span>
                <span className="shrink-0 text-xs text-muted-foreground">
                  {cutscene.steps.length} 步 · {TRIGGER_BADGES[cutscene.trigger ?? "manual"]}
                </span>
              </button>
            ))}
          </div>

          {selected && (
            <div className="grid gap-2 rounded-lg border bg-card p-3">
              <label className="grid gap-1">
                <span className="text-xs text-muted-foreground">id（Godot 测试与触发用，图内唯一）</span>
                <Input key={`id-${selected.id}`} defaultValue={selected.id} aria-label="剧场 id"
                  onBlur={(event) => event.target.value !== selected.id && setMeta({ id: event.target.value.trim() })} />
              </label>
              <label className="grid gap-1">
                <span className="text-xs text-muted-foreground">标题</span>
                <Input key={`title-${selected.id}`} defaultValue={selected.title ?? ""} aria-label="剧场标题"
                  onBlur={(event) => event.target.value !== (selected.title ?? "") && setMeta({ title: event.target.value })} />
              </label>
              <label className="grid gap-1">
                <span className="text-xs text-muted-foreground">触发</span>
                <select className="rounded-md border bg-background px-2 py-1" aria-label="触发方式"
                  value={selected.trigger ?? "manual"} onChange={(event) => setMeta({ trigger: event.target.value as Cutscene["trigger"] })}>
                  {CUTSCENE_TRIGGERS.map((trigger) => <option key={trigger} value={trigger}>{TRIGGER_LABELS[trigger]}</option>)}
                </select>
              </label>
              <div className="grid grid-cols-2 gap-2">
                <label className="grid gap-1">
                  <span className="text-xs text-muted-foreground">台词章节</span>
                  <select className="rounded-md border bg-background px-2 py-1" aria-label="台词章节" value={chapterId}
                    onChange={(event) => {
                      const chapter = chapters.find((entry) => entry.id === event.target.value)
                      setMeta({ captions: chapter ? { chapter: chapter.id, scene: chapter.scenes[0]?.id ?? "" } : undefined })
                    }}>
                    <option value="">（不引用）</option>
                    {chapters.map((chapter) => <option key={chapter.id} value={chapter.id}>{chapter.title ?? chapter.id}</option>)}
                    {chapterId && !chapters.some((chapter) => chapter.id === chapterId) && <option value={chapterId}>{chapterId}</option>}
                  </select>
                </label>
                <label className="grid gap-1">
                  <span className="text-xs text-muted-foreground">幕</span>
                  <select className="rounded-md border bg-background px-2 py-1" aria-label="台词幕" disabled={!chapterId}
                    value={selected.captions?.scene ?? ""}
                    onChange={(event) => setMeta({ captions: { chapter: chapterId, scene: event.target.value } })}>
                    {(chapters.find((chapter) => chapter.id === chapterId)?.scenes ?? []).map((scene) => (
                      <option key={scene.id} value={scene.id}>{scene.title ?? scene.id}（{scene.lineCount} 行）</option>
                    ))}
                    {selected.captions?.scene && !chapters.some((chapter) => chapter.scenes.some((scene) => scene.id === selected.captions?.scene)) && (
                      <option value={selected.captions.scene}>{selected.captions.scene}</option>
                    )}
                  </select>
                </label>
              </div>

              <label className="grid gap-1">
                <span className="text-xs text-muted-foreground">
                  cast（角色键 → <code>@leader</code> / 单位 asset_id / 名字，重复用 <code>#n</code>）与 steps
                </span>
                <Textarea ref={textarea} value={text} spellCheck={false} aria-label="剧场步骤 JSON"
                  aria-invalid={"error" in (parsed ?? {})}
                  className="min-h-64 font-mono text-xs" onChange={(event) => setText(event.target.value)} />
              </label>
              {parsed && "error" in parsed && <p role="alert" className="text-xs text-destructive">{parsed.error}</p>}
              {editError && <p role="alert" className="text-xs text-destructive">{editError}</p>}
              {missing.length > 0 && (
                <p className="text-xs text-amber-600 dark:text-amber-400">
                  地图上找不到演员：{missing.join("、")}（播放时会跳过相关步骤）
                </p>
              )}
              <div className="flex flex-wrap gap-2">
                <Button type="button" size="sm" disabled={!pending || !parsed || "error" in parsed}
                  onClick={() => parsed && "cutscene" in parsed && replace("编辑剧场步骤", parsed.cutscene)}>
                  应用
                </Button>
                <Button type="button" size="sm" variant="outline" disabled={!pending} onClick={() => setText(savedBody)}>还原</Button>
                <Button type="button" size="sm" variant="outline" disabled={!selectedCell}
                  title={selectedCell ? undefined : "先在地图上点选一个格子"}
                  onClick={() => selectedCell && insert(`[${selectedCell.x}, ${selectedCell.y}]`)}>
                  插入选中格{selectedCell ? ` [${selectedCell.x}, ${selectedCell.y}]` : ""}
                </Button>
                <Button type="button" size="sm" variant="secondary" disabled={!isScene || pending || previewing}
                  title={pending ? "先应用改动" : undefined} onClick={() => onPreview(selected.id)}>
                  在 Godot 测试
                </Button>
                <Button type="button" size="sm" variant="ghost" className="ml-auto text-destructive" onClick={remove}>删除</Button>
              </div>

              {lines.length > 0 && (
                <details className="rounded-md border p-2">
                  <summary className="cursor-pointer text-xs font-medium">台词参考（点击插入 say 步骤）</summary>
                  <ol className="mt-2 grid max-h-56 gap-1 overflow-y-auto">
                    {lines.map((line, index) => (
                      <li key={index}>
                        <button type="button" className="w-full rounded px-1 text-left text-xs hover:bg-accent"
                          onClick={() => insert(`{"op": "say", "line": ${index}},\n`)}>
                          <span className="font-mono text-muted-foreground">{index}</span>{" "}
                          <span className="font-medium">{source?.speakers?.[line.speaker ?? ""]?.name || line.speaker}</span>：
                          {(line.text ?? "").slice(0, 48)}
                        </button>
                      </li>
                    ))}
                  </ol>
                </details>
              )}
            </div>
          )}
        </>
      )}
      <details className="rounded-md border p-2 text-xs">
        <summary className="cursor-pointer font-medium">步骤速查</summary>
        <ul className="mt-2 grid gap-1">
          {OP_HELP.map(([op, fields, note]) => (
            <li key={op}><code className="font-mono">{op}</code> <code className="font-mono text-muted-foreground">{fields}</code> — {note}</li>
          ))}
        </ul>
        <p className="mt-2 text-muted-foreground">演员：cast 键，或直接写单位引用；<code>@leader</code> 为场景主角。Esc 跳过、点击推进。</p>
      </details>
    </section>
  )
}
