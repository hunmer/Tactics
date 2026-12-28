// 工作副本只保存具名原件。路径由服务端绑定，客户端只能修改描述参数。
import { createHash, randomUUID } from "node:crypto"
import { lstatSync, mkdirSync, readFileSync, renameSync, rmSync, statSync, writeFileSync } from "node:fs"
import { dirname, extname, join } from "node:path"

const projects = new Map()
export function registerProjectRoot(assetsRoot, mapsRoot) {
  projects.set(assetsRoot, mapsRoot)
}
export function projectRoot(assetsRoot, projectId, includeId = true) {
  const root = projects.get(assetsRoot) ?? join(dirname(assetsRoot), "projects")
  return includeId ? join(root, projectId) : root
}

export function sourcePath(assetsRoot, projectId, entry) {
  const relative = entry?.source_file
  if (typeof relative !== "string" || !relative) return null
  if (!/^(content|terrain)\//.test(relative)) return null
  let path = projectRoot(assetsRoot, projectId, false)
  for (const part of [projectId, ...relative.split("/")]) {
    if (!part || /[\\/:\0]/.test(part) || /[. ]$/.test(part)) return null
    path = join(path, part)
    if (lstatSync(path, { throwIfNoEntry: false })?.isSymbolicLink()) return null
  }
  return path
}

export function readSource(assetsRoot, projectId, entry) {
  const path = sourcePath(assetsRoot, projectId, entry)
  if (!path) throw Object.assign(new Error("未绑定素材文件"), { code: "ENOENT" })
  return readFileSync(path)
}

const cache = new Map()

// 仅缓存元信息。外部保存或原子替换文件时，重新读取实际字节。
export function fileInfo(path, probe) {
  const stat = statSync(path, { throwIfNoEntry: false })
  if (!stat?.isFile()) return null
  const key = [stat.ino, stat.size, stat.mtimeMs, stat.ctimeMs].join(":")
  const prev = cache.get(path)
  if (prev?.key === key && (!probe || prev.probe === probe)) return prev.info
  let bytes
  try {
    bytes = readFileSync(path)
  } catch (error) {
    if (error.code === "ENOENT") return null
    throw error
  }
  const info = { bytes: bytes.length, sha256: createHash("sha256").update(bytes).digest("hex") }
  if (probe) {
    const meta = bytes.length >= 24 ? probe(bytes) : { error: true }
    if (!meta.error) {
      if (meta.mime) info.mime = meta.mime
      else Object.assign(info, { width: meta.width, height: meta.height })
    }
  }
  if (cache.size >= 4096) cache.clear()
  cache.set(path, { key, probe, info })
  return info
}

export function* sourceEntries(asset) {
  yield ["main", asset]
  for (const [key, entry] of Object.entries(asset.texture_files ?? {})) yield ["texture/" + key, entry]
  if (asset.normal_map) yield ["normal", asset.normal_map]
  const profile = asset.profile ?? {}
  for (const name of ["avatar", "turnaround"]) {
    if (profile[name]) yield [name, profile[name]]
  }
  for (const slot of ["expression", "voice"]) {
    for (const [key, entry] of Object.entries(profile[slot + "s"] ?? {})) yield [slot + "/" + key, entry]
  }
}

export function keepBindings(asset, previous) {
  delete asset.texture_files
  if (asset.kind === "stage" && previous?.texture_files) asset.texture_files = structuredClone(previous.texture_files)
  const saved = new Map(previous ? sourceEntries(previous) : [])
  for (const [slot, entry] of sourceEntries(asset)) {
    delete entry.source_file
    const old = saved.get(slot)
    if (old?.source_file && (slot === "main" || entry.sha256)) {
      entry.source_file = old.source_file
      for (const key of ["sha256", "bytes", "width", "height", "mime"]) {
        if (old[key] !== undefined) entry[key] = old[key]
      }
    }
  }
}

// 对已放入目录的地图包和内置媒体，只在内容相同时认领对应文件。
function existingName(asset, slot, ext) {
  const id = asset.id
  const character = id.replace(/^char_/, "")
  if (slot === "avatar") return "characters/busts/" + character + ext
  if (slot === "turnaround") return "characters/turnarounds/" + character + ext
  if (slot === "expression/sheet") return "characters/expressions/" + character + ext
  if (slot === "voice/sample") return "audio/voice/voice_" + character + "_sample_ja" + ext
  if (asset.kind === "character" && /^voice\/[a-z0-9_]+$/.test(slot)) {
    return "audio/voice/" + id + "/" + slot.slice("voice/".length) + ext
  }
  if (slot !== "main") return null
  if (asset.kind === "character") return "characters/outfit_actions/" + character + ext
  if (asset.kind === "terrain") return "terrain/" + id.replace(/^terrain_/, "") + ext
  if (asset.kind === "plant") return "tiles/" + id.replace(/^plant_([^_]+)_/, "$1/") + ext
  if (asset.kind === "building") {
    const folder = id.replace(/_[0-9a-f]{12}$/, "")
    return "buildings/" + folder + "/sheet" + ext
  }
  return null
}

export function storeSource(assetsRoot, projectId, asset, entry, slot, format, bytes) {
  const ext = "." + (format === "markdown" ? "md" : format)
  const old = entry.source_file
  const guess = existingName(asset, slot, ext)
  const name = old ?? (guess && (guess.startsWith("terrain/") ? guess : "content/" + guess))
  const candidate = sourcePath(assetsRoot, projectId, { source_file: name })
  if (candidate && fileInfo(candidate)?.sha256 === entry.sha256) {
    entry.source_file = name
    return
  }
  const group = { character: "characters", building: "buildings", terrain: "terrain", plant: "plants", text: "texts", stage: "stages", dialogue_background: "backgrounds/dialogue", weapon: "weapons" }[asset.kind] ?? "other"
  const folder = (group === "terrain" ? "" : "content/") + group + "/" + asset.id
  const fallback = slot === "main" ? (asset.kind === "building" ? folder + "/sheet" : folder) : folder + "/" + slot
  const relative = old ? old.slice(0, -extname(old).length) + ext : fallback + ext
  const path = sourcePath(assetsRoot, projectId, { source_file: relative })
  if (!path || (old && !candidate)) throw new Error("素材路径无效")
  if (old && candidate !== path && old !== fallback + extname(old)) {
    throw Object.assign(new Error("内置文件请使用原格式替换：" + old), { status: 409 })
  }
  const occupied = (!old || path !== candidate) && fileInfo(path)
  if (occupied && occupied.sha256 !== entry.sha256) {
    throw Object.assign(new Error("素材文件已存在：" + relative), { status: 409 })
  }
  mkdirSync(dirname(path), { recursive: true })
  const tmp = path + "." + randomUUID() + ".tmp"
  try {
    writeFileSync(tmp, bytes, { flag: "wx" })
    renameSync(tmp, path)
  } finally {
    rmSync(tmp, { force: true })
  }
  entry.source_file = relative
  if (old && candidate !== path) rmSync(candidate, { force: true })
}
