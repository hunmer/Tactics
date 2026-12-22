# 模块职责

> 路径相对 `game/`；game-archive 与 docs 相对仓库根。行数为 2026-12-22 实测。

## 子域总览

| 子域 | 位置 | 规模 | 职责 |
| --- | --- | --- | --- |
| 战棋装配 | `scripts/scenes/battle.gd` | 2704 行 | B2 战斗场景装配层：状态机、演出编排、UI 挂载、SRPG HUD 接线、骑乘行动接线；正文功能持续拆入 `battle/*_flow.gd` |
| 战棋演出 | `scripts/battle/` | 43 .gd + automation/ | 演出（battle_action_presentation/action_anim/turn_director/immersive_*/result/level_up/battle_fx 飘字/battle_backdrop + BattleStage.tscn 群系舞台）、UI（battle_ui_*）、适配（srpg_battle_adapter/studio_dialogue_overlay/story_captions_overlay）、桥接（campaign_battle_bridge/battle_save）、历史（action_history）、**功能拆分流**（battle_sprite_flow/battle_history_flow/battle_settlement_flow/battle_story_flow/battle_handoff_flow）、**pixelfx**（pixel_fx_player 图集命中特效）、battle_hot_reload/test_cheats |
| 纯逻辑核心 | `scripts/core/` | 21 .gd | battlefield_loader（唯一权威校验）/terrain/unit/skills/items/weapons/professions/equipment（EquipmentDataScript 单一权威）+ 四图标目录 + building_layout/building_interior/block_layout + reinforcement_spawner + battle_save_codec/store + game_content_context/cmd_args/enums |
| 战斗系统 | `scripts/systems/` | 14 .gd | grid_system/turn_manager/combat_system/skill_system/item_system/buff_system/enemy_ai/player_ai/ai_difficulty(+_scoring)/facing_rules/pincer_rules/trade_system/attack_event + battle_status_compat（状态兼容） |
| 等距渲染 | `scripts/iso/` | 29 .gd | battlefield_renderer/iso_board/iso_coords/iso_projection_3d/isometric_camera_3d/column 系（terrain_draw/texture_batch/shoreline）/isometric_terrain_3d/terrain_override_faces/building_interior_view/building_occlusion_controller/battle_occluder/unit_sprite/unit_status_badges/unit_status_fx（地图持续状态特效）/character_sheet/profession_visual/torch_block + battle_environment（一战一场风场）+ weapon_visual（武器像素贴装）+ **战场环境演出**（battle_sky 云鸟/battle_weather_audio 天气音效/river_course·falls·reflections 河流三件套/map_animal 装饰动物）+ **building_models/building_model_view 参数化 3D 建筑模型**（实景自行投影，四向图回退恢复地基代理） |
| 章回剧情 | `scripts/story/` | 5 .gd | story_captions（幕/lines 解析）/story_bindings（`data/story_bindings.json` 绑定表）/story_loader/story_progress（幕标记 sidecar `<stem>.story.json`）+ 幕调度；战斗内四类钩子：战前/回合开始/BOSS 接战/胜利后（与 studio_dialogue graph 格式并行） |
| 冒险模式 | `scripts/campaign/` | 9 .gd | campaign_session（autoload，1770 行）/campaign_config/campaign_difficulty/profile_codec/profile_store/roster/shop_catalog/srpg_campaign_adapter + **campaign_world_map 世界地图**（只解析坐标与关卡引用，解锁状态由战役提供）+ 热重载原子换出征态（prepare/commit_live_reload） |
| 冒险 UI | `scripts/scenes/campaign_*.gd` | 9 屏 | save_select/hub/levels/shop/equipment/main/modal + campaign_format（共享取值/格式化，纯静态）；小镇 Hub 为 `scripts/scenes/campaign_town.gd` + `scripts/scenes/town_*.gd`（居民/条件气泡对话）；世界地图旅行 `world_map.gd`/`world_map_travel.gd`（WorldMap.tscn） |
| Studio 客户端 | `scripts/studio/` | 15 .gd | studio_client（REST 下载）/studio_installer（同步安装）/studio_package/manifest/release_assets/seed_content_resolver(+pack)/local_sync/blob_cache/archive_paths/studio_dialogue/studio_unit_visual + live 回路（studio_live_diff 有效变化识别/studio_live_watcher 清单代次/battle_hot_reload 空闲确认换场）+ pixel_effect_library（内置特效库独立读取） |
| 内容 SDK | `addons/game_content_sdk/` | 14 .gd | 自研通用内容分发 SDK（零业务依赖）：content_sdk 门面/manifest v2 协议/downloader/store/transport/http_client/zip_package/installer/blob_cache/local_source/manifest_watcher（代次监听）/signature_verifier（RSA 纯 GDScript）；本地读取见 `docs/content_sdk_acceptance.md` |
| 场景脚本 | `scripts/scenes/` | 35 .gd | battle + campaign 9 屏 + campaign_town/town_* + world_map(+_travel) 世界地图 + building_sample 参数化建筑样板间 + title/game_entry（Game.tscn 战旗会话路由）/home_entry（入场页）/studio_projects(+_view)（工作室项目）/character_compendium（角色图鉴）/dialogue_demo/skill_list/immersive_stage_preview/story_flow_preview/isometric_3d_test/lighting_test/scene_args/game_session/startup_config |
| UI 库 | `ui/` | 27 组件 + srpg/ + theme/ | Pixel* 组件；`ui/srpg/` SRPG 子库 27 .gd（views/ 并入，story_captions_overlay 复用其对话视图；+wardrobe_dialog 衣橱换装预览）；`ui/theme/component_theme.gd` token 唯一实现 |
| 骑乘/换装 | `scripts/characters/` | 4 .gd | FreeCharacterSheet/character_animator + **riding_frames 骑乘帧表**（与工坊共用 128px 坐标，每方向三行=坐骑/前景/远腿遮罩，`data/riding_frames.json`）+ **outfit_frames 换装图层合成**（外观键只用于渲染，`data/outfit_frames.json`；18 职业 338 帧）；导入工具 `tools/import_riding*.py`/`import_outfits.py`/`import_workshop_outfits.py`/`job_outfits.py` |
| 资产服务 | `scripts/assets/` | 5 .gd | user_asset_service（HTTP 源 blob 导入 + sha 去重）/user_asset_visual_adapter + 内置建筑素材 |
| 音频 | `scripts/audio/` | 2 autoload | game_sfx（Sfx，双轨角色语音 _action_voice/_reaction_voice 接入中）/game_bgm（Bgm） |
| 归档服务端 | `game-archive/server/` | 55 .mjs | projects/maps/levels/story/stages/releases/media-library/resource-tree/access/live-sync/godot-preview/editor-plugins/generations/trash/seed-builtin/seed-placeables/map-bundle-seed/legacy-map-document/state/asset-files/map-storage/reveal/content_publish(发布协议)/content_keys/content_routes/balance(数值平衡)/app(装配) |
| 共享 schema | `game-archive/shared/` | 15 .mjs | battlefield/block_layout/dialogue/stages/storyGraph/terrainColors/aiBatch/paging + battle_skill/skill_area/weapon/pixel_effect/footprint/skill_icons/**worldMap**（世界地图坐标归一化 0..1 校验）（前后端共享，带 .d.mts + 测试） |
| 归档前端 | `game-archive/src/features/` | maps 83 文件最活跃 | projects/maps（俯视+等距画布/建筑实体页/群系生成 biomes/generate.mjs/预设/区域移动/torchBrush 火把+map3d torchMarkers·amberTown·animals）/campaigns（DialogueEditor/levelLogic/SkillSnapshotEditor）/story/assets（资源管理器+特效时间轴 effectTimeline/playbackClock+**WorldMapEditor 世界地图编辑**+**OutfitTab 换装图层**）/balance（数值平衡工作台：BalanceWorkspace/Catalog/GrowthChart）/home/releases |
| 归档 CLI | `game-archive/cli/` | batch-cli/commands/map-review/content-publish | 档案批量操作、地图复核与内容发布（skill `game-archive-cli`） |

已删除子域（勿再引用）：`main.gd` 装配层、`scripts/world/`（仅剩 terrain_material_parser/registry 2 文件供 studio 地形导出用）、`scripts/ecology/`、`scripts/animals/`、`scripts/editor/`（战场编辑器，迁至 game-archive）、`game/map_editor.gd`、`world_to_chapter.gd`（世界-战棋耦合点）、旧 5 群系 `*BattleStage.tscn`（并入单一参数化 BattleStage.tscn）、伤害数字 pixelfx 插件（2026-12-12 删，回归 battle_fx outline 飘字；2026-12-15 起新 pixelfx 为**图集命中特效管线**，两者同名不同物）。

## 三条数据流（理解全局必读）

### A. 内容管线数据流（game-archive → Godot）

```
网页编辑（src/features/maps：block_layout/单位/目标）
  → server 保存（projects/<uuid>/maps/、levels/，shared/battlefield.mjs 校验）
  → 发布 release：不可变 manifest + blob（sha256，GET /api/v1/blobs/:sha256）
  → Godot studio_projects.gd：StudioClient.fetch_catalog / install_release
      （blob 全量预取进缓存 → StudioInstaller.install 同步安装，网络不进安装层）
  → load_installed_chapter(server_id, project_id, version) → Battle.tscn
旁路：studio_local_sync 直接挂本机数据根（默认根有数据即免手动同步）；
      seed 内容（内置档案 content/）经 seed_content_resolver 被 title 等 14 文件消费。
实时回路（本地开发）：网页保存 → live-sync 清单代次变更 → studio_live_diff
      识别本关有效变化 → 空闲确认后 CampaignSession.prepare/commit_live_reload
      原子换出征态（battle_hot_reload，旧战场标 superseded 不写回存档）。
SDK 通道：game_content_sdk（manifest v2 + RSA 验签 + blob 缓存）
      本地数字版本和 live 统一由 SDK 校验与读取。
```

### B. 战棋数据流（campaign 出征 / Game.tscn / StudioProjects 进入）

```
SceneArgs.battle_args{campaign_token | battlefield 路由 | studio chapter}
  → battle.gd 装配：battlefield_loader.load_*(JSON 严校验)
  → 每次行动：UI 意图 → battle_action_resolver 结算（背击/夹击/掉落/技能/物品）
      → 权威状态（GridSystem/TurnManager/UnitData）→ 演出层（battle_action_presentation/action_anim/turn_director）
      → SRPG HUD：srpg_battle_adapter 只读翻译（预测走 CombatSystem/SkillSystem.preview）
  → 胜负：check_victory（声明式 victory 条件）→ result_presentation / level_up_presentation
  → 章回剧情幕：story_act_scheduler 四类钩子（战前/回合/BOSS 接战/胜利后）
      → story_captions_overlay 播幕（mode=ANIMATING 锁输入）→ 幕标记 sidecar 落盘幂等
  → campaign 路径：settle_battle(token) 幂等结算 → 奖励/掉落（独立 RNG）/升级差分 → 回营地
  → 存档：battle_save（行动边界快照）+ campaign profile store（先落盘）
```

### C. 启动路由数据流（冷启动）

```
project.godot 主场景 Campaign.tscn
  ├─ config/startup.cfg 可重定向（F5 直跳最近场景，startup_config.gd 消费）
  ├─ Game.tscn（game_entry.gd）：战旗会话路由——固定战场列表/继续/重置，
  │   战斗入口由 GameSession 准备参数（开发入口）
  ├─ HomeEntry.tscn（home_entry.gd）：入场页（全屏奇幻背景 + 纵向菜单，不叠标题文字）
  ├─ StudioProjects.tscn：工作室项目（下载/本地同步/离线安装/战斗转场）
  └─ Title.tscn：标题（背景/音乐经 seed_content_resolver 解析）
```

## 关键文件内部职责分区

- **battle.gd（2704 行）**：装配与状态机（回合推进/输入模式）、行动历史回退、沉浸舞台接线、SRPG HUD 接线、骑乘行动接线（上下坐骑=战棋行动）、campaign/studio 双桥接；行动演出和升级展示由 `battle_action_presentation.gd` 编排，sprite 流水线/历史回退/结算收据/剧情幕/选人已拆入 `battle/*_flow.gd`（装配层引用拆分流实例）。**禁忌：结算逻辑勿写在此层**（进 battle_action_resolver）。
- **campaign_session.gd（1770 行）**：档案生命周期、出征令牌（快照+attempt 先落盘）、settle_battle 幂等结算、奖励/掉落（独立 RNG）、升级差分、限购（周期=通关数）、难度（campaign_difficulty 配合 campaign_difficulties.json 的 default/presets/axes/levels/options）、live_reload 出征态原子交接、世界地图关卡引用。
- **studio_client.gd**：三端点 REST（catalog / releases/:version/manifest / blobs/:sha256）；下载进度 signal download_progress；限响应 256KB/超时 15s/可取消；UUID 严校验（SDK 通道等价能力见 addons/game_content_sdk/http_client.gd）。
- **game-archive/server/app.mjs**：装配各路由模块；服务仅监听本机；数据根单进程独占写。

## 战棋子系统的依赖方向

```
scenes/battle.gd ─┬─> battle/*（演出/UI/适配器/桥接/功能拆分流）
                  ├─> systems/*（结算/AI）─┐
                  ├─> core/*（纯逻辑）<────┴─（systems 依赖 core，反向禁止）
                  ├─> iso/*（渲染）
                  ├─> story/*（章回剧情幕调度，纯逻辑+overlay 分离）
                  └─> studio/*（对话/单位视觉，仅表现消费）
campaign/* ─> core/*（equipment/unit/weapons）
ui/srpg/* ← srpg_battle_adapter / srpg_campaign_adapter（适配器单向翻译，UI 不回写）
addons/game_content_sdk ← scripts/studio（gate 切换；SDK 零业务依赖，不反向 import）
game-archive shared/* ← server/* 与 src/features/*（两端共享 schema，改字段两边同步）
```
