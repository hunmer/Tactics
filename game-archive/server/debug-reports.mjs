import { readFileSync, statSync } from "node:fs"
import { join } from "node:path"
import { portalsProblem } from "../shared/portal.mjs"
import { landingMap } from "../shared/portalLanding.mjs"
import { readStoryChapters } from "../shared/storyGraph.mjs"
import { sourceEntries, sourcePath } from "./asset-files.mjs"
import { collectReferenceErrors, PURE_DESCRIPTOR_KINDS, readLibrary } from "./assets.mjs"
import { debugBranches } from "./debug-branches.mjs"
import { debugDiff } from "./debug-diff.mjs"
import { compileLevel, listLevelEnvelopes } from "./levels.mjs"
import { mapPath, readMapEnvelope } from "./map-storage.mjs"
import { listMapEnvelopes } from "./maps.mjs"

function debugPortals(projectId, { mapsRoot, assetsRoot }) {
  const maps = listMapEnvelopes(mapsRoot, projectId)
  const levels = listLevelEnvelopes(mapsRoot, projectId)
  const buildings = readLibrary(assetsRoot, projectId).assets.filter(a => a.kind === "building")
    .map(({ id, name, render }) => ({ id, name, footprint: render?.footprint }))
  const details = []
  const routes = []
  const destinations = new Map()
  const grids = new Map()
  for (const map of maps) {
    const key = map.document.id
    destinations.set(key, destinations.has(key) ? null : map)
  }
  // 只加载有出入口或被引用的地图，按场景试玩的规则应用关卡覆盖。
  function grid(map) {
    if (!grids.has(map.id)) {
      const level = levels.find(entry => entry.document.mapId === map.id)
      const doc = readMapEnvelope(mapPath(mapsRoot, projectId, map.id)).document
      const scene = compileLevel(doc, { ...level?.document, mapType: "scene" })
      const cells = landingMap({ ...scene, portals: undefined }, buildings)
      grids.set(map.id, cells)
      if (!cells.spawn) details.push(`${map.name} · 缺少我方出生点`)
    }
    return grids.get(map.id)
  }
  let count = 0
  for (const map of maps) {
    const { portals, id } = map.document
    if (portals === undefined || (Array.isArray(portals) && !portals.length)) continue
    const source = grid(map)
    const problem = portalsProblem(portals, source.width, source.height)
    if (problem) details.push(`${map.name} · ${problem.path} · ${problem.message}`)
    if (!Array.isArray(portals)) continue
    for (const [index, door] of portals.entries()) {
      count++
      const invalid = portalsProblem([door], source.width, source.height)
      if (invalid) {
        const field = invalid.path.replace("portals[0]", `portals[${index}]`)
        if (problem?.path !== field) details.push(`${map.name} · ${field} · ${invalid.message}`)
        continue
      }
      const { label, x, y, to } = door
      const path = `${map.name} · ${label} (${x}, ${y}) → ${to.map} (${to.x}, ${to.y})`
      const dest = destinations.get(to.map)
      if (!dest) {
        details.push(`${path} · 目标地图${dest === null ? " ID 重复" : "不存在"}`)
        continue
      }
      const landing = grid(dest)
      const reason = landing.reason(to)
      const back = Array.isArray(dest.document.portals) && dest.document.portals.some(p => p?.to?.map === id)
      if (reason) details.push(`${path} · 落点不可用（${reason}）`)
      if (!back) details.push(`${path} · 缺少返回 ${id} 的出入口`)
      if (!reason && back && source.spawn && landing.spawn && !problem?.path.startsWith(`portals[${index}]`)) routes.push(path)
    }
  }
  return {
    summary: `${grids.size} 张关联地图 · ${count} 个出入口 · ${details.length} 项问题`,
    issues: details.length, details: [...details, ...routes.map(path => "通过 · " + path)],
  }
}

function debugMedia(projectId, { mapsRoot, assetsRoot }) {
  const { assets } = readLibrary(assetsRoot, projectId)
  const byId = new Map(assets.map(asset => [asset.id, asset]))
  const details = []
  let files = 0
  function checkId(location, id, kind) {
    if (id && byId.get(id)?.kind !== kind) details.push(`${location} · 找不到 ${kind} 素材「${id}」`)
  }
  function hasFile(entry) {
    files++
    const path = sourcePath(assetsRoot, projectId, entry)
    const info = path && statSync(path, { throwIfNoEntry: false })
    return info?.isFile() && info.size > 0
  }
  for (const asset of assets) {
    const label = `${asset.name} (${asset.id})`
    if (asset.kind === "skill") checkId(label + " · effectId", asset.effectId, "effect")
    if (asset.kind === "effect" && asset.effect) {
      if (!asset.effect.pngBase64) details.push(label + " · 缺少特效图集")
      if (asset.effect.audio && !asset.effect.audio.base64) details.push(label + " · 缺少特效音频")
    }
    for (const key of Object.keys(asset.stage?.textures ?? {})) {
      if (!asset.texture_files?.[key]) details.push(`${label} · 缺少舞台贴图 ${key}`)
    }
    for (const [slot, entry] of sourceEntries(asset)) {
      if (slot === "main" && (PURE_DESCRIPTOR_KINDS.includes(asset.kind) || asset.kind === "text")) continue
      if (!hasFile(entry)) {
        const type = asset.kind === "bgm" || slot.startsWith("voice/") ? "音频" : "贴图"
        details.push(`${label} · ${slot} · 缺少${type}（${entry.source_file || "未绑定文件"}）`)
      }
    }
  }
  function checkDocument(label, document) {
    for (const { path, message } of collectReferenceErrors(document, byId)) details.push(`${label} · ${path} · ${message}`)
    checkId(label + " · backdrop", document.backdrop, "stage")
    checkId(label + " · bgm", document.bgm, "bgm")
  }
  // 地图列表会略去 blocks.json 中的贴图覆盖，检查时必须读完整草稿。
  const maps = listMapEnvelopes(mapsRoot, projectId)
  for (const map of maps) {
    checkDocument("地图 " + map.name, readMapEnvelope(mapPath(mapsRoot, projectId, map.id)).document)
  }
  const levels = listLevelEnvelopes(mapsRoot, projectId)
  for (const { name, document } of levels) checkDocument("关卡 " + name, { ...document, ...document.units })
  const root = join(mapsRoot, projectId, "story", "captions")
  for (const { file } of readStoryChapters(root)) {
    const chapter = JSON.parse(readFileSync(join(root, file), "utf8"))
    for (const scene of chapter.scenes ?? []) {
      for (const [index, line] of (scene.lines ?? []).entries()) {
        const at = `${file} · ${scene.id} · 第 ${index + 1} 句`
        if (typeof line?.background === "string") checkId(at + "背景", line.background.trim(), "dialogue_background")
        if (line?.voice_ja && (typeof line.voice_ja !== "string" || !line.voice_ja.startsWith("audio/voice/story_ja/") ||
          !hasFile({ source_file: "content/" + line.voice_ja }))) {
          details.push(`${at} · 缺少语音 ${line.voice_ja}`)
        }
      }
    }
  }
  return {
    summary: `${maps.length} 张地图 · ${levels.length} 关 · ${files} 个文件 · ${details.length} 项问题`,
    details, issues: details.length,
  }
}

export const debugReports = { portals: debugPortals, branches: debugBranches, diff: debugDiff, media: debugMedia }
