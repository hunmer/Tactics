# 编辑、校验与发布

| 功能 | 维护位置 |
| --- | --- |
| 地图编辑 | [MapWorkspace](../src/features/maps/MapWorkspace.tsx) 与 [useMapEditor](../src/features/maps/useMapEditor.ts) 组织状态。[map3d](../src/features/maps/map3d/) 管理实体、地形块和交互 |
| 房门 | [PortalPanel](../src/features/maps/PortalPanel.tsx) 编辑数据，[PortalLandingPicker](../src/features/maps/PortalLandingPicker.tsx) 选格，[portalLanding](../src/features/maps/portalLanding.ts) 检查目标地形和占用 |
| 剧场 | [CutscenePanel](../src/features/maps/CutscenePanel.tsx) 编辑演出。[双端接口表](../../claude/public-interfaces.md) 列出出入口与剧场校验位置 |
| 剧情与关系 | [StoryWorkspace](../src/features/story/StoryWorkspace.tsx)、[SupportWorkspace](../src/features/story/SupportWorkspace.tsx)、[关系图校验](../server/supports.mjs) |
| 素材与坐骑 | [AssetEditorWorkspace](../src/features/assets/AssetEditorWorkspace.tsx) 提供分类，[OutfitTab](../src/features/assets/editor/OutfitTab.tsx) 选择骑手、坐骑和动作。预览使用插件的 `riding.json` 和 `riding_special.json`，坐骑 ID 与 [RidingFrames](../../game/scripts/characters/riding_frames.gd) 对齐 |
| 建筑与地图缩略图 | [city-sync.mjs](../server/city-sync.mjs) 同步建筑，[map-photo.mjs](../server/map-photo.mjs) 组织地图快照渲染 |
| 草稿与发布 | [map-storage.mjs](../server/map-storage.mjs) 保存地图，[levels.mjs](../server/levels.mjs) 合并关卡，[releases.mjs](../server/releases.mjs) 发布战役，[live-sync.mjs](../server/live-sync.mjs) 构建实时视图 |

通用内容分发的 [content_routes.mjs](../server/content_routes.mjs) 与战棋战役 API 分开。下载、存档和离线导入见[发布流程](../../docs/archive_flow.md)。
