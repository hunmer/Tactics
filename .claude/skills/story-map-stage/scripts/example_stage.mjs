// 模板：复制成新文件再改（放在本目录，或改 import 路径）。默认只校验，加 --write 才写入项目。
import { StageMap, camera, face, joinMoves, move, place, say, story, wait } from "./stage_builder.mjs"

const MAP_ID = "00000000-0000-4000-8000-000000000000" // 换成新的 UUID v4，之后固定不变

const map = new StageMap(20, 20, "ch01_grass_slope")
map.sprinkle(0, 0, 19, 19, "ch01_forest_grass", 0.2)
map.fill(4, 4, 12, 10, "ch01_watchtower_brick", 1)
map.fill(0, 13, 19, 15, "ch01_dirt_road", 0)
map.building("ch01_watchtower_ruin", 5, 5)
map.light(11, 5, 0, "#ff9a3c")
map.npc("npc_messenger", "边境传令兵", 1, 14)
map.npc("npc_guard", "封地守卫", 10, 8)

// 行号对应 story/captions 里该幕的 lines，每行恰好说一次。
const cast = { hero: "@leader", messenger: "边境传令兵", guard: "封地守卫" }
const steps = [
  // 开幕摆位：每个演员都要有，不出场的写 null。读档可能直接从这一幕开始。
  place("hero", [9, 8]), place("guard", [10, 8]), place("messenger", null),
  face("hero", [9, 0]), camera([9, 9], 0),
  say(0), say(1), say(2),
  place("messenger", [1, 14]), move("messenger", "hero", { run: true }), face("messenger", "hero"), face("hero", "messenger"),
  say(3), say(4), say(5),
  move("messenger", [1, 14], { async: true, run: true }), move("guard", [2, 13], { async: true }), joinMoves(),
  say(6), say(7), say(8), say(9), say(10), say(11), say(12), wait(0.4),
]

map.save(MAP_ID, {
  id: "example_stage", name: "示例舞台", time: 5, player: { x: 9, y: 8 },
  cutscenes: [story("example", "示例", "ch01", "ch01_pre_battle", cast, steps)],
}, { write: process.argv.includes("--write") })
console.log("校验通过")
