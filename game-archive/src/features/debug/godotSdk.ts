import { getAsset, previewAssetInGodot, requestJson } from "../assets/api"
import { getWorldMap, previewWorldMapInGodot } from "../assets/worldMapApi"
import { getMap, previewMapInGodot } from "../maps/api"
import type { BattlefieldDocument } from "../maps/shared"
import { difficulties, difficultyView, type Difficulty } from "../maps/unitDifficulty"
import { getStory, playStoryFlow } from "../story/api"

interface Catalog {
  maps: {
    id: string
    name: string
    revision: number
    formations: Difficulty[]
    walk: boolean
    cutscenes: { id: string; title?: string }[]
  }[]
  assets: { id: string; name: string; kind: "effect" | "stage" }[]
  live: boolean
}

export type DebugTarget = { key: string; label: string } & (
  | { kind: "battle" | "walk" | "cutscene"; mapId: string; revision: number; difficulty?: Difficulty; cutscene?: string }
  | { kind: "flow" | "scene" | "video"; flowId: string; revision: number; nodeId?: string }
  | { kind: "world"; image: string; pointsVersion?: string; startIndex?: number }
  | { kind: "effect" | "stage"; assetId: string }
  | { kind: "live" }
)
export type DebugList = { targets: DebugTarget[]; issues: string[] }
export type LiveReport = { version: "live"; levelCount: number }

function catalogTargets(catalog: Catalog) {
  const targets: DebugTarget[] = []
  for (const { id: mapId, revision, name, formations, walk, cutscenes } of catalog.maps) {
    for (const difficulty of formations) {
      const label = formations.length === 1 && difficulty === "veteran" ? name : `${name} · ${difficulties[difficulty]}阵容`
      targets.push({ kind: "battle", key: `battle:${mapId}:${difficulty}`, label, mapId, revision, difficulty })
    }
    if (walk) targets.push({ kind: "walk", key: `walk:${mapId}`, label: name, mapId, revision })
    for (const { id, title } of cutscenes) {
      targets.push({ kind: "cutscene", key: `cutscene:${mapId}:${id}`, label: `${name} · ${title || id}`, mapId, revision, cutscene: id })
    }
  }
  for (const { kind, id, name } of catalog.assets) {
    targets.push({ kind, key: `${kind}:${id}`, label: name || id, assetId: id })
  }
  if (catalog.live) targets.push({ kind: "live", key: "live", label: "本机 live 快照" })
  return targets
}

async function storyTargets(projectId: string) {
  const { document, source, revision } = await getStory(projectId)
  const titles = new Map(source.chapters.flatMap(ch => ch.scenes.map(scene => [scene.id, scene.title] as const)))
  const targets: DebugTarget[] = []
  for (const { id: flowId, name, nodes } of document.flows) {
    if (!nodes.some(node => node.kind === "scene" || node.kind === "video")) continue
    targets.push({ kind: "flow", key: `flow:${flowId}`, label: name, flowId, revision })
    for (const { id: nodeId, kind, refId } of nodes) {
      if (kind !== "scene" && kind !== "video") continue
      const title = kind === "scene" ? titles.get(refId) : refId.split("/").pop()
      targets.push({ kind, key: JSON.stringify([flowId, nodeId]), label: `${name} · ${title || refId}`, flowId, nodeId, revision })
    }
  }
  return targets
}

async function worldTargets(projectId: string): Promise<DebugTarget[]> {
  const { image, points, pointsVersion } = await getWorldMap(projectId)
  if (!image) return []
  const world = { kind: "world" as const, image, pointsVersion }
  return [
    { ...world, key: "world", label: "全图预览" },
    ...points.map(({ key, text, flowId, x, y }, i) => ({
      ...world, key: JSON.stringify(["world", key ?? [i, flowId, x, y]]), label: text || `标注 ${i + 1}`, startIndex: i,
    })),
  ]
}

/** 绑定当前档案。演示复用编辑器的预览协议，只有 SDK 校验会返回测试报告。 */
export function createGodotDebugSdk(projectId: string) {
  const path = `/api/v1/projects/${encodeURIComponent(projectId)}/debug`
  async function list(): Promise<DebugList> {
    const [catalog, story, world] = await Promise.allSettled([
      requestJson<Catalog>(`${path}/catalog`), storyTargets(projectId), worldTargets(projectId),
    ])
    if (catalog.status === "rejected") throw catalog.reason
    const targets = catalogTargets(catalog.value)
    const issues: string[] = []
    for (const [name, result] of [["剧情", story], ["世界地图", world]] as const) {
      if (result.status === "fulfilled") targets.push(...result.value)
      else issues.push(`${name}读取失败，${result.reason.message}`)
    }
    return { targets, issues }
  }

  async function run(target: DebugTarget, signal?: AbortSignal): Promise<void | LiveReport> {
    signal?.throwIfAborted()
    switch (target.kind) {
      case "battle":
      case "walk":
      case "cutscene": {
        const map = await getMap(projectId, target.mapId, signal)
        signal?.throwIfAborted()
        if (map.revision !== target.revision) throw new Error("地图已更新，请刷新目标后重试。")
        const draft = difficultyView(map.document as BattlefieldDocument, target.difficulty ?? "veteran")
        return previewMapInGodot(projectId, map.id, draft, target.kind === "battle" ? undefined : "scene", target.cutscene)
      }
      case "flow":
      case "scene":
      case "video":
        return playStoryFlow(projectId, target.revision, target.flowId, target.nodeId)
      case "world": {
        const world = await getWorldMap(projectId)
        signal?.throwIfAborted()
        if (world.image !== target.image || world.pointsVersion !== target.pointsVersion) {
          throw new Error("世界地图已更新，请刷新目标后重试。")
        }
        const points = world.points.map(p => ({ ...p, key: p.key ?? crypto.randomUUID() }))
        return previewWorldMapInGodot(projectId, points, target.startIndex === undefined ? undefined : points[target.startIndex].key)
      }
      case "effect":
      case "stage": {
        const asset = await getAsset(projectId, target.assetId)
        signal?.throwIfAborted()
        if (asset.kind !== target.kind) throw new Error("素材类型已变化，请刷新目标后重试。")
        return previewAssetInGodot(projectId, target.assetId, asset)
      }
      case "live": {
        const report = await requestJson<LiveReport>(`${path}/check`, {
          method: "POST", headers: { "Content-Type": "application/json" }, body: "{}", signal,
        })
        if (report?.version !== "live" || !Number.isSafeInteger(report.levelCount) || report.levelCount < 1) {
          throw new Error("未收到有效的 live 校验报告。")
        }
        return report
      }
    }
  }
  return { list, run }
}
