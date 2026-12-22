# 代码自检报告

> 2026-12-22 增量更新（HEAD `5c778bf`；行数/文件数实测刷新，**函数数与复用计数仍为 2026-12-15 grep 口径**〔`scripts/`+`ui/`，--include='*.gd'〕，未重测）。

## 结构与职责

- 战棋装配层 `scripts/scenes/battle.gd` **2969 行**（上轮 2806，12-15 时 134 函数）：持续增长，仍是最大观察项。增长来源：功能拆分流回接（sprite/history/settlement/story 四流已独立但装配层引用接线继续加厚）、SRPG HUD 接线、章回剧情幕、热重载、骑乘行动接线。**继续拆分候选**：battle_story_flow 接线簇、演出编排 await 链下沉 turn_director。
- `scripts/campaign/campaign_session.gd` **1770 行**（上轮 1678，12-15 时 52 函数）：live_reload 出征态原子交接、结算收据接入后增长。`_settle_win` 簇仍是最重函数群（battle_settlement_flow 已分流战斗侧，campaign 侧抽取建议保留在 roadmap）。
- `game-archive/server/app.mjs` 装配 55 路由模块（+balance 数值平衡）——模块化良好，每模块自带 .test.mjs。
- 子域消长：scripts/ **204 .gd**（上轮 189）——12-22 增量：iso（+9：天空/天气/河流三件套/装饰动物/建筑模型/unit_status_fx）、scenes（+3：世界地图×2/建筑样板）、campaign（+1：campaign_world_map）、characters（+2：骑乘/换装）、ui_gallery（+3）。
- Godot↔网页双端 schema 收敛在 `game-archive/shared/`（**15 模块**：battlefield/block_layout/dialogue/stages/storyGraph/terrainColors/aiBatch/paging/battle_skill/skill_area/weapon/pixel_effect/footprint/skill_icons/**worldMap**），**改字段必两边同步**——仍是头号跨端一致性风险点。
- **双对话格式并行**（graph nodes vs 幕/lines）与 **SDK/legacy 双通道**是两处「并行态」设计——迁移期约定各自契约锁定（story sidecar / legacy_gate 契约），收尾前勿再开第三条。

## 重复与一致性

- `battle_action_resolver.gd`：battle.gd / automation / 契约测试三方共享结算内核——**勿在 srpg_battle_adapter / battle_ui_* 里复写结算公式**（预测一律走 CombatSystem/SkillSystem.preview）。
- 装备：EquipmentDataScript 单一权威（7 文件消费）；双口径（buff=base+stat_bonus；容量=base+装备）已由 buff_system / weapons / campaign_roster 三消费方一行委托。
- 建筑：BuildingLayout 4 文件消费（loader/renderer/game-archive 导入链）；占用/重叠校验勿另写。
- UI 装配三链：`ui/theme/component_theme.gd`（token，50 文件消费）→ `scripts/ui/ui_theme.gd`（58 文件消费）→ Pixel* 组件 / SrpgUi 工厂（SRPG 视图）。**新 UI 禁绕过三链直建控件**（ui_contract 静态扫描兜底）。
- studio：seed_content_resolver 14 文件消费——**内容解析勿旁路**（勿在业务层直接读 seed JSON）；SDK 侧资源读取只走 ContentSdk 资源 API（LRU）。
- 语音双轨与 pixelfx 播放都挂 battle_sfx / pixel_fx_player 单点，勿在演出层另起播放入口。

## 可复用资产（写新功能前先查）

| 资产 | 位置 | 复用计数 | 说明 |
| --- | --- | --- | --- |
| Pixel* 组件库 | `ui/components/` 27 件 | ui_factory 28 文件消费 | 六薄容器 + 全套控件；新界面首选 |
| SRPG 子库 | `ui/srpg/` 27 .gd | SrpgUi 多文件 | 全幅 HUD/预测/头像/魔法阵 + 对话视图 + 换装整备（story_captions 复用） |
| token 体系 | `ui/theme/component_theme.gd` | 50 文件 | DESIGN.md 唯一实现 |
| ui_theme | `scripts/ui/ui_theme.gd` | 58 文件 | 业务层取值入口 |
| 结算内核 | `scripts/battle/battle_action_resolver.gd` | 3 链路 | 一切行动结算 |
| 增援内核 | `scripts/core/reinforcement_spawner.gd` | 双链路 | battle.gd + automation |
| 装备权威 | `scripts/core/equipment.gd` | 7 文件 | 四槽/双口径 |
| 建筑校验 | `scripts/core/building_layout.gd` | 4 文件 | 占用/重叠唯一实现 |
| 图标四目录 | `scripts/core/*_icons.gd` | 多处 | 稳定 ID + DEFAULT 兜底模式 |
| studio 客户端 | `scripts/studio/` | resolver 14 文件 | 下载/安装/seed 解析/live 热重载全链 |
| 内容 SDK | `addons/game_content_sdk/` | demo + studio | manifest v2/验签/缓存/监听，通用可移植 |
| 共享 schema | `game-archive/shared/*.mjs` | 前后端 | 15 模块 |
| 自动模拟框架 | `addons/godot_autosim` + `game/tools/` | battle CLI | adapter+bot+runner+report |
| 契约测试骨架 | `game/tests/*_contract.gd` | 126 契约 | SceneTree + push_error + quit(1) 模式 |

## 复用守则（6 条，沿用并更新）

1. 新 UI 先找 Pixel* / SrpgUi；没有再评估加组件，**绝不裸建 Control 样式**。
2. 战斗数值/判定只写在 resolver + systems；adapter/UI 只翻译展示。
3. 装备/建筑/图标规则只在对应单一权威文件改。
4. 跨端 schema 改动先改 shared/*.mjs 再改两端消费方，跑各自测试。
5. 素材/内容 ID 永不重排；迁移只变字节来源（asset_entity_migration 先例）。
6. 测试优先复用契约骨架与 autosim 框架，不自建 runner。
