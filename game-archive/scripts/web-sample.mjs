/** Compile the two playable chapters using the same archive code as Studio releases. */
import { readFileSync, writeFileSync, mkdirSync } from "node:fs"
import { join, dirname, resolve } from "node:path"
import { createHash } from "node:crypto"
import { REPO_ROOT } from "../game-paths.mjs"
import { readMapEnvelope, mapPath } from "../server/map-storage.mjs"
import { compileLevel, readLevelEnvelope, levelPath } from "../server/levels.mjs"
import { inspectBattlefield } from "../shared/battlefield.mjs"
import { activeBalance } from "../server/balance.mjs"
import { archiveSkillTable } from "../shared/battle_skill.mjs"
import { readLibrary } from "../server/assets.mjs"
import { validateProjectContent } from "../server/project-content.mjs"
import { buildCampaignDocument, collectReleaseDependencies, planAssetFiles, publishedDocument } from "../server/releases.mjs"
import { execFileSync } from "node:child_process"
import { resolveProjectVideo } from "../server/resource-tree.mjs"
import { packOpening } from "../server/story.mjs"

const output = resolve(process.argv[2])
const data = join(REPO_ROOT, "game-archive/game_data")
const projects = join(data, "projects")
const assetsRoot = join(data, "assets")
const json = path => JSON.parse(readFileSync(path, "utf8"))
const bindings = json(join(REPO_ROOT, "game/data/story_bindings.json"))
const projectId = bindings.ch01.project_id
const root = join(projects, projectId)
const source = json(join(root, "story.json")).document.flows
const flows = ["ch00", "ch01", "ch02"].map(id => source.find(f => f.id === id))
flows[2].transitions = []
const story = packOpening(projects, join(data, "resources"), projectId, assetsRoot, flows)
if (story.error) throw Error(story.error)
const entries = [], documents = [], levels = [], files = []
function write(group, path, bytes) {
  if (!/^[a-zA-Z0-9_./-]+$/.test(path) || path.split("/").includes("..")) throw Error(path)
  const dest = join(output, group, "web_data", path)
  mkdirSync(dirname(dest), {recursive:true})
  writeFileSync(dest, bytes)
}
function register(group, path, bytes) {
  write(group, path, bytes)
  const sha256 = createHash("sha256").update(bytes).digest("hex")
  files.push({path, sha256, size:bytes.length, media_type:"application/json"})
}
for (const flow of flows.slice(1)) {
  const [levelId] = bindings[flow.id].level_ids
  const level = readLevelEnvelope(levelPath(projects, projectId, levelId)).document
  if (!level.published || !flow.nodes.some(n => n.kind === "map" && n.refId === level.mapId)) throw Error(flow.id)
  const map = readMapEnvelope(mapPath(projects, projectId, level.mapId))
  const doc = compileLevel(map.document, level)
  inspectBattlefield(doc)
  documents.push(doc)
  entries.push({levelId, mapId:level.mapId, name:level.name, rewards:level.rewards})
}
const campaign = buildCampaignDocument(entries)
campaign.opening = story.opening
const battlePacks = {}, owners = new Map(), library = new Map()
function assetPlan(assets) {
  const plan = planAssetFiles({assetsRoot, projectId, assets, baseFiles:[], updatedMs:0})
  if (plan.error) throw Error(plan.error)
  return plan
}
for (const [i, level] of campaign.levels.entries()) {
  const group = "battle_" + flows[i+1].id
  battlePacks[level.id] = group
  const dependencies = collectReleaseDependencies(assetsRoot, projectId, [documents[i]])
  if (dependencies.error) throw Error(dependencies.error)
  for (const [id,asset] of dependencies.assets) library.set(id,asset)
  for (const file of assetPlan(dependencies.assets).files) {
    owners.set(file.path, owners.has(file.path) ? "battle_common" : group)
  }
  levels.push({path:level.source, mapId:entries[i].mapId, id:level.id})
  register("base", level.source, Buffer.from(JSON.stringify(publishedDocument(documents[i], dependencies.assets))))
}
// Keep one complete descriptor library. Only the referenced bytes travel with each map.
const plan = assetPlan(library)
const assetBytes = new Map(plan.blobs.map(b => [b.sha256, b.bytes]))
for (const f of plan.files) {
  const owner = f.path === "assets/library.json" ? "battle_common" : owners.get(f.path)
  if (!owner) throw Error("Unassigned battle asset: " + f.path)
  write(owner, f.path, assetBytes.get(f.sha256))
}
const storyBytes = new Map(story.blobs.map(b => [b.sha256, b.bytes]))
for (const f of story.files) {
  const flow = flows.find(g => g.nodes.some(n => n.kind === "video" && story.opening.videos[n.refId] === f.path))
  // Web 模板无法加载桌面解码扩展，仅在构建样章时转换，不回写项目资源。
  let bytes = storyBytes.get(f.sha256)
  if (f.mediaType === "video/mp4") {
    const refs = Object.keys(story.opening.videos).filter(id => story.opening.videos[id] === f.path)
    const source = resolveProjectVideo(join(data, "resources"), projectId, refs[0])
    bytes = execFileSync("ffmpeg", ["-v", "error", "-i", source, "-c:v", "libtheora", "-q:v", "7",
      "-c:a", "libvorbis", "-f", "ogv", "pipe:1"], { maxBuffer: 512 * 1024 * 1024 })
    f.sha256 = createHash("sha256").update(bytes).digest("hex")
    f.path = `campaign/videos/${f.sha256}.ogv`
    f.size = bytes.length
    f.mediaType = "video/ogg"
    for (const id of refs) story.opening.videos[id] = f.path
  }
  write(flow?.id ?? "cast", f.path, bytes)
  files.push(f)
}
const content = {}
const skills = archiveSkillTable(readLibrary(assetsRoot, projectId))
const professions = activeBalance(projects, projectId)
if (skills) content.skills = skills
if (professions) content.professions = professions
const result = validateProjectContent(content)
if (!result.ok) throw Error(JSON.stringify(result.errors))
const installed = {
  kind:"campaign", ok:true, server_id:"web-sample", project_id:projectId, version:"1",
  version_dir:"res://web_data", campaign_document:campaign, content_snapshot:result.snapshot,
  manifest:{levels, files, requires:["user_assets.v1"]}, battle_packs:battlePacks,
}
write("base", "sample.json", JSON.stringify(installed))
