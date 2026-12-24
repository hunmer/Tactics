const id = value => typeof value === "string" && /^[a-zA-Z0-9_-]{1,100}$/.test(value)
const points = value => Number.isSafeInteger(value) && value >= 0
const label = value => typeof value === "string" && value.trim().length > 0

export function validateSupports(graph) {
  if (!Array.isArray(graph?.nodes) || !Array.isArray(graph.edges)) return "关系图格式错误"
  const nodes = new Set()
  for (const n of graph.nodes) {
    if (!id(n?.id) || n.id === "narrator" || nodes.has(n.id) || !label(n.name) || typeof n.group !== "string"
      || [n.faction, n.title].some(value => value !== undefined && typeof value !== "string")
      || (n.battleName !== undefined && !label(n.battleName)) || !Number.isFinite(n.x) || !Number.isFinite(n.y)) return "角色 ID 重复或资料无效"
    nodes.add(n.id)
  }
  const pairs = new Set()
  const scenes = new Set()
  for (const e of graph.edges) {
    if (!nodes.has(e?.source) || !nodes.has(e.target) || e.source === e.target || !points(e.initial)
      || (e.stage_name !== undefined && typeof e.stage_name !== "string") || !Array.isArray(e.scenes)) return "关系端点或初始亲密度无效"
    const key = JSON.stringify([e.source, e.target].sort())
    if (pairs.has(key)) return "同一对角色只能连线一次"
    pairs.add(key)
    let previous = null
    let threshold = -1
    for (const [index, scene] of e.scenes.entries()) {
      const s = scene?.support
      if (!id(scene?.id) || scenes.has(scene.id) || !label(scene.title)
        || !s || !Array.isArray(s.pair) || s.pair.length !== 2 || s.pair[0] !== e.source || s.pair[1] !== e.target
        || index >= 3 || s.rank !== "CBA"[index] || s.requires_scene !== previous
        || !points(s.required_points) || s.required_points <= threshold
        || !points(s.min_chapter) || s.min_chapter < 1 || !points(s.max_chapter) || s.max_chapter < s.min_chapter)
        return "请检查会话标题、章节范围及 C/B/A 递增门槛"
      if (s.requires !== undefined && (!s.requires || typeof s.requires !== "object" || Array.isArray(s.requires)
        || Object.entries(s.requires).some(([k, v]) => !((k === "route" && v === "B") || (k === "choice" && v === "allow_convoy")))))
        return "不支持的剧情条件"
      if (!Array.isArray(scene.lines) || !scene.lines.length || scene.lines.some(line =>
        ![e.source, e.target, "narrator"].includes(line?.speaker) || !label(line.text))) return "请填写会话台词和发言人"
      scenes.add(scene.id)
      previous = scene.id
      threshold = s.required_points
    }
  }
  return null
}
