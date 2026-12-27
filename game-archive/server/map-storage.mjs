import { copyFileSync, existsSync, mkdirSync, mkdtempSync, readFileSync, renameSync, rmSync, unlinkSync, writeFileSync } from "node:fs"
import { basename, dirname, join } from "node:path"

const INFO = "info.json"
const BLOCKS = "blocks.json"
const THUMBNAIL = "thumbnail.svg"
const SVG_PREFIX = "data:image/svg+xml;base64,"
const GRID_KEYS = ["legend", "rows", "map", "block_layout", "tile_overrides"]
const SECTIONS = {
  "buildings.json": ["buildings"],
  "units.json": ["playerUnits", "enemyUnits", "npcUnits", "difficultyUnits", "initialRoster", "deploymentLimit"],
  "battle.json": ["victory", "defeat", "reinforcements", "battle_events", "route_objectives", "absent"],
  "cutscenes.json": ["cutscenes"],
  "portals.json": ["portals"],
}
const ASSET_FILES = ["assets-building.json", "assets-character.json", "assets-terrain.json", "assets-other.json"]
export const MAP_FILES = [INFO, BLOCKS, THUMBNAIL, ...Object.keys(SECTIONS), ...ASSET_FILES]

function takeFields(document, keys) {
  const part = {}
  for (const key of keys) {
    if (Object.hasOwn(document, key)) part[key] = document[key]
    delete document[key]
  }
  return part
}

// 旧草稿仍可读取，下一次保存时迁移。
export function mapPath(mapsRoot, projectId, mapId) {
  const dir = join(mapsRoot, projectId, "maps", mapId)
  const info = join(dir, INFO)
  if (!existsSync(dir) && existsSync(dir + ".bak")) renameSync(dir + ".bak", dir)
  if (!existsSync(info) && existsSync(dir + ".json")) return dir + ".json"
  return info
}

export function readMapEnvelope(path, summary = false) {
  if (!existsSync(path)) return null
  const envelope = JSON.parse(readFileSync(path, "utf8"))
  if (basename(path) !== INFO) return envelope

  const dir = dirname(path)
  const svg = join(dir, THUMBNAIL)
  envelope.thumbnail = existsSync(svg) ? SVG_PREFIX + readFileSync(svg, "base64") : null
  // 列表、剧情索引和调试总台仍需单位、剧场与入口。缺图时读全量以便重绘。
  const full = !summary || !envelope.thumbnail
  const { parts = [], document } = envelope
  delete envelope.parts
  if (!Array.isArray(parts)) throw new Error("地图分文件清单无效")
  for (const file of parts) {
    const assets = ASSET_FILES.includes(file)
    if (!assets && !Object.hasOwn(SECTIONS, file)) throw new Error("未知地图分文件")
    if (!full && assets) continue
    const part = JSON.parse(readFileSync(join(dir, file), "utf8"))
    if (assets) {
      if (!part.user_assets || typeof part.user_assets !== "object" || Array.isArray(part.user_assets)) {
        throw new Error(`地图素材文件损坏：${file}`)
      }
      document.user_assets = { ...document.user_assets, ...part.user_assets }
    } else {
      Object.assign(document, takeFields(part, SECTIONS[file]))
    }
  }
  if (full) {
    const grid = JSON.parse(readFileSync(join(dir, BLOCKS), "utf8"))
    Object.assign(document, takeFields(grid, GRID_KEYS))
  }
  return envelope
}

// 同步写完一整份草稿再替换，避免写入失败留下不同修订的分文件。
export function saveMapEnvelope(path, { thumbnail, document, ...metadata }) {
  const legacy = basename(path) !== INFO
  const dir = legacy ? path.slice(0, -5) : dirname(path)
  const backup = dir + ".bak"
  if (existsSync(dir) && !existsSync(join(dir, INFO))) throw new Error("地图目录已被占用")
  const info = { ...document }
  const grid = takeFields(info, GRID_KEYS)
  const parts = {}
  for (const [file, keys] of Object.entries(SECTIONS)) {
    const part = takeFields(info, keys)
    if (Object.keys(part).length) parts[file] = part
  }
  // 素材类型来自用户数据，只映射到固定文件名。空快照原样保留在 info。
  if (info.user_assets && Object.keys(info.user_assets).length) {
    for (const [id, asset] of Object.entries(info.user_assets)) {
      const name = `assets-${asset?.kind}.json`
      const file = ASSET_FILES.includes(name) ? name : "assets-other.json"
      const part = parts[file] ??= { user_assets: Object.create(null) }
      part.user_assets[id] = asset
    }
    delete info.user_assets
  }

  mkdirSync(dirname(dir), { recursive: true })
  const stage = mkdtempSync(dir + ".tmp-")
  function writeJson(name, value) {
    writeFileSync(join(stage, name), JSON.stringify(value, null, "\t") + "\n", { mode: 0o600 })
  }
  try {
    writeJson(INFO, { ...metadata, document: info, parts: Object.keys(parts) })
    writeJson(BLOCKS, grid)
    for (const [file, part] of Object.entries(parts)) writeJson(file, part)
    // 原图随地图保留，和每次保存后失效的渲染图分开处理。
    const original = join(dir, "4k.webp")
    if (existsSync(original)) copyFileSync(original, join(stage, "4k.webp"))
    if (thumbnail) {
      if (!thumbnail.startsWith(SVG_PREFIX)) throw new Error("地图缩略图格式错误")
      writeFileSync(join(stage, THUMBNAIL), Buffer.from(thumbnail.slice(SVG_PREFIX.length), "base64"), { mode: 0o600 })
    }
    const replacing = existsSync(dir)
    if (replacing) renameSync(dir, backup)
    try {
      renameSync(stage, dir)
    } catch (error) {
      if (replacing) renameSync(backup, dir)
      throw error
    }
    if (legacy) unlinkSync(path)
    if (replacing) rmSync(backup, { recursive: true, force: true })
  } finally {
    rmSync(stage, { recursive: true, force: true })
  }
}

export function deleteMapEnvelope(path) {
  if (basename(path) === INFO) rmSync(dirname(path), { recursive: true })
  else unlinkSync(path)
}
