import test from "node:test"
import assert from "node:assert/strict"
import { copyFile, mkdir, mkdtemp, readFile, rm, writeFile } from "node:fs/promises"
import { join } from "node:path"
import { tmpdir } from "node:os"
import { syncCity } from "./city-sync.mjs"
import { ensureModelImports } from "./godot-preview.mjs"

test("河市单栋同步仅修改指定建筑，拒绝非法参数，导入失败恢复原文件", async t => {
  const gameRoot = await mkdtemp(join(tmpdir(), "city-test-"))
  t.after(() => rm(gameRoot, { recursive: true, force: true }))
  const recipeFile = join(gameRoot, "recipe.json")
  await copyFile(new URL("../game_data/plugins/parametric-topdown-pixel-architecture/samples/amber_city/recipe.json", import.meta.url), recipeFile)
  const original = await readFile(recipeFile, "utf8")
  const recipe = JSON.parse(original)
  const options = { gameRoot, recipeFile, godotBin: join(gameRoot, "missing") }
  const building = recipe.buildings.wine
  building.width += 0.25
  const edit = { kind: "wine", building }
  await assert.rejects(syncCity({ kind: "../wine", building }, options), /参数无效/)
  await assert.rejects(syncCity({ ...edit, building: { ...building, size: [1, 1] } }, options), /参数无效/)
  if (!process.env.GODOT_BIN) return t.diagnostic("设置 GODOT_BIN 并安装 ffmpeg 可验证实际导出与导入")
  const dir = join(gameRoot, "assets/buildings/ac_wine")
  const model = join(dir, "model.glb")
  await mkdir(dir, { recursive: true })
  await writeFile(join(gameRoot, "project.godot"), 'config_version=5\n[application]\nconfig/name="Sync Test"\n')
  await writeFile(model, "previous")
  await assert.rejects(syncCity(edit, options), /Godot 导入失败/)
  assert.equal(await readFile(model, "utf8"), "previous")
  assert.equal(await readFile(recipeFile, "utf8"), original)
  await syncCity(edit, { ...options, godotBin: process.env.GODOT_BIN })
  assert.deepEqual(JSON.parse(await readFile(recipeFile, "utf8")), recipe)
  const bytes = await readFile(model)
  assert.equal(bytes.toString("ascii", 0, 4), "glTF")
  assert.ok(bytes.includes(Buffer.from('"width":' + building.width)))
  // 命中缓存时不应启动 Godot。保留 .import、删除本机缓存，模拟新检出的工作区。
  await ensureModelImports(gameRoot, options.godotBin, [model])
  await rm(join(gameRoot, ".godot"), { recursive: true })
  await assert.rejects(ensureModelImports(gameRoot, options.godotBin, [model]), { code: "ENOENT" })
  await ensureModelImports(gameRoot, process.env.GODOT_BIN, [model])
  await ensureModelImports(gameRoot, options.godotBin, [model])
})
