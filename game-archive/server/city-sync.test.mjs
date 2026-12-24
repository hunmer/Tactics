import test from "node:test"
import assert from "node:assert/strict"
import { copyFile, mkdir, mkdtemp, readFile, rm, writeFile } from "node:fs/promises"
import { join } from "node:path"
import { tmpdir } from "node:os"
import { syncCity } from "./city-sync.mjs"

test("河市单栋同步仅修改指定建筑，拒绝非法参数，无需 Godot 导入", async t => {
  const gameRoot = await mkdtemp(join(tmpdir(), "city-test-"))
  t.after(() => rm(gameRoot, { recursive: true, force: true }))
  const recipeFile = join(gameRoot, "recipe.json")
  await copyFile(new URL("../game_data/plugins/parametric-topdown-pixel-architecture/samples/amber_city/recipe.json", import.meta.url), recipeFile)
  const recipe = JSON.parse(await readFile(recipeFile, "utf8"))
  const options = { contentRoot: gameRoot, recipeFile }
  const building = recipe.buildings.wine
  building.width += 0.25
  const edit = { kind: "wine", building }
  await assert.rejects(syncCity({ kind: "../wine", building }, options), /参数无效/)
  await assert.rejects(syncCity({ ...edit, building: { ...building, size: [1, 1] } }, options), /参数无效/)
  const dir = join(gameRoot, "buildings/ac_wine")
  const model = join(dir, "model.glb")
  await mkdir(dir, { recursive: true })
  await writeFile(model, "previous")
  await syncCity(edit, options)
  assert.deepEqual(JSON.parse(await readFile(recipeFile, "utf8")), recipe)
  const bytes = await readFile(model)
  assert.equal(bytes.toString("ascii", 0, 4), "glTF")
  assert.ok(bytes.includes(Buffer.from('"width":' + building.width)))
})
