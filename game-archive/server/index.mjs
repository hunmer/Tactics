import { mkdirSync, watch } from "node:fs"
import { defaultAssetsRoot, readLibrary } from "./assets.mjs"
import { defaultMapsRoot } from "./maps.mjs"
import { FIXED_PROJECT_ID } from "../game-paths.mjs"
import { homedir } from "node:os"
import { once } from "node:events"
import { resolve } from "node:path"
import { fileURLToPath } from "node:url"
import { createApp } from "./app.mjs"
import { defaultDatabasePath } from "./data-root.mjs"
import { seedBuiltinContent } from "./seed-builtin.mjs"
import { resolveGodotProject } from "./godot-preview.mjs"

try {
  process.loadEnvFile(fileURLToPath(new URL("../.env", import.meta.url)))
} catch (error) {
  if (error.code !== "ENOENT") throw error
}

// STUDIO_DATABASE：绝对路径原样；相对路径相对 .env 所在目录（即 game-archive/ 根）
// 解析——这样 .env 里的相对数据目录可以随仓库同步，与启动时 cwd 无关。
const serverRoot = fileURLToPath(new URL("..", import.meta.url))
const resolveFromRoot = (value) => resolve(serverRoot, value)
const database = process.env.STUDIO_DATABASE
  ? resolveFromRoot(process.env.STUDIO_DATABASE)
  : defaultDatabasePath()
const gameRoot = resolveGodotProject(process.env.STUDIO_GAME_ROOT)
// 种子内容根（建筑/角色图集字节源）：默认固定档案下的 content/，可注入覆盖。
const mapsRoot = process.env.STUDIO_MAPS_ROOT ? resolveFromRoot(process.env.STUDIO_MAPS_ROOT) : defaultMapsRoot(database)
const assetsRoot = process.env.STUDIO_ASSETS_ROOT ? resolveFromRoot(process.env.STUDIO_ASSETS_ROOT) : defaultAssetsRoot(database)
const seedContentRoot = process.env.STUDIO_SEED_CONTENT
  ? resolveFromRoot(process.env.STUDIO_SEED_CONTENT)
  : resolve(mapsRoot, FIXED_PROJECT_ID, "content")
const app = createApp({
  database,
  gameRoot,
  godotBin: process.env.GODOT_BIN,
  webRoot: fileURLToPath(new URL("../dist", import.meta.url)),
  mapsRoot,
  seedTerrainRoot: resolve(mapsRoot, FIXED_PROJECT_ID, "terrain"),
  releasesRoot: process.env.STUDIO_RELEASES_ROOT?.trim() ? resolveFromRoot(process.env.STUDIO_RELEASES_ROOT.trim()) : resolve(homedir(), ".tactics/studio/releases"),
  assetsRoot,
  // 外部编辑器插件根：STUDIO_PLUGINS_ROOT 覆盖；默认 <database 同级>/plugins/。
  pluginsRoot: process.env.STUDIO_PLUGINS_ROOT ? resolve(process.env.STUDIO_PLUGINS_ROOT) : undefined,
  // 内置媒体目录与播种同根：STUDIO_SEED_CONTENT 覆盖时媒体清单随之切换。
  ...(seedContentRoot ? { seedContentRoot } : {}),
  // local（默认）零鉴权；accounts 启用 Bearer 账号与作者/协作者权限（见 access.mjs）。
  access: process.env.STUDIO_ACCESS ?? "local",
})
const port = Number(process.env.STUDIO_PORT ?? 4318)

const server = app.listen(port, "127.0.0.1")
app.projectChanges.attach(server)
await once(server, "listening")
console.log(`游戏档案管理运行于 http://127.0.0.1:${server.address().port}`)

// 内置内容播种（默认关闭；设 STUDIO_SEED_BUILTIN=1 显式开启）：
// 内容权威已迁至仓库内 game_data/（随 git 分发），启动播种不再默认执行，
// 避免每次重启把已删除的内置战场/关卡补回来。开启时仍幂等 —
// 固定档案已存在即整体跳过，用户编辑永不覆盖；产物落在本服务
// 的权威目录（releasesRoot），Godot 本地同步直接原位读取。
if (process.env.STUDIO_SEED_BUILTIN === "1") {
  const seeded = await seedBuiltinContent({
    baseUrl: `http://127.0.0.1:${server.address().port}`,
    gameRoot,
    ...(seedContentRoot ? { contentRoot: seedContentRoot } : {}),
    log: (message) => console.log(`[seed] ${message}`),
  })
  if (seeded.error) {
    console.error(`[seed] 内置档案播种失败: ${seeded.error}`)
  } else if (seeded.seeded) {
    console.log(`[seed] 内置档案就绪: 战役 v${seeded.campaignVersion}`)
  }
}

// 启动自愈：按当前草稿重建实时本地视图（固定档案跳过播种的旧库也能立即生效；
// 失败仅告警，发布目录不受影响）。
try {
  app.live.rebuildAll()
} catch (error) {
  console.warn(`[live] 启动重建实时视图失败: ${error.message}`)
}

// 资源管理器保存或原子替换原件后，同步索引和本机预览。发布版本保持不变。
mkdirSync(mapsRoot, { recursive: true })
const pending = new Map()
const watcher = watch(mapsRoot, { recursive: true, persistent: false }, (_, filename) => {
  const [projectId, folder] = (filename ?? "").split(/[\\/]/)
  if (!["content", "terrain"].includes(folder) || !/^[a-f0-9-]{36}$/i.test(projectId) || /\.(tmp|json)$/.test(filename)) return
  clearTimeout(pending.get(projectId))
  pending.set(projectId, setTimeout(() => {
    pending.delete(projectId)
    try {
      readLibrary(assetsRoot, projectId, true)
      app.live.rebuild(projectId)
    } catch (error) {
      console.warn("刷新素材失败", projectId, error.message)
    }
  }, 350))
})
watcher.on("error", error => console.warn("素材目录监听失败", error.message))
server.once("close", () => {
  watcher.close()
  for (const timer of pending.values()) clearTimeout(timer)
})
