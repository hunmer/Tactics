import { readFileSync, statSync } from "node:fs"
import { join } from "node:path"
import { readStoryChapters, storySceneIndex } from "../shared/storyGraph.mjs"
import { isUUID } from "./content_publish_core.mjs"
import { resolveProjectVideo } from "./resource-tree.mjs"
import { readStoryEnvelope, storyPath } from "./story.mjs"

const playable = node => node.kind === "scene" || node.kind === "video"

function hasMap(mapsRoot, projectId, id) {
  if (!isUUID(id)) return false
  // mapPath 会自动恢复 .bak，诊断只检查现有新版目录和旧版单文件。
  const dir = join(mapsRoot, projectId, "maps", id)
  return [join(dir, "info.json"), dir + ".json"].some(path => statSync(path, { throwIfNoEntry: false })?.isFile())
}

function checkEdge(edge, index, label, problems) {
  const path = `${label} · ${edge.id} · ${edge.from} → ${edge.to}`
  if (!index.has(edge.from) || !index.has(edge.to)) problems.push(`${path} · 连线端点不存在`)
  else if (edge.from === edge.to) problems.push(`${path} · 连线指向自身`)
  else return true
  return false
}

// 与 StoryFlowPreviewData 一样，穿过章节、地图节点寻找下一幕。没有任何可播放连线时按添加顺序播。
function playbackRoutes(flow, nodes, problems) {
  const outgoing = new Map()
  for (const edge of flow.edges ?? []) {
    if (!checkEdge(edge, nodes, flow.id, problems)) continue
    if (!outgoing.has(edge.from)) outgoing.set(edge.from, [])
    outgoing.get(edge.from).push(edge.to)
  }
  const routes = new Map()
  const ordered = flow.nodes.filter(playable)
  for (const node of ordered) {
    const next = new Set()
    const pending = new Set(outgoing.get(node.id))
    for (const id of pending) {
      if (playable(nodes.get(id))) next.add(id)
      else for (const to of outgoing.get(id) ?? []) pending.add(to)
    }
    if (next.size) routes.set(node.id, next)
  }
  if (!routes.size) {
    for (let i = 1; i < ordered.length; i++) routes.set(ordered[i - 1].id, new Set([ordered[i].id]))
  }
  return routes
}

export function debugBranches(projectId, { mapsRoot, resourcesRoot }) {
  if (!isUUID(projectId)) throw Object.assign(new Error("档案 ID 无效。"), { status: 400 })
  const doc = readStoryEnvelope(storyPath(mapsRoot, projectId))?.document ?? {}
  const flows = doc.flows ?? []
  const root = join(mapsRoot, projectId, "story", "captions")
  const chapters = readStoryChapters(root)
  const scenes = storySceneIndex(chapters)
  const chapterIds = new Set(chapters.map(ch => ch.id))
  const groups = new Map(flows.map(flow => [flow.id, flow]))
  const problems = []
  const paths = []
  // 发布入口与 packOpening 相同。每组只展开一次，分支合流和闭环均保留来路。
  const incoming = new Set(flows.flatMap(flow => (flow.transitions ?? []).map(edge => edge.to)))
  const canStart = flow => flow.nodes.some(n => playable(n) || n.kind === "map") || flow.transitions?.length
  const entry = flows.find(flow => !incoming.has(flow.id) && canStart(flow)) ?? flows.find(canStart)
  const reached = new Map()
  if (!entry) problems.push("未找到播放入口，请先保存含地图、对话或视频的流程。")
  else reached.set(entry.id, entry.id)
  for (const [id, path] of reached) {
    const exits = groups.get(id).transitions ?? []
    if (!exits.length) paths.push("路线 · " + path)
    for (const { to } of exits) {
      if (!groups.has(to)) continue
      const next = `${path} → ${to}`
      if (reached.has(to)) paths.push("汇合或回环 · " + next)
      else reached.set(to, next)
    }
  }

  for (const edge of doc.edges ?? []) checkEdge(edge, scenes, "手绘连线", problems)
  // 全屏对白使用 next_scene，结局另有 ending_id。后者不在画布的精简章节数据中。
  const choices = new Map()
  for (const chapter of chapters) {
    if (!chapter.scenes.some(scene => scene.choices.length)) continue
    const raw = JSON.parse(readFileSync(join(root, chapter.file), "utf8"))
    for (const scene of raw.scenes) {
      if (!Array.isArray(scene?.choices)) continue
      choices.set(scene.id, scene.choices)
      for (const choice of scene.choices) {
        const at = `${chapter.file} · ${scene.id} · ${choice.id}`
        const target = choice.ending_id || choice.next_scene
        const next = choice.effects?.next_chapter
        if (target && !scenes.has(target)) problems.push(`${at} → ${target} · 目标幕不存在`)
        if (next && !chapterIds.has(next)) problems.push(`${at} → ${next} · 目标章节不存在`)
      }
    }
  }

  for (const flow of flows) {
    const label = `${flow.name} (${flow.id})`
    if (entry && !reached.has(flow.id)) problems.push(`${label} · 从入口 ${entry.id} 不可达`)
    const exits = new Set()
    for (const edge of flow.transitions ?? []) {
      if (checkEdge({ ...edge, from: flow.id }, groups, "跨组连线", problems)) exits.add(edge.to)
    }
    const nodes = new Map(flow.nodes.map(node => [node.id, node]))
    const routes = playbackRoutes(flow, nodes, problems)
    for (const { id, kind, refId } of flow.nodes) {
      const at = `${label} · ${id}`
      if (kind === "map" && !hasMap(mapsRoot, projectId, refId)) problems.push(`${at} · 地图不存在 ${refId}`)
      if (kind === "video" && !resolveProjectVideo(resourcesRoot, projectId, refId)) problems.push(`${at} · 视频不可用 ${refId}`)
      if (kind === "chapter" && !chapterIds.has(refId)) problems.push(`${at} · 章节不存在 ${refId}`)
      if (kind !== "scene") continue
      if (!scenes.has(refId)) problems.push(`${at} · 对话幕不存在 ${refId}`)
      const nextNodes = [...(routes.get(id) ?? [])]
      if (nextNodes.length > 1) paths.push(`分支 · ${at} → ${nextNodes.join(" / ")}`)
      for (const choice of choices.get(refId) ?? []) {
        const target = choice.ending_id || choice.next_scene
        const next = choice.effects?.next_chapter
        const via = `${at} · ${choice.id}`
        if (next && chapterIds.has(next) && !exits.has(next)) problems.push(`${via} → ${next} · 缺少跨组出口`)
        if (!target || !scenes.has(target)) continue
        const matches = node => node.kind === "scene" && node.refId === target
        if (!nextNodes.some(to => matches(nodes.get(to))) && ![...exits].some(to => groups.get(to).nodes.some(matches))) {
          problems.push(`${via} → ${target} · 选项未连接到目标幕`)
        }
      }
    }
  }
  return {
    summary: `${reached.size}/${flows.length} 组可达 · ${scenes.size} 幕 · ${problems.length} 项问题`,
    issues: problems.length, details: [...problems, ...paths],
  }
}
