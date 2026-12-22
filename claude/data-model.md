# 数据模型

> 游戏路径相对 `game/`；game-archive 相对仓库根。字段级 schema 以源码与 shared/*.mjs 为准，本文记结构要点与契约。

## 战棋核心（scripts/core/）

- **UnitData**（unit.gd）：阵营/职业（professions.json）/属性/技能/物品/装备四槽引用；实际武器一律 `WeaponData.unit_weapon()`（装备槽优先，空装回退 unit.weapon）。
- **chapter / 战场 JSON**（battlefield_loader.gd 唯一权威校验）：地形网格 + 双方布阵 + 声明式 `victory`（rout/defend_turns/seize）+ `reinforcements`（按回合波次）+ 可选 `block_layout`（带显式布局的图地形类型由布局生成）。schema 网页侧对偶实现 `game-archive/shared/battlefield.mjs`（改字段两边同步）。
- **建筑**（building_layout.gd / building_interior.gd / block_layout.gd）：4:1 四方向 sheet（direction_mode=four_directions）、footprint 1..8、占用格由素材派生（奇数旋转交换 w/h）；`BuildingLayout` 是占用/重叠唯一校验实现；recipe.json 契约固化 `docs/building_assets.md`。
- **装备**（equipment.gd，EquipmentDataScript 全静态单一权威）：catalog/can_equip/stat_bonus/capacity/equip/unequip/normalize；**双口径**：战斗 buff 加成 = base+stat_bonus；HP/MP 容量 = base+装备（不含 buff）。
- **技能池**：内置 `data/skills.json`（8 技能：fireball/smite/heal/guard/weaken/haste 等，`defaultSkill` 回退）；技能池扩容（A 批 20 + B 批 32）经 game-archive `tools/battle-skill-expansion` 在档案侧扩展（`docs/battle_skill_expansion.md`，shared/battle_skill + skill_area schema）。图标（skill_icons '01'..'53' / item_icons '01'..'08' / equipment_icons '01'..'11' / status_icons 由 buff 属性推导）：稳定 ID→显式路径映射 + 缓存 + DEFAULT 兜底，**永不重排**；skill_icons 图标文件已迁 `.webp`（shared/skill_icons.mjs）。
- **增援**（reinforcement_spawner.gd）：battle.gd 与无头自动化/契约测试共用；未到点增援并入敌存活集合防提前判胜。

## 章回剧情（scripts/story/）

- **captions 幕/lines 格式**（与 studio_dialogue 的 graph nodes 格式并行）：story_captions 解析，story_captions_overlay 复用 SRPG 对话视图播幕；四类钩子 pre_battle/turn_start/boss_engage/battle_won。
- **绑定表 `data/story_bindings.json`**：campaign_level_id > chapter.id 匹配；captions **不进 release 清单**，游戏侧显式绑定。
- **幕标记 sidecar**：`<存档stem>.story.json`（story_progress 幂等落盘，不改 campaign_profile_codec）；播幕期间 battle 状态机 mode=ANIMATING 锁输入。

## 冒险档案（scripts/campaign/）

- **CampaignSession 状态**：金币/公共库存/固定队伍 roster/关卡进度（completed_levels 驱动线性解锁与限购周期）/难度选择。
- **出征-结算协议**（docs/campaign_loop.md 权威）：prepare_battle 落盘「出征前快照 + attempt 标记」→ `settle_battle(token)` 单令牌幂等 → 胜利 receipt（首通/重复奖励 + loot_table 掉落 + `level_ups` 升级差分）。掉落独立 RNG（种子 = 战场 id + 出征令牌），不触战斗随机流。
- **难度**（campaign_difficulty.gd + data/campaign_difficulties.json）：`default / presets / axes / levels / options` 五段结构，按关卡覆盖预设。
- **世界地图**（2026-12-21）：campaign_world_map 只解析坐标（worldMap schema 归一化 0..1）与关卡引用；**解锁状态由当前战役提供**（不在地图数据里冗余）；WorldMap.tscn + world_map_travel 处理旅行。
- **存档隔离**：`user://campaign_saves/`（多档案，profile_codec/store）与旧 `user://battle_saves/`（battle_save_codec/store，行动边界快照）完全隔离；campaign 出征 save_identity 留空不写旧档。

## Studio 数据模型（scripts/studio/）

- **catalog**：`GET /api/v1/catalog` → `{ schemaVersion, serverId, projects }`（serverId 为 UUID，客户端严校验）。
- **release manifest（不可变清单 v1）**：`catalog/:projectId/releases/:version/manifest`——文件清单 + blob sha256 引用；**blob**：`GET /api/v1/blobs/:sha256` 原始字节（客户端限 256KB JSON/15s 超时/可取消，下载进度 signal）。
- **安装记录**：StudioInstaller.install 同步写入；`list_installed(server_id)` / `load_installed_chapter(server_id, project_id, version)` 离线加载；StudioClient 的 fetch Callable 只从 blob 缓存取字节（网络层不进安装层）。
- **本地同步**：studio_local_sync 直挂本机数据根（默认根有数据即免手动「本地同步」）。
- **seed 内容**：seed_content_resolver(+pack) 解析 `game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/`（内置「战旗内容」档案，UUID `2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a`；素材 ID/存档关联/地图版本不因迁移改变——docs/asset_entity_migration.md）。
- **对话**：studio_dialogue + `data/dialogue/*.json`（demo_intro.json 起步）；schema 见 `game-archive/shared/dialogue.mjs`；战斗内表现 studio_dialogue_overlay。
- **内容 SDK（manifest v2）**：addons/game_content_sdk——v2 清单（纯逻辑校验+路径安全）+ RSA PKCS#1 v1.5 SHA-256 签名（纯 GDScript Montgomery 模幂）+ 盘上布局 `blobs/<sha256>` + `projects/.../registry.json`（登记表为唯一权威）；`studio_legacy_gate` 按项目在 SDK 与 legacy 间切换，两通道数字结果一致（`docs/studio_legacy_gate.md`、验收 `docs/content_sdk_acceptance.md`）。
- **live 热重载状态**：`user://studio_projects.cfg [development] battle_hot_reload` 开关；live_watcher 清单代次（SDK manifest_watcher：SHA-256 字节指纹轮询）→ prepare/commit_live_reload 原子换出征态（旧战场标 superseded 不写回存档）。

## game-archive 服务端模型

- **档案（project）**：UUID 隔离，同名可并存；数据库 = 单个 `projects.json`（STUDIO_DATABASE 可覆盖路径）。
- **地图草稿/关卡**：`projects/<projectId>/maps|levels/`（STUDIO_MAPS_ROOT 可覆盖共同根）；URL 即路由（project/map/view 参数，浏览器前进后退导航）；版本冲突可重载服务器版或另存新草稿。
- **媒体库/资源树/发布**：releases.mjs 不可变 manifest + blob；media-library / resource-tree / trash（回收站）/ generations。
- **共享 schema**（shared/*.mjs，15 模块）：battlefield / block_layout / dialogue / stages / storyGraph / terrainColors / aiBatch / paging / battle_skill / skill_area / weapon / pixel_effect / footprint / skill_icons / **worldMap**（世界地图：坐标归一化 0..1、关卡引用；网页端 WorldMapEditor 编辑、游戏侧 campaign_world_map 消费），全部带 .d.mts 与 .test.mjs。
- **数值平衡**（server/balance.mjs + features/balance 工作台）：balance.json 多系统数值文档，与 professions.json validateProfessions 联动校验。
- **内容发布协议**：content_publish（content_keys + content_routes + `cli/content-publish`）——release 之外的内容分发通道。
- **插件**：`plugin.json`（apiVersion:1/id/label/entry）+ iframe 隔离 + projectId 参数；公共目录 `plugins/<id>/`；`srpg-map` 为内置战旗地图编辑器。

## 表现层数据

- **SRPG HUD 模型**：srpg_battle_adapter 把 TurnManager/GridSystem/chapter/权威 preview 翻译成 ui/srpg 消费的 Dictionary（只读，行动序保持 turn.units 原顺序）。
- **渲染**：等距方块柱（water h1 / plain・forest・village h2 / fort h3 / wall h4 / mountain h5）；地形材质表 config/battlefield_materials.json；4 正交视角（SUPPORTED_ANGLES）。
- **用户素材**：HTTP 源清单 → blob 导入 `user://custom_assets/`，sha 去重幂等（user_asset_service / user_asset_visual_adapter）。
- **pixelfx 命中特效**（2026-12-15）：game-archive `tools/pixelfx-*` 烘焙图集（shared/pixel_effect schema）→ Godot pixel_effect_library 读取 → battle/pixel_fx_player 播放（skill/effect 两类）；cues 与技能时间轴对齐（`docs/lumina_effects.md`）。
- **角色语音**（接入中）：`assets/audio/voice/voice_registry.json`（seed-audio-1.5 日语，16 情绪槽位）+ battle_sfx 双轨 `_action_voice`/`_reaction_voice`（selection/understand、strike/critical、impact/death/dodge/hurt）；`.ogg` 音频文件尚未全部落盘。
- **武器贴装**：iso/weapon_visual 像素空间装备覆盖层（不动战斗数值/源图集/法线贴图）。
- **风场**：iso/battle_environment 一战一场（BattleStage 参数化舞台 + battle_*.gdshader 环境特效）。
- **骑乘**（2026-12-21）：`data/riding_frames.json` 帧表（与 game-archive 工坊共用 128px 图集坐标；每个方向连续三行 = 坐骑/前景遮罩/远腿遮罩）；riding_frames.gd 按 (unit, direction, frame) 取图集行；上下坐骑是**战棋行动**（同步地形范围与回退状态），骑乘外观在整备/城镇/战斗三处一致。
- **换装**（2026-12）：`data/outfit_frames.json`（18 职业 338 帧）；outfit_frames.gd 插件图层按需合成单帧；**外观键只用于渲染**，角色身份（语音/立绘）仍按 unit 身份取值；网页端 OutfitTab 编辑图层，`tools/import_outfits.py`/`import_workshop_outfits.py`/`job_outfits.py` 导入。
- **战场环境演出**（2026-12-15 晚）：battle_sky（云影鸟群，以战场 XZ 为坐标，相机只改变看到的天空）/ battle_weather_audio（天气音效）/ river_course·falls·reflections（河流三件套；每次生成水面计算一次 RG 通道：R=流向 G=视觉深度 B=顶面序号+1 陆地为零）/ map_animal（装饰动物只共享占格表，不注册战斗单位、不消耗战斗随机数）。
- **参数化建筑模型**（2026-12-15 起）：building_models/building_model_view（3D 模型挂地形根下自行投影；四向图回退时恢复地基代理）；结构配方在 game-archive/scripts（export-amber 暖石阶镇 / export-village 松风村 / export-house / fit-cedar 雪松校准）；`tools/bake_building_relief.mjs` 烘焙 relief。
- **旧世界引擎模型（CellContext/群落/确定性生态 RNG）已随世界子系统删除**——历史契约见 git 历史与 docs/testing_baseline 存档；现存 `scripts/world/terrain_material_parser(_registry).gd` 仅供 studio 地形导出链路使用。
