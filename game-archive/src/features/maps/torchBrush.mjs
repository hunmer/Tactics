// 等级在落笔时保存为实际亮度与范围，允许逐格微调。
export const LIGHT_LEVELS = [
  { label: "弱", light_energy: 0.8, light_range: 2.2 },
  { label: "中", light_energy: 1.8, light_range: 3.6 },
  { label: "强", light_energy: 3.2, light_range: 5.2 },
]

// light_style 是 map_lights.png 的固定帧号，旧地图缺省为 0。
export const LIGHT_STYLES = [
  { name: "火把", color: "#ff7a24", level: 1 },
  { name: "烛台", color: "#ffbf66", level: 0 },
  { name: "油灯", color: "#ffa542", level: 0 },
  { name: "冰晶", color: "#56dcff", level: 0 },
  { name: "红灯笼", color: "#ff5130", level: 1 },
  { name: "街灯", color: "#ffcf60", level: 1 },
  { name: "幽蓝焰", color: "#448dff", level: 1 },
  { name: "火盆", color: "#ff8128", level: 2 },
  { name: "翠焰坛", color: "#49ff88", level: 2 },
  { name: "日耀灯塔", color: "#ffb832", level: 2 },
]

export function lightPreset(light_style) {
  const { color, level } = LIGHT_STYLES[light_style]
  const { light_energy, light_range } = LIGHT_LEVELS[level]
  return { light_style, light_color: color, light_energy, light_range }
}

export const DEFAULT_TORCH_LIGHT = Object.freeze(lightPreset(0))

export function readMapTorches(document) {
  const entries = document?.torches
  if (!Array.isArray(entries)) return []
  return entries.filter((entry) => entry !== null && typeof entry === "object" &&
    Number.isInteger(entry.x) && Number.isInteger(entry.y))
}

// 同一格再次摆放即更新光照参数；每次点击是一步地图编辑。
export function setMapTorch(document, x, y, settings) {
  const torches = readMapTorches(document).filter((torch) => torch.x !== x || torch.y !== y)
  if (settings !== null) torches.push({ x, y, ...settings })
  if (torches.length === 0) {
    const { torches: removed, ...rest } = document
    return removed === undefined ? document : rest
  }
  return { ...document, torches }
}
