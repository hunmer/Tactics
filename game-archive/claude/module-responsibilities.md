# 工作台模块

| 入口 | 职责 |
| --- | --- |
| [地图](../src/features/maps/MapWorkspace.tsx) · [编辑状态](../src/features/maps/useMapEditor.ts) · [三维视图](../src/features/maps/map3d/) | 实体、地形块和交互，含[落点](../src/features/maps/portalLanding.ts)与[剧场](../src/features/maps/CutscenePanel.tsx) |
| [故事](../src/features/story/StoryWorkspace.tsx) · [关系](../src/features/story/SupportWorkspace.tsx) | 章回流程和项目关系图，见[跨端接口](../../claude/public-interfaces.md) |
| [素材](../src/features/assets/AssetEditorWorkspace.tsx) · [骑乘](../src/features/assets/editor/OutfitTab.tsx) | 预览使用插件的骑乘帧，坐骑 ID 对应 [RidingFrames](../../game/scripts/characters/riding_frames.gd) |
| [建筑同步](../server/city-sync.mjs) · [缩略图](../server/map-photo.mjs) · [地图存储](../server/map-storage.mjs) | 地图草稿与派生数据 |
| [战役](../server/releases.mjs) · [通用内容](../server/content_routes.mjs) | 两条独立分发路径，见[发布流程](../../docs/archive_flow.md) |
