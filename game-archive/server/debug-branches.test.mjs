import assert from "node:assert/strict"
import { existsSync, mkdirSync, mkdtempSync, readFileSync, renameSync, rmSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { dirname, join } from "node:path"
import test from "node:test"
import { debugBranches } from "./debug-branches.mjs"

const project = "aaaaaaaa-0000-4000-8000-000000000001"
const map = "bbbbbbbb-0000-4000-8000-000000000002"
const node = (id, kind = "scene", refId = id) => ({ id, kind, refId })
const edge = (from, to) => ({ id: from + "_" + to, from, to })
const flow = (id, nodes, edges = [], exits = []) => ({
  id, name: "流程 " + id, nodes, edges, transitions: exits.map(to => ({ id: id + "_" + to, to })),
})

function fixture(t) {
  const dir = mkdtempSync(join(tmpdir(), "studio-branches-"))
  t.after(() => rmSync(dir, { recursive: true, force: true }))
  const roots = { mapsRoot: join(dir, "projects"), resourcesRoot: join(dir, "resources") }
  const base = join(roots.mapsRoot, project)
  function write(path, data) {
    mkdirSync(dirname(path), { recursive: true })
    writeFileSync(path, JSON.stringify(data))
  }
  write(join(base, "maps", map, "info.json"), { id: map })
  write(join(roots.resourcesRoot, project, "intro.ogv"), "fixture")
  const chapter = (id, scenes) => write(join(base, "story/captions", id + ".json"), { chapter_id: id, scenes })
  function run(flows = [], edges = []) {
    const path = join(base, "story.json")
    const story = { document: { flows, edges } }
    write(path, story)
    const result = debugBranches(project, roots)
    assert.equal(readFileSync(path, "utf8"), JSON.stringify(story))
    return result
  }
  return { chapter, run, mapDir: join(base, "maps", map) }
}

test("从发布入口遍历，识别章节和地图桥接、同组分叉、跨章结局与合流", t => {
  const { run, chapter } = fixture(t)
  chapter("one", [
    { id: "start", choices: [{ id: "a", next_scene: "left", effects: { next_chapter: "two" } }, { id: "b", next_scene: "right" }] },
    { id: "left", choices: [{ id: "final", ending_id: "end" }] }, { id: "right", choices: [{ id: "flag", effect: "seen=true" }] },
  ])
  chapter("two", [{ id: "end" }])
  const result = run([
    flow("two", [node("end")]),
    flow("one", [node("movie", "video", "intro.ogv"), node("book", "chapter", "one"), node("start"),
      node("battle", "map", map), node("left"), node("right")], [
      edge("movie", "book"), edge("book", "start"), edge("start", "battle"), edge("battle", "left"), edge("start", "right"),
    ], ["two", "detour"]),
    flow("detour", [node("right")], [], ["two"]),
  ], [edge("start", "end")])
  assert.equal(result.issues, 0)
  assert.match(result.summary, /3\/3/)
  assert.match(result.details.join("\n"), /one → detour → two/)
  assert.ok(result.details.some(item => item.includes("start") && item.includes("left") && item.includes("right")))
})

test("组内没有连线时按添加顺序播放，封闭回环也能有界遍历", t => {
  const { run, chapter } = fixture(t)
  chapter("book", [{ id: "a", choices: [{ id: "to_b", next_scene: "b" }] }, { id: "b" }])
  const result = run([
    flow("first", [node("a"), node("battle", "map", map), node("b")], [], ["loop"]),
    flow("loop", [node("a"), node("b")], [edge("a", "b"), edge("b", "a")], ["first"]),
  ])
  assert.equal(result.issues, 0)
  assert.match(result.details.join(""), /first → loop → first/)
})

test("一次列出断线、不可达组、跨章出口、丢失的资源和台词选项", t => {
  const { run, chapter } = fixture(t)
  chapter("one", [
    { id: "a", choices: [{ id: "badScene", next_scene: "gone" }, { id: "badChapter", effects: { next_chapter: "lost" } },
      { id: "unlinked", next_scene: "b", effects: { next_chapter: "two" } }, { id: "final", ending_id: "badEnding" }] },
    { id: "b" }, { id: "c" },
  ])
  chapter("two", [{ id: "end" }])
  const report = run([
    flow("one", [node("a"), node("c"), node("b"), node("orphan"), node("v", "video", "lost.ogv"),
      node("m", "map", "../map"), node("book", "chapter", "missing")], [edge("a", "c"), edge("b", "absent")], ["lostFlow"]),
    flow("two", [node("end")]),
  ], [edge("a", "badManual")])
  const issues = report.details.slice(0, report.issues).join("\n")
  for (const id of ["badScene", "badChapter", "badEnding", "unlinked → b", "unlinked → two", "absent", "orphan", "不可达",
    "lostFlow", "badManual", "missing", "lost.ogv", "../map"]) assert.ok(issues.includes(id), id)
})

test("没有可播放流程时给出明确原因", t => {
  const { run } = fixture(t)
  assert.match(run().details[0], /入口/)
})

test("扫描仅读取已保存地图，不触发备份恢复", t => {
  const { run, mapDir } = fixture(t)
  renameSync(mapDir, mapDir + ".bak")
  const flows = [flow("one", [node("battle", "map", map)])]
  assert.match(run(flows).details[0], /地图不存在/)
  assert.equal(existsSync(mapDir + ".bak"), true)
  writeFileSync(mapDir + ".json", "{}")
  assert.equal(run(flows).issues, 0)
})
