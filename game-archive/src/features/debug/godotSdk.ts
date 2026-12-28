import { getAsset, previewAssetInGodot, requestJson } from "../assets/api"
import { getWorldMap, previewWorldMapInGodot } from "../assets/worldMapApi"
import { getMap, previewMapInGodot } from "../maps/api"
import type { BattlefieldDocument } from "../maps/shared"
import { difficulties, difficultyView, type Difficulty } from "../maps/unitDifficulty"
import { getStory, playStoryFlow } from "../story/api"
import { isDebugPngDataUrl } from "../../../shared/debugPng.mjs"
import { movieRouteGraph, type MovieRouteGraph } from "../../../shared/movieRoute.mjs"
import { studioFetch } from "../../studioFetch.mjs"

type Step = { index: number; op: "camera" | "follow" | "say"; focus?: string; actor?: string; text?: string; line?: number }
interface Catalog {
  godotScenes: string[]
  maps: {
    id: string
    name: string
    revision: number
    formations: Difficulty[]
    walk: boolean
    cutscenes: { id: string; title?: string; steps: Step[] }[]
  }[]
  assets: { id: string; name: string; kind: "effect" | "stage" }[]
  live: boolean
}

export type DebugTarget = { key: string; label: string; description?: string } & (
  | { kind: "godotScene"; scene: string }
  | { kind: "autoBattle"; mapId: string; revision: number; difficulty: Difficulty }
  | { kind: "battle" | "walk" | "cutscene"; mapId: string; revision: number; difficulty?: Difficulty; cutscene?: string }
  | { kind: "replay"; mapId: string; revision: number; cutscene: string; steps: Step[] }
  | { kind: "replay"; flowId: string; revision: number; nodeId: string; chapterId: string; sceneId: string; lineCount: number }
  | { kind: "flow"; flowId: string; revision: number; nodeId?: never; graph: MovieRouteGraph }
  | { kind: "scene" | "video"; flowId: string; revision: number; nodeId: string }
  | { kind: "world"; image: string; pointsVersion?: string; startIndex?: number }
  | { kind: "effect" | "stage" | "outcome" | "frameStep"; assetId: string }
  | { kind: "live" | "portals" | "branches" | "diff" | "media" }
)
export const outcomes = { critical: "暴击", block: "格挡", dodge: "闪避" }
export type DebugOptions = { seed?: number; outcome?: keyof typeof outcomes; start?: number; editor?: boolean }
export type DebugReport = { summary: string; issues: number; details: string[]; battleMapImage?: string }
export type PreviewState = { status: "running" | "closed" | "failed"; error?: string; dataUrl?: string; captureError?: string }
export type DebugList = { targets: DebugTarget[]; issues: string[] }
export type LiveReport = { version: "live"; levelCount: number }
export type DebugMovie = {
  id: string
  title: string
  phase: "recording" | "encoding" | "verifying" | "done" | "failed"
  frames: number
  fps: number
  resolution: "1280x800" | "1920x1080"
  audio: boolean
  route?: string[]
  bytes?: number
  error?: string
  expiresAt?: number
}
export type MovieOptions = Pick<DebugOptions, "start"> & Partial<Pick<DebugMovie, "resolution" | "audio" | "route">>

const sceneDescriptions: Record<string, string> = {
  "res://ui/components/pixel_panel.tscn": "像素面板 · 示例预览",
  "res://ui/layouts/action_slot.tscn": "行动栏技能槽 · 示例预览",
  "res://ui/layouts/battle_actions.tscn": "战斗行动指令 · 示例预览",
  "res://ui/layouts/battle_banner.tscn": "胜负横幅 · 示例预览",
  "res://ui/layouts/battle_intel.tscn": "战场情报 · 示例预览",
  "res://ui/layouts/battle_menu.tscn": "战斗菜单 · 示例预览",
  "res://ui/layouts/battle_objectives.tscn": "战斗胜利与失败条件 · 示例预览",
  "res://ui/layouts/battle_picker.tscn": "战斗目标选择 · 示例预览",
  "res://ui/layouts/battle_preferences.tscn": "战斗托管偏好 · 示例预览",
  "res://ui/layouts/battle_preview.tscn": "战斗预测卡片 · 示例预览",
  "res://ui/layouts/battle_sidebar.tscn": "战场侧栏 · 示例预览",
  "res://ui/layouts/battle_skill.tscn": "战技说明 · 示例预览",
  "res://ui/layouts/battle_story_stage.tscn": "战斗剧情舞台 · 示例预览",
  "res://ui/layouts/battle_toast.tscn": "战斗提示 · 示例预览",
  "res://ui/layouts/battle_trade.tscn": "背包交换 · 示例预览",
  "res://ui/layouts/boss_card.tscn": "首领登场卡片 · 示例预览",
  "res://ui/layouts/button_paper.tscn": "按钮纸张底纹 · 示例预览",
  "res://ui/layouts/campaign_equipment.tscn": "营地装备 · 示例预览",
  "res://ui/layouts/campaign_hub.tscn": "战役基地 · 示例预览",
  "res://ui/layouts/campaign_levels.tscn": "战役关卡选择 · 示例预览",
  "res://ui/layouts/campaign_save_select.tscn": "战役存档选择 · 示例预览",
  "res://ui/layouts/campaign_shop.tscn": "营地商店 · 示例预览",
  "res://ui/layouts/command_tag.tscn": "快捷指令标签 · 示例预览",
  "res://ui/layouts/critical_portrait.tscn": "暴击立绘 · 示例预览",
  "res://ui/layouts/dialogue.tscn": "剧情对话 · 示例预览",
  "res://ui/layouts/footer_button.tscn": "底部操作按钮 · 示例预览",
  "res://ui/layouts/forecast.tscn": "战斗预测与血量 · 示例预览",
  "res://ui/layouts/fps.tscn": "帧率显示 · 示例预览",
  "res://ui/layouts/frame.tscn": "通用边框 · 示例预览",
  "res://ui/layouts/game_ui_sample.tscn": "游戏组件样例 · 示例预览",
  "res://ui/layouts/gradient_heading.tscn": "渐变标题 · 示例预览",
  "res://ui/layouts/hint_ribbon.tscn": "提示飘带 · 示例预览",
  "res://ui/layouts/immersive_hud.tscn": "沉浸战斗状态栏 · 示例预览",
  "res://ui/layouts/info_row.tscn": "任务进度信息 · 示例预览",
  "res://ui/layouts/item_panel.tscn": "物品面板 · 示例预览",
  "res://ui/layouts/key_prompt.tscn": "按键提示 · 示例预览",
  "res://ui/layouts/level_up.tscn": "角色升级 · 示例预览",
  "res://ui/layouts/level_up_badge.tscn": "升级徽章 · 示例预览",
  "res://ui/layouts/lily_meter.tscn": "百合状态条 · 示例预览",
  "res://ui/layouts/lily_meter_sample.tscn": "百合生命与魔力条 · 示例预览",
  "res://ui/layouts/modal.tscn": "确认弹窗 · 示例预览",
  "res://ui/layouts/new_adventure.tscn": "新建冒险与难度选择 · 示例预览",
  "res://ui/layouts/node_portrait.tscn": "节点头像 · 示例预览",
  "res://ui/layouts/ornament_meter.tscn": "花饰状态条 · 示例预览",
  "res://ui/layouts/ornament_meter_sample.tscn": "花饰生命与魔力条 · 示例预览",
  "res://ui/layouts/ornament_title.tscn": "花饰标题 · 示例预览",
  "res://ui/layouts/paper_border.tscn": "纸张花边 · 示例预览",
  "res://ui/layouts/pixel_modal.tscn": "像素确认弹窗 · 示例预览",
  "res://ui/layouts/prep_promotion.tscn": "整备转职分支 · 示例预览",
  "res://ui/layouts/prep_weapon_rank.tscn": "武器熟练度 · 示例预览",
  "res://ui/layouts/reload_corner.tscn": "热更新角标 · 示例预览",
  "res://ui/layouts/reload_prompt.tscn": "热更新提示 · 示例预览",
  "res://ui/layouts/resource_meter.tscn": "资源与生命条 · 示例预览",
  "res://ui/layouts/result_banner.tscn": "结算横幅 · 示例预览",
  "res://ui/layouts/results.tscn": "战斗结算与奖励 · 示例预览",
  "res://ui/layouts/saves.tscn": "冒险存档 · 示例预览",
  "res://ui/layouts/skilltree_attribute.tscn": "技能树属性变化 · 示例预览",
  "res://ui/layouts/star_moon_portrait.tscn": "星月头像 · 示例预览",
  "res://ui/layouts/story_background.tscn": "剧情背景 · 示例预览",
  "res://ui/layouts/studio.tscn": "工作室项目 · 示例预览",
  "res://ui/layouts/title.tscn": "标题主菜单 · 示例预览",
  "res://ui/layouts/town_environment.tscn": "城镇天气与时间 · 示例预览",
  "res://ui/layouts/town_hint.tscn": "城镇操作提示 · 示例预览",
  "res://ui/layouts/town_journal.tscn": "城镇任务日志 · 示例预览",
  "res://ui/layouts/town_letterbox.tscn": "城镇电影黑边 · 示例预览",
  "res://ui/layouts/town_shortcuts.tscn": "城镇快捷菜单 · 示例预览",
  "res://ui/layouts/town_tracker.tscn": "城镇任务追踪 · 示例预览",
  "res://ui/layouts/turn_card.tscn": "回合顺序卡片 · 示例预览",
  "res://ui/layouts/tutorial.tscn": "新手教学 · 示例预览",
  "res://ui/layouts/tutorial_tip.tscn": "教学提示 · 示例预览",
  "res://ui/layouts/uikit.tscn": "界面组件库 · 示例预览",
  "res://ui/layouts/unit_detail.tscn": "单位详情 · 示例预览",
  "res://ui/layouts/unit_detail_entry.tscn": "单位技能条目 · 示例预览",
  "res://ui/layouts/wardrobe.tscn": "换装与坐骑队列 · 示例预览",
  "res://ui/layouts/worldmap.tscn": "世界地图 · 示例预览",
  "res://ui/layouts/prep_deployment.tscn": "编队配置 · 直接打开示例地图，选择队员、移动和换位。",
  "res://ui/layouts/prep.tscn": "战前整备 · 查看角色名册、职业和装备。",
  "res://ui/layouts/prep_inventory.tscn": "整备背包 · 查看物品与装备。",
  "res://ui/layouts/prep_warehouse.tscn": "整备仓库 · 查看公共物品并试用丢弃操作。",
  "res://ui/layouts/prep_equipment.tscn": "装备与换装 · 打开整备外观选择面板。",
  "res://ui/layouts/shop.tscn": "整备商店 · 预览买卖物品。",
  "res://ui/layouts/skilltree.tscn": "技能树 · 查看队员星盘。",
  "res://ui/layouts/settings.tscn": "设置 · 从整备页进入游戏设置。",
  "res://tests/level_up_visual_probe.tscn": "升级弹窗 · 预览连续升级和属性变化。",
  "res://tests/studio_visual_probe.tscn": "工作室素材 · 预览单位、立绘和舞台背景。",
  "res://tests/live_visual_probe.tscn": "战场热更新 · 查看换图提示与角标。",
  "res://tests/live_visual_capture.tscn": "自动记录战场热更新画面。",
  "res://tests/flat_rotation_probe.tscn": "地形旋转渲染测试。",
  "Battle.tscn": "进入战棋战场，检查部署、移动和回合战斗。",
  "BattleHud.tscn": "查看战场上的单位信息和行动菜单。",
  "BattleResult.tscn": "查看胜负条件、战斗结算和奖励演出。",
  "BattleSettings.tscn": "调整战场显示和镜头偏好。",
  "BattleStage.tscn": "查看战斗舞台的背景、光影和环境特效。",
  "Campaign.tscn": "从冒险存档进入基地、商店和关卡选择。",
  "Game.tscn": "恢复所选工作室项目，进入游戏主菜单。",
  "ImmersiveStage.tscn": "查看沉浸式交锋中的站位、连击和反击演出。",
  "LoadingScreen.tscn": "查看场景切换时的加载界面和动画。",
  "StoryFlowPreview.tscn": "播放工作台传入的剧情流程，检查对话和转场。",
  "StudioProjects.tscn": "下载或同步工作室项目，查看本地安装记录。",
  "WorldMap.tscn": "浏览世界地图，从地点标注进入剧情。",
  "test/BuildingSample.tscn": "在独立的室外样板中查看建筑模型。",
  "test/ImmersiveStagePreview.tscn": "预览舞台背景、参战角色和技能特效。",
  "test/LayoutPreview.tscn": "查看示例单位详情。其他布局可从 UI 布局列表直接运行。",
  "test/PrepPreview.tscn": "预览战前整备，切换队员、调整装备和编队，不写入玩家存档。",
  "test/FontTest.tscn": "字体测试 · 输入文字，对比像素字体与系统字体在不同缩放比例下的采样效果。",
  "test/SkillTest.tscn": "自动检查技能、物品、魔力消耗和冷却规则。",
  "test/UIComponentGallery.tscn": "体验按钮、卡片、输入框等基础组件的交互。",
  "test/gameuicomponentgallery.tscn": "查看战棋游戏界面的标题、提示条和属性图标。",
}

function catalogTargets(catalog: Catalog) {
  const targets: DebugTarget[] = [
    { kind: "portals", key: "portals", label: "全部地图" },
    { kind: "branches", key: "branches", label: "全部章节与流程" },
    { kind: "media", key: "media", label: "地图、关卡、剧情与素材库" },
  ]
  for (const scene of catalog.godotScenes ?? []) {
    targets.push({
      kind: "godotScene", key: "godot:" + scene, label: scene, scene,
      description: sceneDescriptions[scene] ?? (scene.startsWith("res://ui/") ? "UI 布局 · 示例预览"
        : scene.startsWith("res://tests/") ? "Godot 测试场景" : "Godot 工程场景"),
    })
  }
  for (const { id: mapId, revision, name, formations, walk, cutscenes } of catalog.maps) {
    for (const difficulty of formations) {
      const label = formations.length === 1 && difficulty === "veteran" ? name : `${name} · ${difficulties[difficulty]}阵容`
      targets.push({ kind: "battle", key: `battle:${mapId}:${difficulty}`, label, mapId, revision, difficulty })
      targets.push({ kind: "autoBattle", key: `ai:${mapId}:${difficulty}`, label, mapId, revision, difficulty })
    }
    if (walk) targets.push({ kind: "walk", key: `walk:${mapId}`, label: name, mapId, revision })
    for (const { id, title, steps } of cutscenes) {
      const label = `${name} · ${title || id}`
      targets.push({ kind: "cutscene", key: `cutscene:${mapId}:${id}`, label, mapId, revision, cutscene: id })
      if (steps.length) targets.push({ kind: "replay", key: `step:${mapId}:${id}`, label: "剧场 · " + label, mapId, revision, cutscene: id, steps })
    }
  }
  for (const { kind, id, name } of catalog.assets) {
    targets.push({ kind, key: `${kind}:${id}`, label: name || id, assetId: id })
    if (kind === "effect") {
      targets.push({ kind: "outcome", key: `outcome:${id}`, label: name || id, assetId: id })
      targets.push({ kind: "frameStep", key: `frameStep:${id}`, label: name || id, assetId: id })
    }
  }
  if (catalog.live) targets.push({ kind: "live", key: "live", label: "本机 live 快照" })
  if (catalog.live) targets.push({ kind: "diff", key: "diff", label: "当前草稿与本机 live 快照" })
  return targets
}

async function storyTargets(projectId: string) {
  const { document, source, revision } = await getStory(projectId)
  const scenes = new Map(source.chapters.flatMap(ch => ch.scenes.map(scene => [scene.id, { ...scene, chapterId: ch.id }] as const)))
  const targets: DebugTarget[] = []
  for (const flow of document.flows) {
    const { id: flowId, name, nodes } = flow
    if (!nodes.some(node => node.kind === "scene" || node.kind === "video")) continue
    targets.push({ kind: "flow", key: `flow:${flowId}`, label: name, flowId, revision, graph: movieRouteGraph(flow, source.chapters) })
    for (const { id: nodeId, kind, refId } of nodes) {
      if (kind !== "scene" && kind !== "video") continue
      const scene = kind === "scene" ? scenes.get(refId) : undefined
      const title = kind === "scene" ? scene?.title : refId.split("/").pop()
      const key = JSON.stringify([flowId, nodeId])
      const label = `${name} · ${title || refId}`
      targets.push({ kind, key, label, flowId, nodeId, revision })
      if (scene?.lineCount) targets.push({
        kind: "replay", key: "line:" + key, label: "对白 · " + label, flowId, nodeId, revision,
        sceneId: refId, chapterId: scene.chapterId, lineCount: scene.lineCount,
      })
    }
  }
  return targets
}

async function worldTargets(projectId: string): Promise<DebugTarget[]> {
  const { image, points, pointsVersion } = await getWorldMap(projectId)
  if (!image) return []
  const world = { kind: "world" as const, image, pointsVersion }
  return [
    { ...world, key: "world", label: "全图预览" },
    ...points.map(({ key, text, flowId, x, y }, i) => ({
      ...world, key: JSON.stringify(["world", key ?? [i, flowId, x, y]]), label: text || `标注 ${i + 1}`, startIndex: i,
    })),
  ]
}

/** 演示复用编辑器的预览协议，自动对战和只读检查返回报告。 */
export function createGodotDebugSdk(projectId: string) {
  const path = `/api/v1/projects/${encodeURIComponent(projectId)}/debug`
  async function list(): Promise<DebugList> {
    const [catalog, story, world] = await Promise.allSettled([
      requestJson<Catalog>(`${path}/catalog`), storyTargets(projectId), worldTargets(projectId),
    ])
    if (catalog.status === "rejected") throw catalog.reason
    const targets = catalogTargets(catalog.value)
    const issues: string[] = []
    for (const [name, result] of [["剧情", story], ["世界地图", world]] as const) {
      if (result.status === "fulfilled") targets.push(...result.value)
      else issues.push(`${name}读取失败，${result.reason.message}`)
    }
    return { targets, issues }
  }

  async function capture(id: string, signal?: AbortSignal) {
    const state = await requestJson<PreviewState>(`${path}/captures/${encodeURIComponent(id)}`, { signal, cache: "no-store" })
    if (!["running", "closed", "failed"].includes(state?.status)) throw new Error("未收到有效的预览状态。")
    if (state.dataUrl !== undefined && !isDebugPngDataUrl(state.dataUrl)) {
      return { ...state, dataUrl: undefined, captureError: "预览截图格式无效。" }
    }
    return state
  }

  async function exportMovie(target: DebugTarget, options: MovieOptions = {}, signal?: AbortSignal) {
    const { resolution, audio, route } = options
    if (route !== undefined && target.kind !== "flow") throw new Error("只有完整故事流程可以指定录制路线。")
    let body
    if (target.kind === "cutscene" || (target.kind === "replay" && "mapId" in target)) {
      const startStep = target.kind === "replay" ? options.start ?? target.steps[0].index : undefined
      body = { mapId: target.mapId, revision: target.revision, cutscene: target.cutscene, startStep }
    } else if ("flowId" in target) {
      const startLine = target.kind === "replay" ? options.start ?? 0 : undefined
      body = { flowId: target.flowId, revision: target.revision, nodeId: target.nodeId, startLine }
    } else {
      throw new Error("请选择可播放的剧情或镜头。")
    }
    return requestJson<DebugMovie>(`${path}/movies`, {
      method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ ...body, resolution, audio, route }), signal,
    })
  }

  function movieStatus(id?: string, signal?: AbortSignal) {
    return requestJson<DebugMovie | null>(`${path}/movies${id ? "/" + encodeURIComponent(id) : ""}`, { signal, cache: "no-store" })
  }

  async function downloadMovie(id: string, signal?: AbortSignal) {
    const response = await studioFetch(`${path}/movies/${encodeURIComponent(id)}/file`, { signal, cache: "no-store" })
    if (!response.ok) throw new Error((await response.json().catch(() => null))?.error ?? "视频下载失败，请重试。")
    const file = await response.blob()
    if (!file.size || file.type !== "video/mp4") throw new Error("没有收到有效的 MP4 文件。")
    return file
  }

  async function run(target: DebugTarget, signal?: AbortSignal, options: DebugOptions = {}, captureId?: string): Promise<void | LiveReport | DebugReport> {
    signal?.throwIfAborted()
    switch (target.kind) {
      case "godotScene":
        await requestJson(`${path}/scene`, {
          method: "POST", headers: { "Content-Type": "application/json" }, signal,
          body: JSON.stringify({ scene: target.scene, editor: options.editor ?? false }),
        })
        return
      case "autoBattle":
      case "portals":
      case "branches":
      case "diff":
      case "media": {
        const body = target.kind === "autoBattle"
          ? { mapId: target.mapId, revision: target.revision, difficulty: target.difficulty, seed: options.seed ?? 42 }
          : { kind: target.kind }
        const report = await requestJson<DebugReport>(`${path}/${target.kind === "autoBattle" ? "battle" : "report"}`, {
          method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body), signal,
        })
        if (typeof report?.summary !== "string" || !Number.isSafeInteger(report.issues) || report.issues < 0
          || !Array.isArray(report.details) || !report.details.every(s => typeof s === "string")) {
          throw new Error("未收到有效的检查报告。")
        }
        return report
      }
      case "replay":
      case "battle":
      case "walk":
      case "cutscene": {
        if ("flowId" in target) return playStoryFlow(projectId, target.revision, target.flowId, target.nodeId, options.start ?? 0, captureId)
        const map = await getMap(projectId, target.mapId, signal)
        signal?.throwIfAborted()
        if (map.revision !== target.revision) throw new Error("地图已更新，请刷新目标后重试。")
        const draft = difficultyView(map.document as BattlefieldDocument, target.kind === "battle" ? target.difficulty ?? "veteran" : "veteran")
        const step = target.kind === "replay" ? options.start ?? target.steps[0].index : undefined
        return previewMapInGodot(projectId, map.id, draft, target.kind === "battle" ? undefined : "scene", target.cutscene, step, captureId)
      }
      case "flow":
      case "scene":
      case "video":
        return playStoryFlow(projectId, target.revision, target.flowId, target.nodeId, undefined, captureId)
      case "world": {
        const world = await getWorldMap(projectId)
        signal?.throwIfAborted()
        if (world.image !== target.image || world.pointsVersion !== target.pointsVersion) {
          throw new Error("世界地图已更新，请刷新目标后重试。")
        }
        const points = world.points.map(p => ({ ...p, key: p.key ?? crypto.randomUUID() }))
        return previewWorldMapInGodot(projectId, points, target.startIndex === undefined ? undefined : points[target.startIndex].key, captureId)
      }
      case "effect":
      case "outcome":
      case "frameStep":
      case "stage": {
        const asset = await getAsset(projectId, target.assetId)
        signal?.throwIfAborted()
        if (asset.kind !== (target.kind === "stage" ? "stage" : "effect")) throw new Error("素材类型已变化，请刷新目标后重试。")
        if (target.kind === "outcome") return previewAssetInGodot(projectId, target.assetId, asset, { debugOutcome: options.outcome ?? "critical" }, captureId)
        if (target.kind === "frameStep") return previewAssetInGodot(projectId, target.assetId, asset, { debugFrameStep: true }, captureId)
        return previewAssetInGodot(projectId, target.assetId, asset, undefined, captureId)
      }
      case "live": {
        const report = await requestJson<LiveReport>(`${path}/check`, {
          method: "POST", headers: { "Content-Type": "application/json" }, body: "{}", signal,
        })
        if (report?.version !== "live" || !Number.isSafeInteger(report.levelCount) || report.levelCount < 1) {
          throw new Error("未收到有效的 live 校验报告。")
        }
        return report
      }
    }
  }
  return { list, run, capture, exportMovie, movieStatus, downloadMovie }
}
