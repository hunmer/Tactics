// 逐幕试演已保存的剧情舞台：每幕单独起一个 Godot，核对台词全部播完、没有剧场警告。
// node play_story.mjs --scene 幕id[,幕id] [--project 档案id] [--godot 路径] [--shots 目录] [--prepare]
//   --shots 需要可用的图形环境，每句台词存一张 PNG。--prepare 只生成录制用的快照并打印参数。
import { spawn } from "node:child_process"
import { mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { dirname, join, resolve } from "node:path"
import { fileURLToPath } from "node:url"
import { parseArgs } from "node:util"
import { sourceEntries, sourcePath } from "../../../../game-archive/server/asset-files.mjs"
import { readLibrary } from "../../../../game-archive/server/assets.mjs"
import { prepareMapPreview } from "../../../../game-archive/server/maps.mjs"
import { findStoryStages } from "../../../../game-archive/server/story-stages.mjs"
import { BUILTIN_PROJECT, REPO } from "./stage_builder.mjs"

const { values } = parseArgs({ options: {
  scene: { type: "string" }, project: { type: "string", default: BUILTIN_PROJECT },
  godot: { type: "string", default: process.env.GODOT_BIN ?? "godot" }, shots: { type: "string" }, prepare: { type: "boolean" },
} })
const wanted = values.scene?.split(",").filter(Boolean) ?? []
if (!wanted.length) throw new Error("用 --scene 指定要试演的幕")

const projects = join(REPO, "game-archive/game_data/projects")
const assetsRoot = join(REPO, "game-archive/game_data/assets")
const captions = join(projects, values.project, "story/captions")
const chapters = readdirSync(captions).filter((name) => name.endsWith(".json"))
  .map((name) => JSON.parse(readFileSync(join(captions, name), "utf8")))
  .map((chapter) => ({ ...chapter, scenes: chapter.scenes.filter(({ id }) => wanted.includes(id)) }))
  .filter((chapter) => chapter.scenes.length)
const found = findStoryStages(projects, values.project, chapters)
const lines = new Map(chapters.flatMap(({ scenes }) => scenes.map((scene) => [scene.id, scene.lines.length])))
for (const id of wanted) {
  if (!lines.has(id)) throw new Error(`captions 里没有这一幕：${id}`)
  if (!found.has(id)) throw new Error(`没有 trigger=story 的剧场绑定这一幕：${id}`)
}

// 目录名前缀是游戏端识别 sources.json 的约定，不能改。
const work = mkdtempSync(join(tmpdir(), "studio-godot-preview-"))
const sources = {}
for (const asset of readLibrary(assetsRoot, values.project).assets) {
  for (const [, entry] of sourceEntries(asset)) {
    const path = sourcePath(assetsRoot, values.project, entry)
    if (path && entry.sha256) sources[entry.sha256] = resolve(path)
  }
}
writeFileSync(join(work, "sources.json"), JSON.stringify(sources))
const stages = {}
for (const [scene, { cutscene, envelope }] of found) {
  const prepared = prepareMapPreview(envelope.document, null, "scene", assetsRoot, values.project)
  if (prepared.error) throw new Error(`《${envelope.name}》${prepared.error}`)
  stages[scene] = { cutscene, document: prepared.document }
}
function snapshot(name, ids) {
  const nodes = ids.map((id) => ({ id, kind: "scene", refId: id, position: { x: 0, y: 0 } }))
  const edges = ids.slice(1).map((id, index) => ({ id: `e${index}`, from: ids[index], to: id }))
  const path = join(work, name)
  writeFileSync(path, JSON.stringify({ flow: { id: "preview", name: "剧情舞台", nodes, edges }, chapters, videos: {}, stages }))
  return path
}

if (values.prepare) {
  console.log(`--arg=--story-flow-preview=${snapshot("story.json", wanted)} --arg=--studio-assets-root=${work}`)
} else {
  if (values.shots) mkdirSync(values.shots, { recursive: true })
  const driver = join(dirname(fileURLToPath(import.meta.url)), "play_story.gd")
  function play(id) {
    const args = [...(values.shots ? ["--resolution", "1280x800"] : ["--headless"]),
      "--path", join(REPO, "game"), "--fixed-fps", "10", "--audio-driver", "Dummy", "--script", driver, "--",
      `--shots=${values.shots ? resolve(values.shots, id) : ""}`, `--story-flow-preview=${snapshot(`${id}.json`, [id])}`, `--studio-assets-root=${work}`]
    return new Promise((done, fail) => {
      let output = ""
      const child = spawn(values.godot, args, { timeout: 300_000 })
      child.stdout.on("data", (data) => { output += data })
      child.stderr.on("data", (data) => { output += data })
      child.on("error", fail)
      child.on("close", () => {
        const played = Number(output.match(/^STAGE_END finished lines=(\d+)/m)?.[1] ?? -1)
        const problems = output.split("\n").filter((line) => /SCRIPT ERROR|WARNING: \[(cutscene|story)\]/.test(line))
        const ok = played === lines.get(id) && !problems.length
        console.log(`${ok ? "通过" : "失败"} ${id}：${played}/${lines.get(id)} 句`)
        for (const line of [...new Set(problems)]) console.log(`  ${line.trim()}`)
        if (played < 0) console.log(output.split("\n").slice(-15).join("\n"))
        done(ok)
      })
    })
  }
  // 同时最多两个 Godot，避免占满内存。
  const queue = [...wanted]
  const results = []
  try {
    await Promise.all([0, 1].map(async () => {
      while (queue.length) results.push(await play(queue.shift()))
    }))
  } finally {
    rmSync(work, { recursive: true, force: true })
  }
  process.exitCode = results.every(Boolean) ? 0 : 1
}
