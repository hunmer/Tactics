import { readLibrary } from "./assets.mjs"
import { sourceEntries, sourcePath } from "./asset-files.mjs"
import { createHash } from "node:crypto"
import { promisify } from "node:util"
import { execFile, spawn } from "node:child_process"
import { once } from "node:events"
import { existsSync } from "node:fs"
import { access, mkdtemp, readFile, readdir, rm, writeFile } from "node:fs/promises"
import { tmpdir } from "node:os"
import { join, resolve } from "node:path"
import { fileURLToPath } from "node:url"

const ARCHIVE_ROOT = fileURLToPath(new URL("../", import.meta.url))
const BATTLE_SCENE = "res://scenes/Battle.tscn"
const STORY_SCENE = "res://scenes/StoryFlowPreview.tscn"
const EFFECT_SCENE = "res://scenes/ImmersiveStagePreview.tscn"
const MACOS_GODOT_APP = "/Applications/Godot.app/Contents/MacOS/Godot"

export function resolveGodotProject(directory = "..") {
  const root = resolve(ARCHIVE_ROOT, directory || "..")
  const nested = join(root, "game")
  return !existsSync(join(root, "project.godot")) && existsSync(join(nested, "project.godot")) ? nested : root
}

// GLB 和 .import 由仓库提供，但 .godot/imported 下的场景是本机缓存。
// Godot 单项导入失败也可能返回 0，必须确认场景存在且与当前 GLB 一致。
async function modelReady(root, model) {
  try {
    const meta = await readFile(model + ".import", "utf8")
    const scene = meta.match(/^path="res:\/\/(\.godot\/imported\/model\.glb-\w+\.scn)"/m)?.[1]
    if (!scene) return false
    await access(join(root, scene))
    const digest = await readFile(join(root, scene.replace(/\.scn$/, ".md5")), "utf8")
    const hash = createHash("md5").update(await readFile(model)).digest("hex")
    return digest.includes('source_md5="' + hash + '"')
  } catch (error) {
    if (error.code === "ENOENT") return false
    throw error
  }
}

const imports = new Map()
export async function ensureModelImports(root, godotBin, models) {
  const pending = async () => (await Promise.all(models.map(async path => await modelReady(root, path) ? null : path))).filter(Boolean)
  if (!(await pending()).length) return
  if (!imports.has(root)) {
    const job = promisify(execFile)(resolveGodotBinary(godotBin), ["--headless", "--path", root, "--import"],
      { windowsHide: true, timeout: 300000, maxBuffer: 16 << 20 })
    imports.set(root, job.finally(() => imports.delete(root)))
  }
  await imports.get(root)
  const failed = await pending()
  if (failed.length) throw new Error("模型导入缓存未更新：" + failed.join(", "))
}

export function createGodotPreview({ gameRoot, godotBin, assetsRoot, mapsRoot }) {
  return createPreviewLauncher({
    mapsRoot,
    gameRoot, godotBin, scene: BATTLE_SCENE, snapshotName: "map.json", argument: "studio-map-preview",
    assetsRoot,
  })
}

export function createGodotWorldMapPreview({ gameRoot, godotBin, assetsRoot, mapsRoot }) {
  return createPreviewLauncher({
    mapsRoot,
    gameRoot, godotBin: resolveGodotBinary(godotBin), assetsRoot, scene: "res://scenes/WorldMap.tscn",
    snapshotName: "world.json", argument: "studio-world-map-preview",
  })
}

export function createGodotStoryPreview({ gameRoot, godotBin }) {
  return createPreviewLauncher({
    gameRoot, godotBin, scene: STORY_SCENE, snapshotName: "story.json", argument: "story-flow-preview",
  })
}

export function createGodotStagePreview({ gameRoot, godotBin, assetsRoot }) {
  return createPreviewLauncher({
    gameRoot, godotBin: resolveGodotBinary(godotBin), scene: EFFECT_SCENE, snapshotName: "stage.json",
    argument: "studio-stage-preview", assetsRoot,
  })
}

// 特效预览：快照内嵌图集，无需 --studio-assets-root。
export function createGodotEffectPreview({ gameRoot, godotBin }) {
  return createPreviewLauncher({
    gameRoot, godotBin: resolveGodotBinary(godotBin), scene: EFFECT_SCENE, snapshotName: "effect.json",
    argument: "studio-effect-preview",
  })
}

// 启动期解析本机 Godot 可执行文件：显式配置（.env GODOT_BIN）优先；
// 未配置且 PATH 上无 godot 时，macOS 识别常见 .app 安装路径；都找不到则
// 兜底 "godot"（由 spawn 报 ENOENT，转成可读 503）。只读不写，不改用户环境。
export function resolveGodotBinary(godotBin) {
  if (godotBin) return godotBin
  const separator = process.platform === "win32" ? ";" : ":"
  const pathDirectories = (process.env.PATH ?? "").split(separator)
  if (pathDirectories.some((directory) => directory && existsSync(join(directory, "godot")))) return "godot"
  if (process.platform === "darwin" && existsSync(MACOS_GODOT_APP)) return MACOS_GODOT_APP
  return "godot"
}

function createPreviewLauncher({ gameRoot, godotBin, scene, snapshotName, argument, assetsRoot, mapsRoot }) {
  return async function launchPreview(document, projectId, { cutscene } = {}) {
    if (!existsSync(join(gameRoot, "project.godot")) || !existsSync(join(gameRoot, scene.slice("res://".length)))) {
      throw new Error("找不到 Godot 工程或预览场景，请检查 STUDIO_GAME_ROOT。")
    }
    if (scene === BATTLE_SCENE && document.id === "amber_city") {
      // 长短墙共用基础模型，旅店等复用暖石阶镇模型，按实际模型目录检查。
      const buildings = join(gameRoot, "assets/buildings")
      const models = (await readdir(buildings, { withFileTypes: true }))
        .filter(entry => entry.isDirectory() && /^(ac_|amber_)/.test(entry.name))
        .map(entry => join(buildings, entry.name, "model.glb"))
      await ensureModelImports(gameRoot, godotBin, models)
    }
    const directory = await mkdtemp(join(tmpdir(), "studio-godot-preview-"))
    const snapshot = join(directory, snapshotName)
    const cleanup = () => rm(directory, { recursive: true, force: true })
    try {
      const extraArgs = []
      if (typeof cutscene === "string" && cutscene) extraArgs.push("--cutscene=" + cutscene)
      if (mapsRoot && projectId) extraArgs.push("--studio-balance=" + resolve(mapsRoot, projectId, "balance.json"))
      if (mapsRoot && projectId && scene === BATTLE_SCENE) extraArgs.push("--studio-maps=" + resolve(mapsRoot, projectId, "maps"))
      if (assetsRoot && projectId) {
        const files = {}
        for (const asset of readLibrary(assetsRoot, projectId).assets) {
          for (const [, entry] of sourceEntries(asset)) {
            const path = sourcePath(assetsRoot, projectId, entry)
            if (path && entry.sha256) files[entry.sha256] = resolve(path)
          }
        }
        await writeFile(join(directory, "sources.json"), JSON.stringify(files), { mode: 0o600 })
        extraArgs.push("--studio-assets-root=" + directory)
      }
      if (argument === "studio-world-map-preview") {
        const chapters = []
        for (const { battlefield, ...chapter } of document.chapters) {
          const path = join(directory, `level-${chapters.length}.json`)
          await writeFile(path, JSON.stringify(battlefield), { mode: 0o600 })
          chapters.push({ ...chapter, path })
        }
        document = { ...document, chapters }
      }
      await writeFile(snapshot, JSON.stringify(document), { mode: 0o600 })
      const child = spawn(godotBin || "godot", [
        "--path", gameRoot, scene, "--", `--${argument}=${snapshot}`, ...extraArgs,
      ], { cwd: gameRoot, detached: true, stdio: "ignore" })
      child.once("exit", () => void cleanup().catch((error) => console.warn(error.message)))
      await once(child, "spawn")
      child.unref()
    } catch (error) {
      await cleanup()
      if (error.code === "ENOENT" || error.code === "EACCES") {
        throw new Error("无法启动 Godot，请检查 PATH 或在 .env 中设置 GODOT_BIN。", { cause: error })
      }
      throw error
    }
  }
}
