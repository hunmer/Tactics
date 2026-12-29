import { readLibrary } from "./assets.mjs"
import { sourceEntries, sourcePath } from "./asset-files.mjs"
import { beginDebugCapture } from "./debug-capture.mjs"
import { spawn } from "node:child_process"
import { once } from "node:events"
import { existsSync, lstatSync, readdirSync } from "node:fs"
import { mkdtemp, rm, writeFile } from "node:fs/promises"
import { tmpdir } from "node:os"
import { join, resolve } from "node:path"
import { fileURLToPath } from "node:url"

const ARCHIVE_ROOT = fileURLToPath(new URL("../", import.meta.url))
const BATTLE_SCENE = "res://scenes/Battle.tscn"
const STORY_SCENE = "res://scenes/StoryFlowPreview.tscn"
const EFFECT_SCENE = "res://scenes/test/ImmersiveStagePreview.tscn"
const MACOS_GODOT_APP = "/Applications/Godot.app/Contents/MacOS/Godot"

export function resolveGodotProject(directory = "..") {
  const root = resolve(ARCHIVE_ROOT, directory || "..")
  const nested = join(root, "game")
  return !existsSync(join(root, "project.godot")) && existsSync(join(nested, "project.godot")) ? nested : root
}

const prepLayouts = [
  "prep", "prep_deployment", "prep_inventory", "prep_warehouse", "prep_equipment", "shop", "skilltree", "settings",
].map(name => "res://ui/layouts/" + name + ".tscn")

export function listGodotScenes(gameRoot) {
  if (!existsSync(join(gameRoot, "project.godot"))) return []
  const scenes = []
  function visit(directory, prefix) {
    for (const entry of readdirSync(directory, { withFileTypes: true })) {
      if (entry.name.startsWith(".") || entry.name.includes("\\")) continue
      const path = prefix + entry.name
      if (entry.isDirectory()) visit(join(directory, entry.name), path + "/")
      else if (entry.isFile() && /\.t?scn$/i.test(path)) scenes.push(path)
    }
  }
  // 保留原有 scenes 相对路径，其他目录用完整资源路径避免重名。
  for (const folder of ["scenes", "tests", "ui"]) {
    const root = join(gameRoot, folder)
    try {
      if (lstatSync(root, { throwIfNoEntry: false })?.isDirectory()) visit(root, folder === "scenes" ? "" : "res://" + folder + "/")
    } catch {
      // 单个目录不可读时仍展示其他目录。
    }
  }
  return scenes.sort()
}

export async function openGodotScene(gameRoot, godotBin, scene, editor) {
  const scenes = listGodotScenes(gameRoot)
  if (!scenes.includes(scene)) return false
  const args = ["--path", gameRoot]
  if (editor) args.push("--editor")
  if (!editor && scene.startsWith("res://ui/")) {
    const preview = prepLayouts.includes(scene) ? "test/PrepPreview.tscn" : "test/LayoutPreview.tscn"
    if (!scenes.includes(preview)) return false
    args.push("res://scenes/" + preview, "--", "--preview-layout=" + scene)
  } else {
    args.push(scene.startsWith("res://") ? scene : "res://scenes/" + scene)
    if (!editor) args.push("--", "--test-scene")
  }
  const child = spawn(resolveGodotBinary(godotBin), args, { cwd: gameRoot, detached: true, stdio: "ignore" })
  await once(child, "spawn")
  child.unref()
  return true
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

export function createGodotStoryPreview({ gameRoot, godotBin, assetsRoot }) {
  return createPreviewLauncher({
    gameRoot, godotBin, assetsRoot, scene: STORY_SCENE, snapshotName: "story.json", argument: "story-flow-preview",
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

export async function writePreviewSources(directory, assetsRoot, projectId) {
  const files = {}
  for (const asset of readLibrary(assetsRoot, projectId).assets) {
    for (const [, entry] of sourceEntries(asset)) {
      const path = sourcePath(assetsRoot, projectId, entry)
      if (path && entry.sha256) files[entry.sha256] = resolve(path)
    }
  }
  await writeFile(join(directory, "sources.json"), JSON.stringify(files), { mode: 0o600, flag: "wx" })
}

function createPreviewLauncher({ gameRoot, godotBin, scene, snapshotName, argument, assetsRoot, mapsRoot }) {
  return async function launchPreview(document, projectId, { cutscene } = {}) {
    if (!existsSync(join(gameRoot, "project.godot")) || !existsSync(join(gameRoot, scene.slice("res://".length)))) {
      throw new Error("找不到 Godot 工程或预览场景，请检查 STUDIO_GAME_ROOT。")
    }
    const directory = await mkdtemp(join(tmpdir(), "studio-godot-preview-"))
    const snapshot = join(directory, snapshotName)
    const cleanup = () => rm(directory, { recursive: true, force: true })
    let capture
    try {
      const extraArgs = []
      if (scene === STORY_SCENE) extraArgs.push("--test-bgm")
      if (typeof cutscene === "string" && cutscene) extraArgs.push("--cutscene=" + cutscene)
      if (mapsRoot && projectId) extraArgs.push("--studio-balance=" + resolve(mapsRoot, projectId, "balance.json"))
      if (mapsRoot && projectId && scene === BATTLE_SCENE) extraArgs.push("--studio-maps=" + resolve(mapsRoot, projectId, "maps"))
      if (assetsRoot && projectId) {
        await writePreviewSources(directory, assetsRoot, projectId)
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
      capture = beginDebugCapture(projectId, directory)
      if (capture) extraArgs.push("--studio-debug-capture=" + directory)
      const child = spawn(godotBin || "godot", [
        "--path", gameRoot, scene, "--", `--${argument}=${snapshot}`, ...extraArgs,
      ], { cwd: gameRoot, detached: true, stdio: "ignore" })
      child.once("exit", (code, signal) => {
        capture?.finish(code, signal)
        void cleanup().catch((error) => console.warn(error.message))
      })
      await once(child, "spawn")
      child.unref()
    } catch (error) {
      capture?.cancel()
      await cleanup()
      if (error.code === "ENOENT" || error.code === "EACCES") {
        throw new Error("无法启动 Godot，请检查 PATH 或在 .env 中设置 GODOT_BIN。", { cause: error })
      }
      throw error
    }
  }
}
