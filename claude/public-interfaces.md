# 跨模块接口

## 地图文档

工作台先校验并保存文档，Godot 再解析为运行时数据。字段有变更时同时查表中两端、同名 `.d.mts` 声明、发布链路和[对应测试](testing-and-quality.md)。

| 字段或资源 | Web 入口 | 游戏入口 | 关键语义 |
| --- | --- | --- | --- |
| 格网、单位、胜利条件与增援 | [battlefield.mjs](../game-archive/shared/battlefield.mjs) | [battlefield_loader.gd](../game/scripts/core/battlefield_loader.gd) | `rows` 或 `map` 表达地形，单位、增援和建筑各受格位约束 |
| 建筑、占地与旋转 | [footprint.mjs](../game-archive/shared/footprint.mjs) | [building_layout.gd](../game/scripts/core/building_layout.gd) | 逻辑占地和美术尺寸分离，见[建筑](../docs/building_assets.md) |
| `portals` | [portal.mjs](../game-archive/shared/portal.mjs) | [scene_portals.gd](../game/scripts/core/scene_portals.gd) | `to.map` 引用目标文档 ID。仅场景地图启用，见[出入口](../docs/scene_portals.md) |
| `cutscenes` | [cutscene.mjs](../game-archive/shared/cutscene.mjs) | [cutscene_script.gd](../game/scripts/story/cutscene_script.gd) | 角色绑定、触发与步骤，见[地图剧场](../docs/map_cutscenes.md) |
| 世界地图 | [worldMap.mjs](../game-archive/shared/worldMap.mjs) | [campaign_world_map.gd](../game/scripts/campaign/campaign_world_map.gd) | 坐标和关卡引用由地图提供，解锁由战役判断 |
| `supports` | [supports.mjs](../game-archive/server/supports.mjs) | [support_graph.gd](../game/scripts/campaign/support_graph.gd) | 区分项目关系图和玩家档中的进度 |

`portals` 与 `cutscenes` 在 Web 端严格校验。游戏端遇到坏入口、坏剧场或坏步骤时告警并丢弃对应内容。加载成功仍需核对数据是否被保留。

## 跨场景调用

- [SceneArgs](../game/scripts/scenes/scene_args.gd) 的 `enter_project(project_id)` 暂存 ID 并切到 Game，切换失败即清空。`battle_args` 传递战场数据和返回上下文。
- [CampaignSession](../game/scripts/campaign/campaign_session.gd) 的 `load_scene_map` 读取已安装战役。`track_town_quest`、`town_quest_action`、`available_supports`、`finish_support` 处理支线和关系。`prepare_battle` 与 `settle_battle` 跨越场景，参见[出征事务](../docs/campaign_loop.md)。
- [GameSession](../game/scripts/scenes/game_session.gd) 的 `prepare_entry`、`prepare_entry_for` 和 `reset_battlefield` 服务独立战场。冒险出征传空 `save_identity`。
- 发布、下载和本机读取见[来源对照](../docs/archive_flow.md)。通用内容 SDK 的公开方法见[调用顺序](../game/addons/game_content_sdk/claude/public-interfaces.md)。
