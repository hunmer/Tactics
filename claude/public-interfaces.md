# 跨端接口

从根目录运行 `node --test game-archive/test/content_interfaces.test.mjs`。设置 `GODOT` 后，工作台把真实数据交给游戏端解析。Web 保存严格拒绝坏字段，游戏加载会丢弃坏条目，单看加载成功可能漏掉整步演出。

| 边界 | 工作台 | 游戏 |
| --- | --- | --- |
| 格网、单位和建筑 | [战场](../game-archive/shared/battlefield.mjs) · [占地](../game-archive/shared/footprint.mjs) | [加载器](../game/scripts/core/battlefield_loader.gd) · [逻辑占地](../game/scripts/core/building_layout.gd) |
| [房门](../docs/scene_portals.md)与[剧场](../docs/map_cutscenes.md) | [房门](../game-archive/shared/portal.mjs) · [剧场类型](../game-archive/shared/cutscene.d.mts) | [房门](../game/scripts/core/scene_portals.gd) · [剧场](../game/scripts/story/cutscene_script.gd) |
| 地图坐标与剧情关系 | [世界地图](../game-archive/shared/worldMap.mjs) · [关系图](../game-archive/server/supports.mjs) | [解锁](../game/scripts/campaign/campaign_world_map.gd) · [关系进度](../game/scripts/campaign/support_graph.gd) |

[SceneArgs](../game/scripts/scenes/scene_args.gd) 传项目 ID 和返回上下文。[冒险](../docs/campaign_loop.md)持有出征令牌，进入[独立战场处理层](../game/scripts/scenes/game_session.gd)时留空 `save_identity`，避免写入独立续玩记录。[发布与读取](../docs/archive_flow.md)另查。
