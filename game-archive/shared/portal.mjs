// portal.mjs — 场景地图出入口（地图文档顶层 portals）的共享契约。
//
// 每个入口：{ id, label, x, y, to: { map, x, y } }
//   x/y     本图门口格；主角站上去或相邻时可按 E 进入，点击门口格则走过去直接进入
//   to.map  目标地图文档的 id（如 "in_moonbay_tavern"，不是地图 UUID）
//   to.x/y  到达后主角站立的格子
// 与 Godot game/scripts/core/scene_portals.gd 同一契约（改字段两边同步）：Web 端严格拒绝，
// Godot 端丢弃坏条目并 warning。只在场景地图（自由移动）上生效，战斗忽略。

export const MAX_PORTALS = 32
export const MAX_PORTAL_ID = 128
export const MAX_PORTAL_LABEL = 32
export const PORTAL_KEYS = Object.freeze(["id", "label", "x", "y", "to"])
export const PORTAL_TARGET_KEYS = Object.freeze(["map", "x", "y"])

const isObject = (value) => value !== null && typeof value === "object" && !Array.isArray(value)
const isText = (value, limit) => typeof value === "string" && value.trim().length > 0 && value.length <= limit
const isIndex = (value) => Number.isSafeInteger(value) && value >= 0
const problem = (message, path) => ({ message, path })

/** portals 整体校验：合法返回 null，否则 { message, path }（path 相对文档根）。 */
export function portalsProblem(value, width, height) {
  if (value === undefined) return null
  if (!Array.isArray(value)) return problem("\"portals\" 必须是数组", "portals")
  if (value.length > MAX_PORTALS) return problem(`出入口最多 ${MAX_PORTALS} 个`, "portals")
  const ids = new Set()
  const cells = new Set()
  for (let i = 0; i < value.length; i++) {
    const portal = value[i]
    const found = portalProblem(portal, width, height)
    if (found) return problem(found.message, `portals[${i}]${found.path ? "." + found.path : ""}`)
    if (ids.has(portal.id)) return problem(`出入口 id 重复："${portal.id}"`, `portals[${i}].id`)
    const cell = `${portal.x},${portal.y}`
    if (cells.has(cell)) return problem(`出入口与其他入口同格（${cell}）`, `portals[${i}].x`)
    ids.add(portal.id)
    cells.add(cell)
  }
  return null
}

function portalProblem(portal, width, height) {
  if (!isObject(portal)) return problem("出入口必须是对象", "")
  for (const key of Object.keys(portal)) if (!PORTAL_KEYS.includes(key)) return problem(`未知字段 "${key}"`, key)
  if (!isText(portal.id, MAX_PORTAL_ID)) return problem(`id 必须是 1..${MAX_PORTAL_ID} 字的字符串`, "id")
  if (!isText(portal.label, MAX_PORTAL_LABEL)) return problem(`label 必须是 1..${MAX_PORTAL_LABEL} 字的字符串`, "label")
  if (!isIndex(portal.x) || portal.x >= width) return problem("x 必须在地图范围内", "x")
  if (!isIndex(portal.y) || portal.y >= height) return problem("y 必须在地图范围内", "y")
  const { to } = portal
  if (!isObject(to)) return problem("to 必须是 { map, x, y }", "to")
  for (const key of Object.keys(to)) if (!PORTAL_TARGET_KEYS.includes(key)) return problem(`未知字段 "${key}"`, `to.${key}`)
  if (!isText(to.map, MAX_PORTAL_ID)) return problem("to.map 必须是目标地图 id", "to.map")
  if (!isIndex(to.x)) return problem("to.x 必须是非负整数", "to.x")
  return isIndex(to.y) ? null : problem("to.y 必须是非负整数", "to.y")
}
