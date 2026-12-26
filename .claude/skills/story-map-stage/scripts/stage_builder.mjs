// 剧情舞台地图生成器：用代码铺地形、摆建筑和演员、写剧场步骤，校验通过后才写进项目草稿。
// 用法见 example_stage.mjs。坐标原点在画面最上方，x 向右下，y 向左下。
import { readFileSync } from "node:fs"
import { join, resolve } from "node:path"
import { fileURLToPath } from "node:url"
import { inspectBattlefield } from "../../../../game-archive/shared/battlefield.mjs"
import { cutscenesProblem, missingCutsceneActors, LEADER_REF } from "../../../../game-archive/shared/cutscene.mjs"
import { readStoryChapters, storySceneIndex } from "../../../../game-archive/shared/storyGraph.mjs"
import { FIXED_PROJECT_ID } from "../../../../game-archive/game-paths.mjs"
import { mapPath, readMapEnvelope, saveMapEnvelope } from "../../../../game-archive/server/map-storage.mjs"
import { renderMapThumbnail } from "../../../../game-archive/server/mapThumbnail.mjs"

export const REPO = resolve(fileURLToPath(import.meta.url), "../../../../..")
export const BUILTIN_PROJECT = FIXED_PROJECT_ID
const DATA = join(REPO, "game-archive/game_data")
const LEGEND = { ".": "plain", f: "forest", w: "water", "#": "wall", g: "grass", r: "rocky" }

// 仅用于这个舞台生成器。普通 manual / on_enter 剧场可用台词文本、黑边或部分旁白。
export function validateStages(document, projectId = BUILTIN_PROJECT) {
  const problem = cutscenesProblem(document.cutscenes)
  if (problem) throw new Error(`${problem.path}：${problem.message}`)
  let scenes
  for (const cut of document.cutscenes) {
    const missing = missingCutsceneActors(cut, document)
    if (missing.length) throw new Error(`剧场 ${cut.id} 找不到演员：${missing.join("、")}`)
    if (cut.trigger !== "story") continue
    scenes ??= storySceneIndex(readStoryChapters(join(DATA, "projects", projectId, "story/captions")))
    const ref = scenes.get(cut.captions.scene)
    if (!ref || ref.chapterId !== cut.captions.chapter) throw new Error(`${cut.id} 的章节或幕不存在`)
    const cast = cut.cast ?? {}
    if (!document.playerUnits?.length || !Object.values(cast).includes(LEADER_REF)) {
      throw new Error(`${cut.id} 需要在 cast 绑定 ${LEADER_REF}，不出场时用 place 退场`)
    }
    const unplaced = new Set(Object.keys(cast))
    let next = 0
    for (const [index, step] of cut.steps.entries()) {
      const where = `${cut.id}.steps[${index}]`
      if (step.op === "cinematic") throw new Error(`${where} 底部对白框与电影黑边冲突`)
      if (step.op === "place") unplaced.delete(step.actor)
      if (unplaced.size && (step.op === "say" || [step.actor, step.focus, step.to].some(key => unplaced.has(key)))) {
        throw new Error(`${where} 开场缺少 place：${[...unplaced].join("、")}`)
      }
      if (step.op === "say") {
        if (step.line !== next) throw new Error(`${where} 应使用 say(${next})`)
        next++
      }
    }
    if (unplaced.size) throw new Error(`${cut.id} 开场缺少 place：${[...unplaced].join("、")}`)
    if (next !== ref.scene.lineCount) throw new Error(`${cut.id} 台词行数 ${next}，应为 ${ref.scene.lineCount}`)
  }
}

export class StageMap {
  constructor(width, height, baseTile, projectId = BUILTIN_PROJECT) {
    this.projectId = projectId
    this.width = width
    this.height = height
    const { assets } = JSON.parse(readFileSync(join(DATA, "assets", projectId, "library.json"), "utf8"))
    this.library = new Map(assets.map((asset) => [asset.id, asset]))
    const grid = (value) => Array.from({ length: height }, () => Array(width).fill(value))
    this.tiles = grid(baseTile)
    this.levels = grid(0)
    this.rows = grid(".")
    this.buildings = []
    this.npcs = []
    this.torches = []
  }

  #each(x0, y0, x1, y1, visit) {
    for (let y = Math.max(0, y0); y <= Math.min(this.height - 1, y1); y++) {
      for (let x = Math.max(0, x0); x <= Math.min(this.width - 1, x1); x++) visit(x, y)
    }
  }

  #asset(id) {
    const asset = this.library.get(id)
    if (!asset) throw new Error(`素材库没有 ${id}`)
    return asset
  }

  /** 铺一块矩形（含两端）。level 是台阶层数，相邻格相差超过 1 走不过去。glyph 见 LEGEND，默认不改通行。 */
  fill(x0, y0, x1, y1, tile, level, glyph) {
    this.#each(x0, y0, x1, y1, (x, y) => {
      this.tiles[y][x] = tile
      if (level !== undefined) this.levels[y][x] = level
      if (glyph) this.rows[y][x] = glyph
    })
  }

  /** 按固定散列撒点，重跑结果不变。only 限定只替换这些地块。 */
  sprinkle(x0, y0, x1, y1, tile, chance, only) {
    this.#each(x0, y0, x1, y1, (x, y) => {
      const hash = ((x * 73856093) ^ (y * 19349663) ^ (tile.length * 83492791)) >>> 0
      if ((hash % 1000) / 1000 < chance && (!only || only.includes(this.tiles[y][x]))) this.tiles[y][x] = tile
    })
  }

  building(id, x, y, rotation = 0) {
    this.#asset(id)
    this.buildings.push({ instance_id: `${id}_${this.buildings.length + 1}`, asset_id: id, x, y, rotation })
  }

  npc(id, name, x, y, unitClass = "soldier") {
    this.#asset(id)
    this.npcs.push({ class: unitClass, asset_id: id, name, x, y })
  }

  /** style：0 火把 1 蜡烛 2 提灯 3 水晶 4 灯笼 5 路灯 6 蓝焰 7 火盆 8 绿焰 9 金柱 */
  light(x, y, style, color, energy = 1.8, range = 4) {
    this.torches.push({ x, y, light_style: style, light_color: color, light_energy: energy, light_range: range })
  }

  document({ id, name, description = "", time = 12, weather, player, cutscenes }) {
    const cells = []
    const overrides = {}
    this.#each(0, 0, this.width - 1, this.height - 1, (x, y) => {
      if (this.levels[y][x]) cells.push({ x, y, z: this.levels[y][x] })
      overrides[`${x},${y}`] = { asset_id: this.tiles[y][x] }
    })
    const used = new Set([...this.tiles.flat(), ...this.buildings.map((b) => b.asset_id), ...this.npcs.map((n) => n.asset_id)])
    const assets = {}
    for (const assetId of [...used].sort()) {
      const { source_file, ...descriptor } = this.#asset(assetId)
      assets[assetId] = descriptor
    }
    return {
      id, name, description, hosting: false, mapType: "scene",
      victory: { type: "rout" }, defeat: { type: "all_players_dead" },
      ...(weather && { weather }), time_of_day: time, buildings: this.buildings,
      playerUnits: [{ class: "swordsman", name: "主角", level: 1, ...player }], enemyUnits: [], npcUnits: this.npcs,
      torches: this.torches, user_assets: assets, cutscenes,
      legend: LEGEND, rows: this.rows.map((row) => row.join("")),
      block_layout: { version: 1, default_z: 0, cells }, tile_overrides: overrides,
    }
  }

  /** 校验并写入 maps/<mapId>。write=false 只校验。重复运行会覆盖该图并递增修订。 */
  save(mapId, meta, { write = true } = {}) {
    const document = this.document(meta)
    validateStages(document, this.projectId)
    inspectBattlefield(document)
    if (!write) return document
    const path = mapPath(join(DATA, "projects"), this.projectId, mapId)
    const previous = readMapEnvelope(path, true)
    if (previous && previous.document.id !== document.id) throw new Error(`${mapId} 已是另一张地图《${previous.name}》，请换一个 UUID`)
    saveMapEnvelope(path, {
      id: mapId, name: document.name, revision: (previous?.revision ?? 0) + 1,
      updatedAt: new Date().toISOString(), document, thumbnail: renderMapThumbnail(document),
    })
    console.log(`已写入 ${path}`)
    return document
  }
}

// 步骤简写。actor 填 cast 的键，to 填 [x, y] 或演员键。
export const camera = (focus, seconds = 1) => ({ op: "camera", focus, seconds })
export const say = (line) => ({ op: "say", line })
export const move = (actor, to, options = {}) => ({ op: "move", actor, to, ...options })
export const face = (actor, to) => ({ op: "face", actor, to })
export const place = (actor, to) => ({ op: "place", actor, to })
export const wait = (seconds) => ({ op: "wait", seconds })
export const joinMoves = () => ({ op: "join" })
export const weather = (mode) => ({ op: "weather", mode })
export const story = (id, title, chapter, scene, cast, steps) => ({ id, title, trigger: "story", captions: { chapter, scene }, cast, steps })
