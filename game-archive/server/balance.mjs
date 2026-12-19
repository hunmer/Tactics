import { existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from "node:fs"
import { dirname, join } from "node:path"
import express from "express"
import { GAME_ROOT } from "../game-paths.mjs"
import { archiveSkillTable } from "../shared/battle_skill.mjs"
import { readLibrary } from "./assets.mjs"
import { validateProfessions } from "./project-content.mjs"

function read(path) {
  return existsSync(path) ? JSON.parse(readFileSync(path, "utf8")) : null
}

export function activeBalance(root, id) {
  const doc = read(join(root, id, "balance.json"))
  if (doc) return doc.systems[doc.active].table
}

function issue(doc) {
  if (!Array.isArray(doc?.systems) || !Number.isInteger(doc.active) || !doc.systems[doc.active]) return "请选择启用的体系。"
  const names = new Set()
  for (const system of doc.systems) {
    const name = typeof system?.name === "string" && system.name.trim()
    if (!name || names.has(name)) return "体系名称不能为空或重复。"
    names.add(name)
    if (!system.table?.experience) return "缺少经验规则。"
    const [error] = validateProfessions(system.table).errors
    if (error) return `${name} · ${error.path} ${error.message}`
    const columns = system.columns ?? []
    if (!Array.isArray(columns)) return "属性列格式错误。"
    const ids = new Set(system.table.professions.map(p => p.id))
    const labels = new Set()
    for (const column of columns) {
      const label = typeof column?.name === "string" && column.name.trim()
      if (!label || labels.has(label)) return "自定义属性名称不能为空或重复。"
      labels.add(label)
      if (!column.values || typeof column.values !== "object" || Array.isArray(column.values)) return "属性值格式错误。"
      for (const [id, value] of Object.entries(column.values)) {
        if (!ids.has(id) || !Number.isSafeInteger(value?.base) || value.base < 0 ||
            !Number.isInteger(value.growth) || value.growth < 0 || value.growth > 100) {
          return `${name} · ${label} 基础值须为非负整数，成长率须为 0 至 100 的整数。`
        }
      }
    }
  }
}

export function registerBalanceRoutes(app, { mapsRoot, assetsRoot, projectExists, authorize }) {
  const route = "/api/v1/projects/:projectId/balance"
  function locate(req, res, next) {
    const id = req.params.projectId
    if (!projectExists(id)) return res.status(404).json({ error: "找不到档案。" })
    if (req.method === "GET" && !authorize.preview(req, res, id)) return
    res.locals.path = join(mapsRoot, id, "balance.json")
    next()
  }
  app.get(route + "/catalog", locate, (req, res) => {
    const archive = archiveSkillTable(readLibrary(assetsRoot, req.params.projectId))
    res.json({
      equipment: read(join(GAME_ROOT, "data/equipment.json")).equipment,
      skills: (archive ?? read(join(GAME_ROOT, "data/skills.json"))).skills,
      archived: Boolean(archive),
    })
  })
  app.get(route, locate, (_, res) => {
    res.json(read(res.locals.path) ?? {
      revision: 0, active: 0,
      systems: [{ name: "标准成长", table: read(join(GAME_ROOT, "data/professions.json")) }],
    })
  })
  app.put(route, locate, express.json({ limit: "4mb" }), (req, res) => {
    if (!authorize.write(req, res, req.params.projectId)) return
    const error = issue(req.body)
    if (error) return res.status(400).json({ error })
    const path = res.locals.path
    const revision = read(path)?.revision ?? 0
    if (req.body.revision !== revision) return res.status(409).json({ error: "数值表已被更新，请刷新后再编辑。" })
    const doc = { revision: revision + 1, active: req.body.active, systems: req.body.systems }
    mkdirSync(dirname(path), { recursive: true })
    writeFileSync(path + ".tmp", JSON.stringify(doc, null, 2) + "\n", { mode: 0o600 })
    renameSync(path + ".tmp", path)
    res.json(doc)
  })
}
