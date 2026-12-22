# 常见问题（FAQ）

> 按主题排列；定位路径相对仓库根。2026-12-15 增量更新（SDK/live 热重载/章回剧情/小镇/pixelfx/技能扩容入册）。

### Q1：这项目现在是什么形态？
Godot 4.7 单体战棋游戏：**冒险模式**（营地/小镇/关卡/商店/装备/出征结算，主入口 `Campaign.tscn`）消费**战棋战斗**；战场 JSON 由 **game-archive 网页端**（地图/关卡/战役编辑器）产出，经 `battlefield_loader.gd` 加载。世界生态子系统（main.gd/无限地形/ecology/animals）已整体删除；旧 Godot 内地图编辑器同步移除。详见 `overview.md`。

### Q2：battle.gd / campaign_session.gd 还能继续拆吗？
两者是"装配层 + 能力模块"形态（battle.gd 2969 行；campaign_session.gd 1770 行）：battle.gd 已拆出功能四流（`battle/sprite_flow・history_flow・settlement_flow・story_flow`），难度已拆 `campaign_difficulty`。仍可按同法继续抽（见 roadmap 与 `report.md`）。约定不变：新能力先进模块再挂装配层。

### Q3：怎么加 / 打开一个 JSON 战场？
两条路：① 手写 JSON（schema 见 `public-interfaces.md`——`rows` 是顶层字段，可选 `victory`/`reinforcements`；样例参考 `tests/victory_conditions_contract.gd` 等内联夹具；`BattlefieldLoader` 唯一权威校验）；② **game-archive 网页编辑器**画图导出/发布安装（启动与数据根见 `claude/dependencies-and-config.md`；流程 `game-archive/README.md`）。用户目录战场放 `user://battlefields/`（内置 `data/battlefields/` 已清空，仅 README）。

### Q4：视角怎么旋转？为什么只有 4 个角度？
`Z`/`Q`/`←` 逆时针、`X`/`→`（战斗中 `E`）顺时针、`R` 复位视角、`F` 复位缩放。3D 正交下旋转只动 Camera3D。只有 4 个正交角度（0/90/180/270，`isometric_view.gd SUPPORTED_ANGLES`）——素材逐角度验收仅过四视角，其余角度有地形拼缝，勿放开连续角度。

### Q5：改了代码，dbg_restart / 运行态还是旧行为？
Godot 编辑器脚本缓存坑：`dbg_restart` 不会重新编译脚本。改代码后删 `game/.godot/editor` 并重启编辑器（纯 headless/文档改动无需）。详见 `conventions.md`。

### Q6：统一测试入口与当前基线？
`python tools/run_contracts.py`（manifest **118 契约 + 5 探针**；`--test/--group/--changed/--all/--jobs/--godot/--backend`；Windows 需 `--godot` 显式传路径）。**2026-12-15 Windows 基线 pass 105 / fail 10 / env-skip 3**（fail 清单与摘要见 `testing-and-quality.md`）。单契约：`godot --headless --path game --script res://tests/<name>_contract.gd`（Windows godot 在 `D:/Godot/`，console 版 stdout 全缓冲，看退出码）。战棋自测 `scenes/SkillTest.tscn`。

### Q7：确定性 / 快照测试挂了，先查什么？
是否动了确定性 RNG/哈希/量化逻辑，或重排了内容 manifest / 改了稳定 ID / 用文件路径当种子——这些是"存档/世界契约"。地形/素材类契约用固化 SHA-256 快照检测回归，改确定性必挂。详见 `conventions.md` + `data-model.md`。

### Q8：`story/` 目录的内容能直接用吗？
**不能**。`story/`（21 篇）是目标态设计 bible，运行时事实是 `game/data/` 的 professions/skills/items/equipment JSON + studio 安装的战役内容（内置 `campaign.json` 已退役，见 `docs/chapter_registry.md`）。实现 story 内容时按规划改 `data/` 或工作台内容，勿混用。差距矩阵见 `docs/gameplay_gap.md`，推进顺序见 `docs/roadmap.md`（功能级目标态另见根 `roadmap/` 16 篇）。注意区分：`scripts/story/`（章回剧情幕代码）与 `story/`（设计文档）是两回事。

### Q9：项目有数据库 / 后端 / 网络吗？
游戏本体无后端。磁盘持久化：`user://settings.cfg`、`campaign_saves/`（冒险档案）、`battle_saves/`（战旗存档）、`battlefields/`（game-archive 导入）、`custom_assets/`（素材 blob）。**game-archive 是本仓库自带的本地网页服务**（Node，端口 4318，数据根在用户数据目录）；Godot 通过 `scripts/studio/studio_client.gd` REST 拉取内容（离线有 local_sync 缓存）。进程间：breakpoint_mcp loopback 调试桥（9080/9081）。

### Q10：战棋与 TS 源的对应关系？
战棋脚本顶部注释普遍标注对应 TS 源（迁移自 phaserjs），但 TS 源不在本仓库。本仓库游戏本体是纯 GDScript；game-archive 是 TypeScript/Node。

### Q11：UI 组件库有几套？新界面用哪套？
三层：① `ui/components/` **27 个 Pixel\* 组件** + 6 薄容器 + `component_theme.gd`（token 唯一实现，规范 `DESIGN.md`）；② `ui/srpg/` 27 .gd SRPG 子库（全幅 HUD/预测/头像/魔法阵，`SrpgUi` 工厂装配，views 已并入；story_captions_overlay 复用其对话视图；+wardrobe_dialog 换装整备）；③ 老式 battle_ui 仍在迁移中。新界面一律走 ①②，禁裸数字样式/自建 StyleBox/绝对定位/横向滚动。画廊 F6（`scenes/UIComponentGallery.tscn`）。

### Q12：为什么 F5 直接进了上次的场景？
`game/config/startup.cfg`：`auto_open_last_scene=true` 时从 Game.tscn 直跳 `last_scene`（当前 `Campaign.tscn`，随最近运行漂移；SkillTest/UIComponentGallery 默认排除）。`--battlefield`/`--reset-battle` 命令行优先。详见 `docs/startup_config.md`。

### Q13：怎么无头跑一场战斗 / 做自动化回归？
`godot --headless --path game --script res://tools/battle_cli.gd -- --scenario res://tests/fixtures/battle_scenarios/quick_duel.json [--seed N] [--out DIR]`。产物 events.jsonl/result.json/summary.txt；退出码 0-4。批量走 `tools/run_simulations.gd`（godot_autosim 框架）。手册 `docs/battle_automation.md`。

### Q14：战斗进度存在哪？会互相覆盖吗？
`user://battle_saves/`，每战旗独立档案（身份 `bf:res|user/<id>`，文件名=身份+sha1 前缀）。完整行动边界 `GameSession.commit()` 落盘，tmp+bak 原子写，损坏自动回退。`--reset-battle[=id]` 只重置目标档案。冷启动 Game.tscn 自动续玩最近战旗。

### Q15：怎么给战场配胜利条件 / 增援？
战场 JSON 顶层可选：`victory: {type: "rout"|"defend_turns"|"seize", turns?: N}`（缺省 rout）；`reinforcements: [{turn: N≥1, units: [...], positions: [...]}]`。运行时由 `TurnManager.check_victory` 与 `ReinforcementSpawner.spawn_due` 消费。样例见 `tests/victory_conditions_contract.gd` / `reinforcement_contract.gd` 内联夹具。

### Q16：冒险模式的存档和结算怎么工作？
权威文档 `docs/campaign_loop.md`：出征 `prepare_battle` 先落盘快照+attempt 再进战斗；`settle_battle(token)` 幂等；掉落独立 RNG（种子=战场 id+令牌）；商店先落盘后内存；限购周期=通关数。验证 `tests/campaign_contract.gd` 等。

### Q17：建筑素材（四方向精灵图）的契约？
`docs/building_assets.md`：4:1 横排 sheet（four_directions），帧选择 `posmod(camera_quadrant - rotation, 4)`；占用格由 `BuildingLayout.footprint_cells()` 派生，占用/重叠校验只走 BuildingLayout。内置 `medieval_watchtower`/`spacious_house`（`assets/buildings/*/recipe.json`）；示例场景走 tests 夹具与 `building_layout` 契约。

### Q18：技能图鉴 / 物品装备图标怎么配？
均走稳定 iconId + DEFAULT 兜底模式：skill `'01'..'53'`→`skill_icons.gd`；items `'01'..'08'`→`item_icons.gd`→`assets/ui/items/`；equipment `'01'..'11'`→`equipment_icons.gd`→`assets/ui/equipment/`。**ID 永不重排**，未知 ID 回退默认+warning。契约 skill_icons/item_icons/equipment_icons。

### Q19：装备加成怎么算？HP/MP 为什么和战斗面板对不上？
双口径：战斗 buff = `base + EquipmentData.stat_bonus`；**HP/MP 容量 = base + 装备、不含 buff**（`capacity_hp/mp`）。规则只改 `core/equipment.gd`（EquipmentDataScript 单一权威）。契约 equipment/equipment_integration。

### Q20：沉浸舞台（ImmersiveStage）关了会影响战斗吗？
不会。纯表现增强（`scenes/ImmersiveStage.tscn` + `battle/immersive_stage.gd`，`Settings.battle_immersive_presentation` 开关）；结算永远在 `battle_action_resolver.gd`。交接 `handoff/immersive-battle-presentation.md`。

### Q21：SRPG 那套大 HUD 是什么？和 Pixel* 什么关系？
`ui/srpg/` 14 件 + `battle/srpg_battle_adapter.gd`：SRPG 风全幅战场 HUD（小地图/头像/预测面板/魔法阵/环形头像），仍用 component_theme token（素材源 `game/srpg-ui-prototype/assets/`）。adapter 只做**只读翻译**（预测一律走 CombatSystem/SkillSystem.preview，不伪造行动序）。契约 srpg_ui / srpg_ui_integration。

### Q22：网页编辑器做的地图怎么进游戏？
game-archive 编辑保存 → **发布 release**（StudioProjects 屏下载/安装）或本地同步 → `load_installed_chapter` 进战斗；开发期可用 live 热重载直连（见 Q26）。战场 JSON 也可放 `user://battlefields/` 由 `--battlefield` 参数 / Game.tscn 列表进入。REST 契约出处 `plans/game-archive-execution-plan.md` §4。

### Q23：角色立绘从哪来？
LibTV CLI 生成流水线（`docs/character_portraits.md`）：立绘 PNG 走 game-archive 媒体库 → studio release → `scripts/studio/unit_visual.gd` 在战斗单位上呈现；对话系统（`data/dialogue/` + `battle/studio_dialogue_overlay.gd` + DialogueDemo 场景）消费同一来源。

### Q24：runner 告警"盘上存在但 manifest 缺少"是怎么回事？
`tools/run_contracts.py` diff `tests/*_contract.gd` 与 manifest `contracts[]` 名字集合。当前 manifest 126 契约 + 5 探针；旧契约已随子系统删除清理，新契约随 SDK/live/剧情/小镇/环境演出/骑乘大量新增。若出现缺录项 = 不进默认跑也不进 `--changed` 闭包，建议补录 manifest（init-project 只写文档不动 manifest）。

### Q25：godot MCP 工具怎么用不了（tool not found）？
工具默认不在工具表里（连接已配置、注入模式「按会话启用」）。用前 `mcp_connector_session_tools` preview-activate → activate（connectionKey `json-godot`）。`tool not found` ≠ 没装 MCP。自检 `find_symbol` + `runtime_get_monitors`。295 工具地图与激活配方见 `rules/godot-tools-map.md`，流程见 `rules/mcp-debugging.md`。**未激活不允许改用 bash 跑 godot 替代。**

### Q26：内容 SDK 与 legacy 双通道是什么关系？热重载怎么开？
`addons/game_content_sdk`（自研通用 SDK：manifest v2 + RSA 验签 + blob 缓存）与 `scripts/studio/studio_local_sync`（legacy 原位读取）**同一数字版结果一致、坏哈希均拒**；`studio_legacy_gate` 按项目切换（`docs/studio_legacy_gate.md`，验收 `docs/content_sdk_acceptance.md`）。热重载三段式：live_diff 识别有效变化 → live_watcher 清单代次 → 空闲确认后 prepare/commit_live_reload 原子换出征态；开关 `user://studio_projects.cfg [development] battle_hot_reload`。

### Q27：章回剧情幕 / 小镇对话 / 角色语音的现状？
章回剧情：`scripts/story/` + `data/story_bindings.json` 显式绑定（captions 不进 release），幕标记落 `<存档stem>.story.json` sidecar；预览 `scenes/StoryFlowPreview.tscn`。小镇：campaign_town 自由漫步棋盘 + 居民条件气泡（数据=素材档案【对话】组 level/map 条件）。角色语音：battle_sfx 双轨 + `assets/audio/voice/voice_registry.json`（seed-audio 日语 16 槽位）接入中，`.ogg` 尚未全部落盘。pixelfx 命中特效：game-archive 烘焙图集 → pixel_effect_library → pixel_fx_player（`docs/lumina_effects.md`，演示 `scenes/LuminaGlade.tscn`）。

### Q28：骑乘 / 换装改了角色属性吗？数据在哪？
都不改数值。骑乘：`characters/riding_frames.gd` + `data/riding_frames.json`（与 game-archive 工坊共用 128px 图集坐标，每方向连续三行=坐骑/前景/远腿遮罩）；**上下坐骑是战棋行动**（同步地形范围与回退状态），外观在整备/城镇/战斗三处一致；契约 battle_mount/riding_frames。换装：`characters/outfit_frames.gd` + `data/outfit_frames.json`（18 职业 338 帧）插件图层按需合成；**外观键只用于渲染**，角色身份（语音/立绘）仍按 unit 身份；网页端 OutfitTab 编辑，导入 `tools/import_outfits.py` 等。

### Q29：世界地图的解锁状态存在哪？
不在地图数据里。`campaign/campaign_world_map.gd` 只解析坐标（shared/worldMap.mjs 归一化 0..1）与关卡引用，**解锁状态由当前战役提供**（campaign_config/campaign_session）；旅行逻辑在 `scenes/world_map_travel.gd`（WorldMap.tscn）；网页端 WorldMapEditor 编辑地图本体。

### Q30：战场上的云、河、动物会不会影响战斗随机流？
不会。battle_sky（云鸟以战场 XZ 为坐标，相机只改变看到的天空）/river_course·falls·reflections（每次生成水面计算一次，RG=流向/视觉深度、B=顶面序号+1 陆地为零）/map_animal 装饰动物均为纯表现：**不注册战斗单位、不消耗战斗随机数**（map_animal 只与建筑共享占格表）。数值平衡另见 game-archive balance 工作台（server/balance.mjs 与 professions.json 联动校验）。
