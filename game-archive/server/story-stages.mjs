// story-stages.mjs — 章回舞台：地图上 trigger=story 的剧场绑定一幕 captions，剧情播到该幕时
// 在这张地图上演出。发布和实时同步自动把用到的地图附在关卡之后，无需另建关卡。
import { readdirSync } from "node:fs"
import { join } from "node:path"
import { BattlefieldError, inspectBattlefield } from "../shared/battlefield.mjs"
import { compileLevel } from "./levels.mjs"
import { mapPath, readMapEnvelope } from "./map-storage.mjs"

/** 幕 id → { mapId, cutscene, envelope }。多张地图绑定同一幕时取地图 id 靠前的一个。 */
export function findStoryStages(mapsRoot, projectId, chapters) {
  const wanted = new Set(chapters.flatMap(({ scenes }) => scenes.map(({ id }) => id)))
  const stages = new Map()
  let names = []
  try {
    names = wanted.size ? readdirSync(join(mapsRoot, projectId, "maps")) : []
  } catch (error) {
    if (error.code !== "ENOENT") throw error
  }
  // 旧草稿是单个 .json，新草稿是目录。保存中的临时目录和备份都带后缀，不参与匹配。
  const ids = new Set(names.map((name) => name.replace(/\.json$/, "")).filter((name) => !name.includes(".")))
  for (const mapId of [...ids].sort()) {
    const path = mapPath(mapsRoot, projectId, mapId)
    const cutscenes = readMapEnvelope(path, true)?.document?.cutscenes
    if (!Array.isArray(cutscenes)) continue
    const bound = cutscenes.filter(({ trigger, captions }) => trigger === "story" && wanted.has(captions?.scene) && !stages.has(captions.scene))
    if (!bound.length) continue
    const envelope = readMapEnvelope(path)
    for (const { id, captions } of bound) {
      if (!stages.has(captions.scene)) stages.set(captions.scene, { mapId, cutscene: id, envelope })
    }
  }
  return stages
}

/**
 * 把舞台地图追加到发布条目（entries 与 documents 同序），并在 opening.stages 登记
 * 幕 id → { level, cutscene }。已作为场景发布的地图直接复用。
 * 返回无法使用的舞台 [{ mapId, name, error, path }]，由调用方决定拒绝或跳过。
 */
export function addStoryStages(mapsRoot, projectId, opening, entries, documents) {
  const failures = []
  if (!opening) return failures
  const stages = {}
  // 保留战场与章节的对应关系。按需下载时，播放战前对白不需要先打开整张战场。
  const battleActs = {}
  entries.forEach(({ mapId, mapType }, index) => {
    if (!mapId || mapType === "scene") return
    const refs = (documents[index]?.cutscenes ?? []).map(item => item.captions?.scene).filter(Boolean)
    if (refs.length) battleActs[mapId] = refs
  })
  if (Object.keys(battleActs).length) opening.battleActs = battleActs
  const levels = new Map(entries.filter((entry) => entry.mapType === "scene").map((entry) => [entry.mapId, entry]))
  for (const [scene, { mapId, cutscene, envelope }] of findStoryStages(mapsRoot, projectId, opening.chapters)) {
    if (!levels.has(mapId)) {
      const name = envelope.name || envelope.document.name || "剧情舞台"
      let document
      try {
        document = compileLevel(envelope.document, { mapType: "scene" })
        inspectBattlefield(document)
      } catch (error) {
        if (!(error instanceof BattlefieldError)) throw error
        failures.push({ mapId, name, error: error.message, path: error.path })
        continue
      }
      const entry = { levelId: mapId, levelRevision: envelope.revision, name, mapType: "scene", story: true, mapId, mapRevision: envelope.revision }
      entries.push(entry)
      documents.push(document)
      levels.set(mapId, entry)
    }
    const entry = levels.get(mapId)
    stages[scene] = { level: entry.campaignId ?? entry.levelId, cutscene }
  }
  if (Object.keys(stages).length) opening.stages = stages
  return failures
}
