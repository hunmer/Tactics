import { existsSync } from "node:fs"
import { join } from "node:path"
import { readLibrary } from "./assets.mjs"
import { compileLevel, listLevelEnvelopes } from "./levels.mjs"
import { hasBattleSides, listMapEnvelopes } from "./maps.mjs"

// 总台只传可选项。地形、缩略图和特效图集等大载荷留到用户选定目标后再读。
export function debugCatalog(projectId, { mapsRoot, assetsRoot, releasesRoot }) {
  const levels = listLevelEnvelopes(mapsRoot, projectId)
  const maps = listMapEnvelopes(mapsRoot, projectId).map(({ id, name, document, revision }) => {
    // 与地图试玩一样，使用最近保存的关卡覆盖及其出场阵容。
    const level = levels.find(entry => entry.document?.mapId === id)?.document ?? { mapType: document.mapType }
    const compiled = compileLevel(document, level)
    const walk = Boolean(compiled.playerUnits?.length)
    const formations = compiled.mapType === "scene" ? [] : ["veteran", "regular", "squire"].filter(key => {
      if (key === "veteran") return hasBattleSides(compiled)
      const units = document.difficultyUnits?.[key]
      return units && hasBattleSides(compileLevel({ ...document, ...units }, level))
    })
    return {
      id, name: name || document.name || id, revision, walk, formations,
      cutscenes: walk ? (document.cutscenes ?? []).map(({ id, title, steps }) => ({
        id, title,
        steps: (steps ?? []).map(({ op, focus, actor, text, line }, index) => ({
          index, op, focus: typeof focus === "string" ? focus : undefined, actor, line, text: text?.slice(0, 30),
        })).filter(step => ["camera", "follow", "say"].includes(step.op)),
      })) : [],
    }
  }).sort((a, b) => a.name.localeCompare(b.name, "zh-CN", { numeric: true }))
  const assets = readLibrary(assetsRoot, projectId).assets
    .filter(asset => (asset.kind === "stage" && asset.stage) || (asset.kind === "effect" && asset.effect?.pngBase64))
    .map(({ id, name, kind }) => ({ id, name, kind }))
  return { maps, assets, live: existsSync(join(releasesRoot, projectId, "live", "manifest.json")) }
}
