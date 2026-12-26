import { createHash } from "node:crypto"
import { join } from "node:path"
import { isUUID, readJsonFile } from "./content_publish_core.mjs"
import { listLevelEnvelopes } from "./levels.mjs"
import { createLiveSync } from "./live-sync.mjs"
import {
  buildCampaignDocument, collectReleaseDependencies, documentBytes, publishedDocument,
  readCatalog, recommendedCampaignVersion,
} from "./releases.mjs"

function failure(message, status = 422) {
  return Object.assign(new Error(message), { status })
}

function digest(document) {
  return createHash("sha256").update(documentBytes(document)).digest("hex")
}

export function debugDiff(projectId, options) {
  if (!isUUID(projectId)) throw failure("档案 ID 无效。", 400)
  const { mapsRoot, assetsRoot, releasesRoot } = options
  try {
    const live = readJsonFile(join(releasesRoot, projectId, "live", "manifest.json"))
    if (!live) throw failure("未找到 live 快照，请先发布战役并保存有效关卡。", 404)
    if (live.projectId !== projectId || live.version !== "live" || live.kind !== "campaign"
      || !Array.isArray(live.levels) || !Array.isArray(live.files)) throw failure("live 快照清单无效，请重新生成。")
    const catalog = readCatalog(releasesRoot, projectId)
    const version = recommendedCampaignVersion(catalog)
    const record = catalog?.releases?.[version]
    if (!version || !Array.isArray(record?.levels)) throw failure("未找到推荐战役，请先发布战役。", 409)
    const drafts = listLevelEnvelopes(mapsRoot, projectId)
    const selected = new Set(record.levels.map(level => level.levelId))
    if (![...selected].every(isUUID) || drafts.some(d => selected.has(d.id) && !isUUID(d.document?.mapId))) {
      throw failure("推荐战役的关卡或地图 ID 无效。")
    }
    const { entries, documents, skipped, story } = createLiveSync(options).prepareCampaignLevels(projectId, record)
    const dependencies = collectReleaseDependencies(assetsRoot, projectId, documents)
    const remaining = new Map(live.levels.map(level => [level.levelId, level]))
    const files = new Map(live.files.map(file => [file.path, file.sha256]))
    const changes = []
    const notes = []
    if (version !== live.record?.sourceVersion) changes.push(`推荐战役版本已变更，live 为 ${live.record?.sourceVersion ?? "未知"}，当前为 ${version}`)
    if (dependencies.error) changes.push(`无法对比正文 · ${dependencies.error}`)
    for (const { levelId, message } of skipped) {
      const old = remaining.get(levelId)
      changes.push((old ? `live 仍含《${old.name}》` : "未能合成") + " · " + message)
      remaining.delete(levelId)
    }
    for (const [index, entry] of entries.entries()) {
      const title = `${entry.story ? "剧情舞台" : "关卡"}《${entry.name}》`
      const old = remaining.get(entry.levelId)
      if (!old) {
        changes.push(`草稿新增 · ${title}`)
        continue
      }
      remaining.delete(entry.levelId)
      const delta = []
      if (old.name !== entry.name) delta.push(`原名《${old.name}》`)
      if (!entry.story && old.levelRevision !== entry.levelRevision) delta.push(`关卡修订 ${old.levelRevision} → ${entry.levelRevision}`)
      if (old.mapId !== entry.mapId) delta.push(`地图绑定 ${old.mapId} → ${entry.mapId}`)
      if (old.mapRevision !== entry.mapRevision) delta.push(`地图修订 ${old.mapRevision} → ${entry.mapRevision}`)
      if (old.campaignId !== entry.campaignId) delta.push("战役标识变化")
      if (dependencies.assets && files.get(old.path) !== digest(publishedDocument(documents[index], dependencies.assets))) delta.push("正文变化")
      if (delta.length) changes.push(`${title} · ${delta.join("、")}`)
      else notes.push(`${title} · ${dependencies.assets ? "一致" : "修订一致，正文未对比"}`)
    }
    for (const old of remaining.values()) {
      changes.push(`已移出当前战役 · ${old.mapId === old.levelId ? "剧情舞台" : "关卡"}《${old.name}》仍在 live`)
    }
    // 奖励与出场顺序只记在战役入口，逐关正文相同也可能需要同步。
    if (!changes.length && story) {
      const campaign = { ...buildCampaignDocument(entries), opening: story.opening, worldMap: story.worldMap, supports: story.supports }
      if (files.get("campaign/campaign.json") !== digest(campaign)) changes.push("战役入口变化，请核对关卡顺序、奖励与剧情。")
    }
    const outside = drafts.filter(level => !selected.has(level.id))
    return {
      summary: `live 共 ${live.levels.length} 项 · ${changes.length} 项差异 · ${outside.length} 项范围外草稿`,
      details: [...changes, ...notes, ...outside.map(d => `未纳入推荐战役 · ${d.document?.name || d.name || d.id}`)],
      issues: changes.length,
    }
  } catch (error) {
    if (error.status) throw error
    throw failure("无法读取战役清单或合成草稿，请检查关卡、地图和剧情数据。")
  }
}
