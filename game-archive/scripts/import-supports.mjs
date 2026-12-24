// 从仓库根目录运行 node game-archive/scripts/import-supports.mjs，默认保护已编辑的图谱。
import { readdirSync, readFileSync, writeFileSync } from "node:fs"
import { basename } from "node:path"
import { supportLayout } from "../shared/supportLayout.mjs"
import { validateSupports } from "../server/supports.mjs"

// story/04_characters.md 中的剧情所属，独立于战场敌我及画布分组。
const factions = {
  hero: "中立国", best_friend: "中立国", knight_officer: "中立国", pegasus: "中立国",
  priest: "中立国", thief: "中立国", veteran_shieldbearer: "中立国", hero_brother: "中立国",
  mercenary: "无国籍", elf_companion: "精灵族", ash_berserker: "烬民游群",
  young_crusader: "神权国", imperial_friend: "帝国",
}

export function convertSupports(chapters) {
  const roles = new Map()
  const edges = chapters.map(({ speakers, scenes, ...chapter }) => {
    const ids = {}
    for (const role of scenes[0].support.pair) {
      const speaker = speakers[role]
      const id = basename(speaker.portrait, ".png")
      ids[role] = id
      const name = speaker.name.replace(/[\[\]]/g, "")
      roles.set(id, { id, name, battleName: name, group: "", faction: factions[id] ?? "", title: speaker.title ?? "" })
    }
    const [source, target] = scenes[0].support.pair.map(role => ids[role])
    return { source, target, initial: 0, ...chapter,
      speakers: Object.fromEntries(Object.entries(speakers).map(([key, value]) => [ids[key] ?? key, value])),
      scenes: scenes.map(scene => ({
      ...scene, support: { ...scene.support, pair: [source, target] },
      lines: scene.lines.map(line => ({ ...line, speaker: ids[line.speaker] ?? line.speaker })),
    })) }
  })
  const nodes = [...roles.values()]
  const positions = supportLayout(nodes, edges)
  for (const node of nodes) Object.assign(node, positions.get(node.id))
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
