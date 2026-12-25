import { BattlefieldError, inspectBattlefield } from "../shared/battlefield.mjs"
import { compileLevel, listLevelEnvelopes } from "./levels.mjs"
import { mapPath, readMapEnvelope } from "./map-storage.mjs"

// 地图 UUID 只在本项目内解析。平铺可达地图，双向门和环路不会递归打包。
export function attachDoorMaps(root, mapId, mapsRoot, projectId) {
  delete root.doorMaps
  delete root.mapKey
  if (!root.doors?.length) return
  root.mapKey = mapId
  const maps = new Map([[mapId, root]])
  const levels = listLevelEnvelopes(mapsRoot, projectId)
  for (const doc of maps.values()) {
    inspectBattlefield(doc, { allowEmptySides: true })
    for (const door of doc.doors ?? []) {
      if (!door.targetMapId) continue
      const id = door.targetMapId
      const fail = message => { throw new BattlefieldError(`出入口「${door.id}」${message}`, "doors") }
      if (!maps.has(id)) {
        const saved = readMapEnvelope(mapPath(mapsRoot, projectId, id))
        if (!saved || saved.id !== id) fail("的目标地图不存在")
        const level = levels.find(item => item.document.mapId === id)?.document
        const next = compileLevel(saved.document, { ...level, mapType: "scene" })
        delete next.doorMaps
        delete next.mapKey
        next.mapKey = id
        maps.set(id, next)
      }
      const target = maps.get(id)
      if (!Array.isArray(target.doors) || !target.doors.some(item => item?.id === door.targetDoorId)) {
        fail(`找不到目标出入口「${door.targetDoorId}」`)
      }
    }
  }
  maps.delete(mapId)
  if (maps.size) root.doorMaps = Object.fromEntries(maps)
}
