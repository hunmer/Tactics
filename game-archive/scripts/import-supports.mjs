// 从仓库根目录运行 node game-archive/scripts/import-supports.mjs，默认保护已编辑的图谱。
import { readdirSync, readFileSync, writeFileSync } from "node:fs"
import { basename } from "node:path"
import { validateSupports } from "../server/supports.mjs"

export function convertSupports(chapters) {
  const roles = new Map()
  const edges = chapters.map(({ speakers, scenes, ...chapter }) => {
    const ids = {}
    for (const role of scenes[0].support.pair) {
      const speaker = speakers[role]
      const id = basename(speaker.portrait, ".png")
      ids[role] = id
      const name = speaker.name.replace(/[\[\]]/g, "")
      roles.set(id, { id, name, battleName: name, group: "" })
    }
    const [source, target] = scenes[0].support.pair.map(role => ids[role])
    return { source, target, initial: 0, ...chapter,
      speakers: Object.fromEntries(Object.entries(speakers).map(([key, value]) => [ids[key] ?? key, value])),
      scenes: scenes.map(scene => ({
      ...scene, support: { ...scene.support, pair: [source, target] },
      lines: scene.lines.map(line => ({ ...line, speaker: ids[line.speaker] ?? line.speaker })),
    })) }
  })
  // 高连接度角色居中，其余沿椭圆排布。
  const degree = n => edges.filter(e => e.source === n.id || e.target === n.id).length
  const nodes = [...roles.values()].sort((a, b) => degree(b) - degree(a))
  nodes.forEach((n, i) => {
    const angle = 2 * Math.PI * (i - 2) / (nodes.length - 2)
    n.x = i < 2 ? i * 250 : Math.round(125 + 580 * Math.cos(angle))
    n.y = i < 2 ? 0 : Math.round(390 * Math.sin(angle))
  })
  const graph = { nodes, edges }
  const error = validateSupports(graph)
  if (error) throw new Error(error)
  return graph
}

if (import.meta.main) {
  const files = readdirSync("story/supports").filter(f => f.endsWith(".json")).sort()
  const document = convertSupports(files.map(f => JSON.parse(readFileSync("story/supports/" + f, "utf8"))))
  writeFileSync("game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/supports.json",
    JSON.stringify({ revision: 1, document }, null, "\t") + "\n", { flag: process.argv.includes("--replace") ? "w" : "wx" })
}
