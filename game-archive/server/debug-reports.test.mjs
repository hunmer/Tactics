import assert from "node:assert/strict"
import { randomUUID } from "node:crypto"
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { dirname, join } from "node:path"
import test from "node:test"
import { debugReports } from "./debug-reports.mjs"
import { mapPath, saveMapEnvelope } from "./map-storage.mjs"
import { levelPath } from "./levels.mjs"

function fixture(t) {
  const dir = mkdtempSync(join(tmpdir(), "studio-audit-"))
  t.after(() => rmSync(dir, { recursive: true, force: true }))
  const mapsRoot = join(dir, "projects")
  const assetsRoot = join(dir, "assets")
  const projectId = randomUUID()
  function save(path, data) {
    mkdirSync(dirname(path), { recursive: true })
    writeFileSync(path, JSON.stringify(data))
  }
  return {
    report: kind => debugReports[kind](projectId, { mapsRoot, assetsRoot }),
    map(document) {
      const id = randomUUID()
      saveMapEnvelope(mapPath(mapsRoot, projectId, id), {
        id, name: document.id, revision: 1, thumbnail: "data:image/svg+xml;base64,PHN2Zy8+",
        document: { rows: ["...", "..."], playerUnits: [{ x: 0, y: 0 }], ...document },
      })
      return id
    },
    level(document) {
      const id = randomUUID()
      save(levelPath(mapsRoot, projectId, id), { id, name: "关卡甲", document })
    },
    library: assets => save(join(assetsRoot, projectId, "library.json"), { assets }),
    chapter: lines => save(join(mapsRoot, projectId, "story/captions/ch01.json"), { scenes: [{ id: "talk", lines }] }),
  }
}

function door(id, x, map, toX) {
  return { id, label: id, x, y: 0, to: { map, x: toX, y: 1 } }
}

test("出入口按地图文档 ID 跳转，检查完整地形、居民覆盖、返回门和缺失目标", t => {
  const { map, level, report } = fixture(t)
  map({ id: "street", portals: [door("渡口", 0, "inn", 1), door("酒馆", 1, "inn", 2), door("孤岛", 2, "lost", 0)] })
  const mapId = map({ id: "inn", rows: ["...", ".w."], portals: [door("出门", 0, "street", 0)] })
  level({ mapId, units: { enemyUnits: [{ x: 2, y: 1 }] } })
  map({ id: "other", portals: [door("单向", 0, "street", 3)] })
  const result = report("portals")
  assert.equal(result.issues, 5, result.details.join("\n"))
  for (const issue of [/渡口.*不可通行地形/, /酒馆.*居民/, /孤岛.*不存在/, /单向.*超出地图/, /单向.*缺少返回/, /通过.*出门/]) {
    assert.ok(result.details.some(msg => issue.test(msg)))
  }
})

test("目标地图重复和无出生点都要报告", t => {
  const { map, report } = fixture(t)
  map({ id: "road", playerUnits: [], portals: [door("传送", 0, "cave", 0)] })
  map({ id: "cave" })
  map({ id: "cave" })
  const result = report("portals")
  assert.equal(result.issues, 2)
  assert.match(result.details.join(" "), /缺少我方出生点.*ID 重复/)
})

test("贴图和音频同时核对实际文件、复合引用、舞台、字幕和地块，不读取档案外路径", t => {
  const { library, chapter, map, level, report } = fixture(t)
  library([
    { id: "hero", name: "主角", kind: "character", sha256: "b".repeat(64), source_file: "content/missing.png",
      profile: { voices: { cry: { sha256: "a".repeat(64), source_file: "content/../invalid.ogg" } } } },
    { id: "stage", kind: "stage", name: "舞台", stage: { textures: { sky: "c".repeat(64) } } },
    { id: "draft", kind: "effect", name: "空草稿" },
  ])
  const mapId = map({ id: "port", tile_overrides: { P: { asset_id: "missing_tile" } } })
  level({ mapId, bgm: "intro", dialogues: [{ voice: "hero#voice:unknown" }] })
  chapter([{ background: "alley", voice_ja: "audio/voice/story_ja/missing.ogg" }])
  const { details, issues } = report("media")
  for (const issue of [/主角.*missing.png/, /voice\/cry.*缺少音频/, /舞台贴图 sky/, /tile_overrides.*missing_tile/,
    /关卡甲.*intro/, /voice:unknown/, /ch01.*第 1 句.*alley/, /ch01.*第 1 句.*missing.ogg/]) {
    assert.ok(details.some(msg => issue.test(msg)), `${issue}\n${details.join("\n")}`)
  }
  assert.equal(issues, 8)
})
