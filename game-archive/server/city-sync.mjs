import express from "express"
import { execFile } from "node:child_process"
import { createHash } from "node:crypto"
import { access, mkdtemp, readFile, rm, writeFile } from "node:fs/promises"
import { tmpdir } from "node:os"
import { join, resolve } from "node:path"
import { fileURLToPath } from "node:url"
import { isDeepStrictEqual, promisify } from "node:util"
import { FIXED_PROJECT_ID, GAME_ROOT } from "../game-paths.mjs"
import { resolveGodotBinary } from "./godot-preview.mjs"

const run = promisify(execFile)
const plugins = fileURLToPath(new URL("../game_data/plugins", import.meta.url))
const exporter = fileURLToPath(new URL("../scripts/export-amber.mjs", import.meta.url))
const recipePath = join(plugins, "parametric-topdown-pixel-architecture/samples/amber_city/recipe.json")
let busy = false

function validEdit(original, edit) {
  if (!original || !edit || !isDeepStrictEqual(Object.keys(original).sort(), Object.keys(edit).sort())) return false
  if (!Object.values(edit).every(value => value !== null)) return false
  return Object.entries(original).every(([key, value]) => {
    const next = edit[key]
    if (["type", "size", "entrance"].includes(key)) return isDeepStrictEqual(value, next)
    if (typeof value === "number") return Number.isFinite(next) && (next > 0 || (next === 0 && ["jetty", "over"].includes(key))) && next <= 128
    if (typeof value === "string") return typeof next === "string" && next.length <= 64
    const scalar = item => typeof item === "string" ? item.length <= 64 : Number.isFinite(item) && Math.abs(item) <= 128
    const row = item => Array.isArray(item) && item.length <= 8 && item.every(scalar)
    const rows = items => Array.isArray(items) && items.length <= 128 && items.every(row)
    if (key === "openings") return isDeepStrictEqual(Object.keys(value).sort(), Object.keys(next).sort()) && Object.values(next).every(rows)
    return key === "dormers" ? rows(next) : row(next)
  })
}

async function importModel(root, godotBin, model, bytes) {
  await run(resolveGodotBinary(godotBin), ["--headless", "--path", root, "--import"],
    { windowsHide: true, timeout: 300000, maxBuffer: 16 << 20 })
  // Godot 单项导入失败也可能返回 0，核对源文件摘要和场景。
  const meta = await readFile(model + ".import", "utf8")
  const scene = meta.match(/^path="res:\/\/(\.godot\/imported\/model\.glb-\w+\.scn)"/m)?.[1]
  if (!scene) throw new Error("未生成模型场景")
  await access(join(root, scene))
  const digest = await readFile(join(root, scene.replace(/\.scn$/, ".md5")), "utf8")
  if (!digest.includes('source_md5="' + createHash("md5").update(bytes).digest("hex") + '"')) {
    throw new Error("模型导入缓存未更新")
  }
}

export async function syncCity({ kind, building }, { gameRoot, godotBin, recipeFile = recipePath }) {
  const before = await readFile(recipeFile, "utf8")
  const recipe = JSON.parse(before)
  if (typeof kind !== "string" || !Object.hasOwn(recipe.buildings, kind) || !validEdit(recipe.buildings[kind], building)) {
    throw Object.assign(new Error("建筑或参数无效，请重新加载河市配方。"), { status: 400 })
  }
  recipe.buildings[kind] = building
  const after = JSON.stringify(recipe, null, 2) + "\n"
  const relative = join("assets/buildings", "ac_" + kind, "model.glb")
  const model = join(gameRoot, relative)
  const previous = await readFile(model)
  const stage = await mkdtemp(join(tmpdir(), "amber-city-"))
  let step = "生成 GLB"
  try {
    await writeFile(join(stage, "recipe.json"), after)
    await run(process.execPath, [exporter, "--stage", stage, "amber_city", kind], { windowsHide: true, timeout: 60000 })
    const bytes = await readFile(join(stage, relative))
    step = "写入模型"
    try {
      await writeFile(model, bytes)
      step = "Godot 导入"
      await importModel(gameRoot, godotBin, model, bytes)
      step = "保存配方"
      await writeFile(recipeFile, after)
    } catch (error) {
      await writeFile(model, previous)
      if (step === "保存配方") await writeFile(recipeFile, before)
      throw error
    }
    return recipe
  } catch (error) {
    console.error(step, error.message.slice(-1200))
    const reason = error.code === "ENOENT" && step === "Godot 导入" ? "请检查 GODOT_BIN" :
      error.killed ? "执行超时" : error.message.split("\n").find(line => line.startsWith("Error:")) || error.message.split("\n")[0]
    throw new Error(step + "失败，请检查参数和工作室日志。" + reason.slice(0, 180))
  } finally {
    await rm(stage, { recursive: true, force: true })
  }
}

export function registerCitySync(app, options) {
  app.post("/api/v1/editor-plugins/amber-city/sync", express.json({ limit: "16kb" }), async (req, res) => {
    if (resolve(options.pluginsRoot) !== resolve(plugins) || resolve(options.gameRoot) !== resolve(GAME_ROOT)
      || !options.projectExists(FIXED_PROJECT_ID)) return res.status(403).json({ error: "请使用内置工程和公共插件目录。" })
    if (!options.authorize.write(req, res, FIXED_PROJECT_ID)) return
    if (busy) return res.status(409).json({ error: "正在同步另一栋建筑，请稍后重试。" })
    busy = true
    try {
      res.json(await syncCity(req.body ?? {}, options))
    } catch (error) {
      res.status(error.status || 500).json({ error: error.message })
    } finally {
      busy = false
    }
  })
}
