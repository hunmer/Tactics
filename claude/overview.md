# 架构总览

Godot 4.7 等距回合制战棋。默认从 `Campaign.tscn` 进入冒险，`BattlefieldLoader` 读取固定 JSON 战场。归档前端（game-archive，Node 22 服务 + 网页）负责按群系生成和编辑地图、管理档案/关卡/剧情/发布，Godot 端通过 `scripts/studio/` 客户端下载并离线游玩发布内容。

> 2026-12 大重构后的形态：世界生态子系统（main.gd 装配层 + world/ecology/animals 模块）已整体移除，本项目收敛为**纯战棋 + 冒险模式 + game-archive 内容管线**三块。历史世界引擎描述只存在于 git 历史与旧 handoff 文档。

## 运行时形态（默认一局）

```
scenes/Campaign.tscn（project.godot 主场景）
  ├─ 存档选择屏（user://campaign_saves/ 多档案）
  ├─ 小镇 Hub（campaign_town）：自由漫步棋盘（只装配不开战斗），
  │   居民按素材身份打招呼（town_residents），条件对白气泡（town_bubbles，
  │   数据=角色素材【对话】组 level/map 条件）；支持骑乘八方向漫步
  ├─ 世界地图（2026-12-21 新增）：campaign_world_map 只解析坐标与关卡引用，
  │   解锁状态由当前战役提供；world_map/world_map_travel 棋盘化旅行
  ├─ 关卡列表（campaign_config 注入 + campaign_difficulties.json 难度预设；
  │   战前职业进化树：武器熟练度解锁五条转职路线 + 六个高级兵种）
  ├─ 营地商店（data/shop.json；金币购买，按通关数限购）
  ├─ 装备屏（campaign_equipment）：四槽 weapon/shield/staff/relic，
  │   data/equipment.json；equip/unequip 先落盘
  └─ 出征 → campaign_battle_bridge → SceneArgs.battle_args{campaign_token}
        → scenes/Battle.tscn（战棋 B2）→ 胜/负/弃 → CampaignSession.settle_battle
        → 首通/重复奖励 + loot_table 掉落 + 升级差分 level_ups → 回营地

战棋战斗（battle.gd 装配层 2969 行 + scripts/battle/ 44 文件：演出/拆分流/自动化）
  ├─ core/systems 纯逻辑：GridSystem / TurnManager / CombatSystem / 增援 / 胜利条件
  │   + facing_rules（背击）+ pincer_rules（夹击追击）+ EquipmentDataScript（装备四槽）
  ├─ battle.gd 功能拆分流（装配层瘦身）：battle_sprite_flow（sprite
  │   流水线）/ battle_history_flow（【记录】Tab 回退接线）/ battle_settlement_flow
  │   （campaign 结算收据+结果演出）/ battle_story_flow（章回剧情幕）/ battle_hot_reload
  ├─ 演出层：battle_presentation + turn_director + action_anim + immersive_camera
  │          + result_presentation + level_up_presentation + battle_fx（outline 飘字）
  │          + battle_backdrop + scenes/BattleStage.tscn（演出舞台，群系参数化）；
  │          沉浸战斗近战先跑至目标前再挥击并同步音效（2026-12-22）
  ├─ 像素命中特效（pixelfx）：game-archive 烘焙图集 →
  │          studio/pixel_effect_library 独立读取 → battle/pixel_fx_player 播放；
  │          LuminaGlade.tscn 演示；unit_status_fx 地图持续状态特效；
  │          19 个 battle_*.gdshader 环境特效（萤火/光柱/天气/落水/水洼/足迹…）
  ├─ 骑乘系统（2026-12-21 新增）：riding_frames 与工坊共用 128px 坐标，
  │          战马/飞龙八方向分层（坐骑/前景/远腿遮罩三行）；行动菜单上下坐骑、
  │          同步地形范围与回退状态；整备/城镇/战斗三处外观一致
  ├─ 换装系统（2026-12 新增）：outfit_frames 插件图层按需合成单帧
  │          （外观键只用于渲染，角色身份仍用于语音和立绘）；
  │          srpg/wardrobe_dialog 衣橱预览；18 职业 338 帧服装图层
  ├─ 角色语音（进行中）：battle_sfx 双轨（action/reaction）+
  │          assets/audio/voice/voice_registry.json（seed-audio 日语，16 槽位）
  ├─ 武器贴装：iso/weapon_visual 像素空间装备覆盖层（不动数值/源图集/法线）
  ├─ SRPG HUD：srpg_battle_adapter 只读模型适配 → ui/srpg 全幅 HUD（纯表现不结算）
  ├─ 双对话通道：studio_dialogue_overlay（graph nodes 格式）∥ story_captions_overlay
  │          （幕/lines 章回剧情，四类钩子：战前/回合/BOSS 接战/胜利后）
  ├─ 行动历史 BattleActionHistory（【记录】Tab，跨回合回退）
  └─ 战场渲染：BattlefieldRenderer + 建筑层（BuildingLayout/室内/遮挡/torch_block）
              + iso/battle_environment（一战一场风场）
              + 战场环境演出（battle_sky 云鸟/battle_weather_audio 天气音效/
                river_course·falls·reflections 河流/倒影/map_animal 装饰动物）
              + 参数化 3D 建筑模型（building_models 实景模型自行投影，
                四向图回退时恢复地基代理；屋顶深度视差/法线/夜间窗灯）

game-archive（Node 22.12 服务端 + Vite 网页，端口 4318）
  ├─ server/*.mjs 55 模块带测试：projects/maps/levels/story/stages/releases/
  │   media-library/resource-tree/access(权限)/live-sync/godot-preview/editor-plugins/
  │   seed*/content_publish(发布协议)/asset-files/map-storage/reveal/balance(数值平衡)
  ├─ shared/*.mjs：前后端共享 schema（battlefield/block_layout/dialogue/stages/
  │   storyGraph/terrainColors/aiBatch/paging + battle_skill/skill_area/weapon/
  │   pixel_effect/footprint/skill_icons + worldMap 世界地图坐标 schema），带 .d.mts 与测试
  ├─ tools/：pixelfx 五件套（bake/cues/import/skill-import/skills）+
  │   battle-skill-expansion（技能扩容 A/B 批）
  ├─ scripts/：参数化建筑结构配方（export-amber 暖石阶镇/export-village 松风村/
  │   export-house/fit-cedar 雪松校准）
  ├─ src/features/*：projects/maps/campaigns(DialogueEditor,levelLogic)/story/
  │   assets(编辑器 effectTimeline+playbackClock 特效时间轴、资源管理器、
  │   WorldMapEditor 世界地图、OutfitTab 换装图层)/balance(数值平衡工作台)/
  │   home/releases 网页端；maps 侧 torchBrush/map3d（torchMarkers/amberTown/animals）
  └─ 插件协议：iframe 隔离 + projectId 参数；srpg-map 为内置战旗地图编辑器插件

scripts/studio/（Godot 端 Studio 客户端，16 文件）
  studio_client（REST: catalog/releases manifest/blobs 三端点，blob 预取→同步安装）
  + studio_installer/studio_package/studio_manifest/studio_release_assets
  + seed_content_resolver/seed_content_pack（内置 seed 内容解析，14 文件消费）
  + studio_local_sync/studio_blob_cache/archive_paths
  + studio_dialogue/studio_unit_visual
  + 实时回路（2026-12 新增）：studio_live_diff（本关有效变化）/
  │   studio_live_watcher（清单代次监听）/ studio_legacy_gate（按项目回退开关）
  + pixel_effect_library（内置素材库独立读取，pixelfx 过渡层）
  + 战场热重载：battle_hot_reload（空闲确认→原子换出征态→整场景交接）

addons/game_content_sdk/（自研通用内容 SDK，14 .gd，零业务依赖）
  distribution（content_sdk 门面/manifest v2 协议/downloader 编排/store 盘上布局/
  transport HTTP）+ signature_verifier（RSA 纯 GDScript 验签）
  + storage（installer/blob_cache/manifest v1）+ transfer（http_client/zip_package）
  + providers/local_source（原位读取）+ development/manifest_watcher（代次监听）
  — SDK 迁移期与 studio_local_sync 并行（legacy_gate 按项目切换）；
  examples/content_sdk_demo 为独立演示客户端
```

## 三大子系统与内容

1. **战棋战斗子系统**：`scripts/core/`（纯逻辑 + 存档 codec/store + 增援 + 建筑/室内布局 + 装备四槽 + 技能/状态/物品/装备四图标目录 + professions.json 职业表）+ `scripts/systems/`（战斗结算 + AI 难度 ai_difficulty/ai_difficulty_scoring + 交换 + 背击/夹击 + item_system + attack_event）+ `scripts/iso/`（等距/3D 渲染 29 文件：渲染/舞台/武器贴装/风场/河流/天空/建筑模型）+ `scripts/battle/`（44 文件：演出/UI/自动化/出征桥/沉浸舞台/SRPG 适配/功能拆分流/pixelfx/章回幕）。地形材质表 `game/config/battlefield_materials.json`。技能池经 game-archive battle-skill-expansion 扩容（A 批 20 + B 批 32，`docs/battle_skill_expansion.md`）。旧 `scripts/editor/` 与 `game/map_editor.gd` 已删除——**战场编辑已整体迁至 game-archive 网页端**。
2. **冒险模式子系统（默认入口）**：`scripts/campaign/`（9 文件：CampaignSession autoload + 档案 codec/store + 关卡配置 campaign_config + 难度 campaign_difficulty + 队伍 roster + 商店目录 + srpg_campaign_adapter + **campaign_world_map 世界地图**）+ `scripts/scenes/campaign_*.gd`（营地 UI，共享取值格式化走 campaign_format）+ **小镇 Hub**（campaign_town/town_*：自由漫步 + 居民 + 气泡对话）+ **章回剧情**（scripts/story/ 5 文件：captions 解析/绑定表/loader/幕标记 sidecar + 战斗内四类钩子幕）+ **职业进化树**（战前六高级兵种分支预览与晋升，武器熟练度解锁）。权威文档 `docs/campaign_loop.md`：出征令牌 settle 一次、磁盘永远是安全态、掉落独立 RNG、限购周期=通关数。
3. **game-archive 内容管线子系统**：网页端编辑 → 发布 release（不可变 manifest + blob sha256）→ Godot `studio_projects.gd`（StudioProjects.tscn 工作室项目屏：下载/本地同步/离线安装记录/战斗转场）→ `load_installed_chapter` 进战斗。本地开发走 live-sync 实时回路（live_diff → live_watcher → battle_hot_reload 原子热重载）。**通用内容 SDK**（addons/game_content_sdk：分发协议 v2 + RSA 验签 + 安装/缓存/传输/监听，零业务依赖）迁移期与 legacy 原位读取并行（studio_legacy_gate 按项目切换，`docs/studio_legacy_gate.md`）。内置 seed 内容在 `game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/`（content/terrain）。角色立绘批量生成流水线见 `docs/character_portraits.md`（LibTV CLI × Niji 8）。

## 重要设计取舍

- **渲染演进**：先 2D 可旋转投影因拼缝收敛为 `SUPPORTED_ANGLES = [0°, 90°, 180°, 270°]` 离散视角，后整体迁移 3D 正交渲染（角度只旋转 Camera3D，坐标不变）。踩坑 `handoff/2026-11-11-isometric-rotation.md`。
- **战场渲染统一**：B2 战场与编辑器画布共用 `BattlefieldRenderer`（等距方块柱）；高度规则 water h1 / plain・forest・village h2 / fort h3 / wall h4 / mountain h5。
- **冒险模式的磁盘安全契约（2026-11-18）**：出征 = 先落盘"出征前快照 + attempt 标记"再进战斗；`settle_battle(token)` 幂等；胜利 receipt 带 `level_ups`。购买先落盘后内存，限购周期 = completed_levels。掉落独立 RNG（种子 = 战场 id + 出征令牌）。campaign 存档 `user://campaign_saves/` 与旧 `battle_saves/` 隔离。
- **建筑四方向精灵图契约**：4:1 横排 sheet（direction_mode=four_directions），帧选择 `posmod(camera_quadrant - rotation, 4)`；footprint 1..8；`BuildingLayout` 是占用/重叠唯一校验实现；sheet SHA-256 固化在 `docs/building_assets.md`。
- **图标稳定 ID 契约**：skill_icons '01'..'53' / item_icons '01'..'08' / equipment_icons '01'..'11' 与文件**绑定永不重排**，未知 ID 显式回退 DEFAULT_ICON_ID + push_warning。
- **装备四槽与双口径（2026-11-19）**：`core/equipment.gd`（EquipmentDataScript 全静态单一权威）。三消费方三种口径各一行委托：战斗 buff 加成 = base+stat_bonus、实际武器 = unit_weapon 装备槽优先回退、HP/MP 容量 = base+装备不含 buff。勿在演出/UI 层复写装备规则。
- **沉浸舞台是纯表现**：`ImmersiveStage.tscn`（SubViewport own_world_3d）挂 battle.gd，`Settings.battle_immersive_presentation` 可开关；结算永远在 battle_action_resolver，关舞台对结算零影响。交接 `handoff/immersive-battle-presentation.md`。
- **SRPG HUD 只读适配（2026-12）**：srpg_battle_adapter 把权威状态翻译成 ui/srpg 消费的 Dictionary，**纯静态无状态不做任何结算**；预测数值全部来自 CombatSystem/SkillSystem 的权威 preview（UI 不新造公式）；行动序保持 turn.units 原顺序不伪造速度条。
- **结算内核与表现分离**：`battle_action_resolver.gd` 是 battle.gd、无头自动化（battle/automation/ + tools/battle_cli.gd）与契约测试共享的行动结算内核；增援双链路共用 `reinforcement_spawner.gd`。
- **胜利/增援走声明式 JSON**：chapter 可选 `victory`（rout / defend_turns / seize）与 `reinforcements`（按回合波次），battlefield_loader 静态严校验非法整卡拒绝。
- **双对话格式并行（2026-12）**：graph nodes（studio_dialogue，战前对话）与幕/lines（story_captions，章回剧情）是两条独立通道，schema/解析器/overlay 互不复用；captions 不进 release 清单，由游戏侧 bindings 显式绑定（`data/story_bindings.json`），幕标记持久化在存档旁 `<stem>.story.json` sidecar（不改 campaign codec 契约）。
- **骑乘与工坊共坐标（2026-12-21）**：riding_frames 与 game-archive 工坊共用 128px 坐标，每个方向连续三行 = 坐骑/前景遮罩/远腿遮罩；上下坐骑是战棋行动（同步地形范围与回退状态），骑乘外观在整备/城镇/战斗三处一致；装饰动物（map_animal）只共享占格表、不注册战斗单位、不消耗战斗随机数。
- **换装外观键只用于渲染（2026-12）**：outfit_frames 插件图层按需合成单帧，外观键不影响角色身份（语音/立绘仍按身份）；帧表登记在 `data/outfit_frames.json`，网页端 OutfitTab 编辑。
- **世界地图职责分离（2026-12-21）**：campaign_world_map 只解析坐标与关卡引用，**解锁状态由当前战役提供**（不在地图数据里冗余）；网页端 WorldMapEditor 编辑，shared/worldMap.mjs 校验坐标归一化 0..1。
- **参数化建筑模型带回退（2026-12-15 起）**：实景 3D 模型挂在地形根下自行投影，四向图回退时恢复地基代理；结构配方在 game-archive/scripts 维护（暖石阶镇/松风村/雪松），BuildingSample.tscn 为样板间。
- **内容 SDK 与 legacy 双通道（2026-12）**：SDK（addons/game_content_sdk）与 studio_local_sync 原位读取两通道同一数字版结果一致、坏哈希均拒；studio_legacy_gate 按项目切换（计划§九 P7），契约 `tests/studio_legacy_gate_contract.gd` 锁定。热重载三段式：live_diff 识别有效变化 → manifest_watcher 清单代次 → 空闲确认后 prepare/commit_live_reload 原子换出征态，旧战场标记 superseded 不写回存档。
- **UI 设计规范单一事实来源（DESIGN.md）**：token 唯一实现 `ui/theme/component_theme.gd`（50 文件消费），六薄布局容器（PixelVBox/HBox/Grid/Margin/Center/Scroll）；ui/components 27 组件 + ui/srpg SRPG 子库（27 .gd，views 并入，+wardrobe_dialog 衣橱）。新界面禁止裸数字样式值/自建 StyleBox/绝对定位/横向滚动。
- **Studio 下载与安装分层**：StudioClient 先异步预取全部 blob 进哈希缓存（限大小/超时/可取消），再调 StudioInstaller.install 同步安装，fetch Callable 只从缓存取字节——**网络层永不进入安装层**。
- **用户素材走网络清单而非打包**：编辑器素材库从 HTTP 源导入 blob 到 `user://`，sha 去重幂等；源地址可配置（asset_source.cfg），断源优雅降级。

## 仓库边界

- **项目位置**：跨机开发（macOS `/Users/Zhuanz/Documents/Tactics` 与 Windows `E:\Tactics` 并存）。Godot 工程为仓库 `game/` 子目录；本文游戏路径相对 `game/`，文档与宿主命令相对仓库根。Godot：macOS `/Applications/Godot.app/Contents/MacOS/Godot`（4.7.1），Windows `D:/Godot/Godot_v4.7.2-stable_win64.exe`（console 版 stdout 全缓冲）。
- **源项目引用**：战棋代码迁移自外部 phaserjs 项目（不在本仓库）；SRPG UI 素材源在 `game/srpg-ui-prototype/assets/`。
- **文档分区**：`claude/`（本索引详情）、`rules/`（agent 规则 4 篇）、`story/`（21 篇目标态设计 bible + captions/maps/talks 等资源子目录）、`handoff/`（专题交接存档 21 篇，最新：parametric-buildings/best-friend-outfit-preview/mannequin-export-batches/8dir-turnaround-sprite-transfer/best-friend-actions-gemini-split/battle-npc-and-eight-direction-attacks）、`docs/`（campaign_loop / building_assets / asset_entity_migration / character_portraits / battle_automation / test_automation / user_assets / gameplay_gap / roadmap / content_sdk_acceptance / studio_legacy_gate / battle_skill_* 三篇 / archive_flow / branch_data_semantics / chapter_registry / launch_scope / lumina_effects / outfit_catalog 选款档案 / plans 计划存档 / feature_map.json+.html 等）、根 `roadmap/`（**16 篇功能路线图**：元素系统/地形效果/剧情编辑器/HD2D 升级等，目标态=可自定义剧情×可自定义地图）、`plans/`（开发计划存档）、根 `DESIGN.md`（UI 规范唯一事实来源）。
- **不属于本仓库的内容**：`.godot/`（引擎生成物）、`game-archive/node_modules/`、`.tmp/`（跨机调试工作目录）。
