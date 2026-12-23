import { existsSync, renameSync, writeFileSync } from "node:fs"
import { join } from "node:path"
import { readSource } from "./asset-files.mjs"
import { collectReferencedAssetIds, readLibrary } from "./assets.mjs"
import { mapPath, readMapEnvelope, saveMapEnvelope } from "./map-storage.mjs"

async function createRenderer() {
  const { createMapRenderer } = await import("../scripts/render-map.mjs")
  return createMapRenderer()
}

export function createMapPhotoQueue(mapsRoot, assetsRoot, init = createRenderer) {
  let renderer
  let tail = Promise.resolve()
  const pending = new Map()

  return function photo(projectId, mapId, revision) {
    const path = () => mapPath(mapsRoot, projectId, mapId)
    const file = join(mapsRoot, projectId, "maps", mapId, "thumbnail.png")
    const current = () => readMapEnvelope(path(), true)?.revision === revision
    if (!current()) return null
    if (existsSync(file)) return file

    // 同一修订合并请求，每次只启动一个离屏浏览器。
    const key = file + ":" + revision
    if (pending.has(key)) return pending.get(key)
    const job = tail.then(async () => {
      if (!current()) return null
      renderer ??= await init()
      const envelope = readMapEnvelope(path())
      if (envelope?.revision !== revision) return null
      const { document } = envelope
      const refs = collectReferencedAssetIds(document)
      const assets = refs.size ? readLibrary(assetsRoot, projectId).assets
        .filter(({ id, kind }) => refs.has(id) && ["terrain", "plant", "building"].includes(kind))
        .map(descriptor => ({ descriptor, bytes: readSource(assetsRoot, projectId, descriptor) })) : []
      const { png } = await renderer({ document, assets }, { width: 512, height: 384, quadrant: 0, hideUnits: true })

      // 保存会整体替换地图目录，自动淘汰旧图。渲染期间若已更新或删除则丢弃结果。
      if (!current()) return null
      if (path().endsWith(mapId + ".json")) saveMapEnvelope(path(), envelope)
      writeFileSync(file + ".tmp", png, { mode: 0o600 })
      renameSync(file + ".tmp", file)
      return file
    }).finally(() => pending.delete(key))
    pending.set(key, job)
    tail = job.catch(() => {})
    return job
  }
}
