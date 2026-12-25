# 按改动定位代码

下表中的 Godot 目录相对 `game/scripts/`。查看具体文件和对应测试可打开[功能图谱](../docs/feature_map.html)。

| 要改什么 | 先看哪里 | 需要保持的边界 |
| --- | --- | --- |
| 选择项目、恢复战役 | `scenes/campaign_main.gd`、`scenes/game_entry.gd`、`scenes/studio_projects.gd`、`campaign/campaign_project.gd` | 项目绑定成功后再切换存档目录，详见[读档路径](../docs/archive_flow.md) |
| 战役与进度 | `campaign/campaign_session.gd`、`campaign/campaign_profiles.gd` | 会话管理当前档案，档案模块统一主备选择与出征快照，详见[存档职责](../game/claude/module-responsibilities.md#冒险档案) |
| 装备与整备 | `campaign/campaign_equipment.gd`、`core/equipment.gd` | 装卸、补领、转职及队伍配置在副本中完成，由会话统一提交 |
| 战役热重载 | `campaign/campaign_live_reload.gd`、`battle/battle_hot_reload.gd` | 库存副本用于重部署，候选就绪后才提交，见[热重载事务](../docs/campaign_loop.md#战役热重载) |
| 战役结算 | `campaign/campaign_settlement.gd` | 准备胜利收据与存档副本，令牌、落盘、战败和撤退恢复由会话处理 |
| 商店与武器交易 | `campaign/shop_catalog.gd`、`campaign/campaign_trade.gd` | 货架校验和交易计算分开，落盘与通知由会话统一处理，见[冒险存档](../docs/campaign_loop.md) |
| 章节与世界地图 | `campaign/campaign_route.gd`、`campaign_world_map.gd`、`scenes/world_map*.gd` | 流程决定进度，地图表达坐标与可达关卡 |
| 漫步、支线、关系 | `scenes/campaign_town.gd`、`scenes/town_*.gd`、`campaign/town_sidequests.gd`、`campaign/support_graph.gd` | NPC 交互由场景发起，持久变更交会话 |
| 地图与建筑 | `core/battlefield_loader.gd`、`block_layout.gd`、`building_layout.gd`、`scene_portals.gd` | 格位校验独立于建筑贴图和镜头 |
| 玩家移动与撤销 | `battle/battle_movement.gd` | 子菜单返回时保留移动，顶层取消恢复站位、朝向与骑乘状态 |
| 战斗行动 | `battle/turn_director.gd`、`battle/battle_action_execution.gd` | 敌方和托管共用行动分发，剧情与演出由执行模块串联 |
| 战斗规则 | `core/` 定义，`systems/` 计算，`battle/battle_action_resolver.gd` 应用 | 预览、表现和自动化共用规则 |
| 战场编排 | `scenes/battle.gd`、`battle/battle_startup.gd` | 开场与首回合由启动模块调度，行动交接、回溯、对白与演出各有脚本，见[游戏职责](../game/claude/module-responsibilities.md) |
| 植被与灯光 | `iso/battle_vegetation.gd`、`iso/battle_lighting.gd` | 复用全场风力、天气与时钟，在区块内生成草丛、落叶与斜光，见[环境接入](../docs/lumina_effects.md#植被与灯光) |
| 水面与倒影 | `iso/battle_water.gd`、`iso/river_reflections.gd` | 流向和瀑布参考邻块边界，倒影只索引当前块的水格 |
| 画面、角色、音频 | `iso/`、`characters/`、`audio/`、`game/shaders/`（仓库相对） | 装饰动物不参与战斗，换装不改属性 |
| 内容传输与适配 | `studio/` 及 [SDK](../game/addons/game_content_sdk/CLAUDE.md) | SDK 负责通用传输与缓存，战棋适配层检查关卡和素材 |
| 地图、素材与发布工具 | [工作台模块](../game-archive/claude/module-responsibilities.md) | 浏览器、服务端和 Godot 共用字段约定，独立校验 |
