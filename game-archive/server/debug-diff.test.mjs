import assert from "node:assert/strict"
import { createHash, randomUUID } from "node:crypto"
import { mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { dirname, join } from "node:path"
import test from "node:test"
import { debugDiff } from "./debug-diff.mjs"
import { levelPath, saveLevelEnvelope } from "./levels.mjs"
import { createLiveSync } from "./live-sync.mjs"
import { mapPath, saveMapEnvelope } from "./map-storage.mjs"
import { CAMPAIGN_CONTENT_PATH, manifestPath } from "./releases.mjs"

const project = randomUUID()
const mapId = randomUUID()
const levelId = randomUUID()
const battlefield = {
  id: "duel", rows: ["..."], playerUnits: [{ class: "swordsman", x: 0, y: 0 }],
  enemyUnits: [{ class: "berserker", x: 2, y: 0 }],
}

function write(path, json) {
  mkdirSync(dirname(path), { recursive: true })
  writeFileSync(path, JSON.stringify(json))
}

function fixture(t) {
  const root = mkdtempSync(join(tmpdir(), "studio-diff-"))
  t.after(() => rmSync(root, { recursive: true, force: true }))
  const releasesRoot = join(root, "releases")
  const mapsRoot = join(root, "projects")
  const options = { releasesRoot, mapsRoot, assetsRoot: join(root, "assets"), resourcesRoot: join(root, "resources") }
  const live = join(releasesRoot, project, "live")
  const levels = [{ levelId, campaignId: "chapter1" }]
  const sha256 = createHash("sha256").update("{}").digest("hex")
  write(join(releasesRoot, "blobs", sha256), {})
  write(manifestPath(releasesRoot, project, "1"), { files: [{ path: CAMPAIGN_CONTENT_PATH, sha256 }] })
  write(join(releasesRoot, project, "catalog.json"), { recommendedVersion: "1", releases: { 1: { kind: "campaign", levels } } })
  const map = (id, revision, fields = {}) => saveMapEnvelope(mapPath(mapsRoot, project, id),
    { id, revision, document: { ...battlefield, ...fields } })
  const level = (id, revision, fields = {}) => saveLevelEnvelope(levelPath(mapsRoot, project, id),
    { id, revision, updatedAt: "2026-12-25", document: { mapId, name: "序章", ...fields } })
  map(mapId, 1)
  level(levelId, 1)
  const rebuild = () => assert.equal(createLiveSync(options).rebuild(project).live, true)
  return { live, mapsRoot, map, level, rebuild, diff: () => debugDiff(project, options) }
}

test("比对合成正文及修订和绑定，范围外草稿单列，不覆盖原 live", t => {
  const { live, map, level, rebuild, diff } = fixture(t)
  assert.throws(diff, { status: 404 })
  rebuild()
  const files = () => [readFileSync(join(live, "manifest.json")), readdirSync(join(live, "blobs"))]
  const before = files()
  level(randomUUID(), 1, { name: "支线" })
  assert.equal(diff().issues, 0)
  assert.match(diff().details.at(-1), /未纳入推荐战役.*支线/)
  map(mapId, 1, { rows: [".f."] })
  assert.match(diff().details[0], /正文变化/)
  const other = randomUUID()
  map(other, 3)
  level(levelId, 2, { mapId: other })
  assert.match(diff().details[0], /关卡修订 1 → 2.*地图绑定.*地图修订 1 → 3/)
  assert.deepEqual(files(), before)
})

test("只改入口奖励也能检出，推荐战役新增关卡不会混入范围外草稿", t => {
  const { live, level, rebuild, diff } = fixture(t)
  rebuild()
  level(levelId, 1, { rewards: { first_clear: { gold: 80 } } })
  assert.match(diff().details[0], /战役入口变化/)
  const next = randomUUID()
  level(next, 1, { name: "新关" })
  const path = join(live, "..", "catalog.json")
  const catalog = JSON.parse(readFileSync(path, "utf8"))
  catalog.releases["1"].levels.push({ levelId: next })
  write(path, catalog)
  assert.match(diff().details[0], /草稿新增.*新关/)
  assert.match(diff().summary, /0 项范围外/)
})

test("已删除的关卡和自动追加的剧情舞台独立对比", t => {
  const { mapsRoot, map, rebuild, diff } = fixture(t)
  const stage = randomUUID()
  const base = join(mapsRoot, project)
  write(join(base, "story.json"), { revision: 1, document: { flows: [{ id: "f", nodes: [{ kind: "scene", refId: "opening" }] }] } })
  write(join(base, "story/captions/first.json"), { chapter_id: "ch", scenes: [{ id: "opening", lines: [{ speaker: "narrator", text: "序幕" }] }] })
  const cutscenes = [{ id: "intro", trigger: "story", captions: { chapter: "ch", scene: "opening" }, steps: [{ op: "say", line: 0 }] }]
  rebuild()
  map(stage, 1, { name: "城门", cutscenes })
  assert.match(diff().details[0], /草稿新增.*剧情舞台.*城门/)
  rebuild()
  assert.equal(diff().issues, 0)
  map(stage, 2, { name: "城门", cutscenes })
  assert.match(diff().details[0], /剧情舞台.*地图修订 1 → 2/)
  map(stage, 3)
  assert.match(diff().details[0], /移出.*剧情舞台.*城门/)
  rmSync(levelPath(mapsRoot, project, levelId))
  assert.match(diff().details[0], /序章.*关卡草稿不存在/)
})
