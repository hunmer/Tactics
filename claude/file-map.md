# 文件地图

> 游戏路径相对 `game/`；其余相对仓库根。.gd 计数不含 .uid。

## 仓库根

| 路径 | 内容 |
| --- | --- |
| `CLAUDE.md` + `claude/` | AI 上下文索引（本目录 12 详情文件） |
| `AGENTS.md` | agent 工作约束（运行/测试/MCP 激活/场景表） |
| `DESIGN.md` | UI 设计规范唯一事实来源 |
| `rules/` | 4 篇：godot-tools-map（295 工具/49 可激活）/ mcp-debugging / autoplay-hosting / skill-item-system |
| `skills/` | 真身技能目录：character-sprite-actions（骨架/动作集生成，含 scripts/render_review.py、verify_workshop.gd）+ class-turnaround-imagegen.md（单文件 skill）；`.agents/skills/` 下同名项为 symlink stub |
| `roadmap/` | **16 篇功能路线图**（00_README：目标态=可自定义剧情×可自定义地图；元素系统/地形效果/剧情编辑器/HD2D 升级等） |
| `gen/`（gitignored） | 生成素材输出（mannequin 素体 / plants / trees / audio） |
| `.libtv/` | LibTV 画布缓存（生成流水线用） |
| `story/` | 21 篇目标态设计 bible（00_design_pillars…10_ui_ux_assets_prompts 等）+ 资源子目录（battle_talk/captions/fallbacks/maps/reactions/sidequests/supports/town_talk/videos） |
| `handoff/` | 21 篇专题交接：isometric-rotation / game-sfx-system / immersive-battle-presentation / building-assets-front-back / campaign-save-hub / srpg-ui-prototype / game-archive / ch01-silver-tear-ford-map / character_normal_map / weapon-equip-system / battle-stage-editor / npc-dialogue-bubbles / pixelfx-immersive-preview / story-flow / battle-skills-and-status / parametric-buildings / best-friend-outfit-preview / mannequin-export-batches-01-07 / 8dir-turnaround-sprite-transfer / best-friend-actions-gemini-split / battle-npc-and-eight-direction-attacks |
| `plans/` | 开发计划存档：game-archive-execution-plan（studio REST 契约出处 §4）/ immersive-loading-occlusion-verification / battle-levelup-loop 等 |
| `docs/` | campaign_loop（冒险权威）/ building_assets / asset_entity_migration / character_portraits（LibTV 立绘）/ battle_automation / test_automation(+_results) / startup_config / user_assets / gameplay_gap / roadmap / feature_map.json+.html / chapter_registry / launch_scope / archive_flow / branch_data_semantics / content_sdk_acceptance / studio_legacy_gate / battle_skill_expansion(+_balance+_fx) / lumina_effects / release_checklist / testing_baseline / lumina/ / outfit_catalog/（换装选款档案）/ screenshots / plans |
| `tools/`（根） | run_contracts.py（统一 runner）/ run_contract_baseline.sh / build_player_pack.py / slice_class_sheets.py / slice_profession_sheets.py / slice_ui_sheet.py / split_block_sheets.py / prepare_lighting_assets.py / build_blocks_manifest.mjs(+test) / seed_content_e2e_driver.mjs / studio_live_restart_driver.mjs / sdk_battle_hot_reload_driver.mjs / sdk_content_baseline_driver.mjs / content_sdk_fixture.mjs / test_content_sdk_demo.mjs / test_content_release_gate.py / weapon_equip/（15 件）/ import_outfits.py / import_workshop_outfits.py / job_outfits.py / import_riding.py / import_riding_special.py / bake_building_relief.mjs / art / audio |
| `game-archive/` | 见下 |
| `game/` | Godot 工程，见下 |

## game/（Godot 工程，`godot --path game`）

| 路径 | 规模 | 内容 |
| --- | --- | --- |
| `project.godot` | — | 主场景 Campaign.tscn；10 autoload |
| `scripts/scenes/` | 35 .gd | battle.gd（2969 行装配层）+ campaign_* 9 屏 + campaign_town + town_*（小镇：居民/气泡对话/日月显示）+ world_map(+_travel)（世界地图）+ building_sample（参数化建筑样板间）+ game_entry/home_entry/title/studio_projects(+_view)/character_compendium/dialogue_demo/skill_list/immersive_stage_preview/story_flow_preview/isometric_3d_test/lighting_test/ui_component_gallery/scene_args/game_session/startup_config |
| `scripts/battle/` | 44 .gd + automation/3 | 演出（action_anim/turn_director/battle_presentation/immersive_*/result_*/level_up/battle_fx）/ battle_stage_scene+backdrop / battle_ui_* / srpg_battle_adapter / studio_dialogue_overlay + story_captions_overlay / campaign_battle_bridge / battle_save / battle_action_history(+resolver) / threat_data / encounter_transition / battle_sfx / 功能拆分流（battle_sprite_flow/battle_history_flow/battle_settlement_flow/battle_story_flow）/ battle_hot_reload / pixel_fx_player / test_cheats / settings・pref 面板 |
| `scripts/core/` | 21 .gd | battlefield_loader（权威校验）/ terrain / unit / skills / items / weapons / professions / equipment（单一权威）/ 四图标目录（skill/item/equipment/status）/ building_layout + building_interior + block_layout / reinforcement_spawner / battle_save_codec + store / game_content_context / cmd_args / enums |
| `scripts/systems/` | 14 .gd | grid_system / turn_manager / combat_system / skill_system / item_system / buff_system / enemy_ai / player_ai / ai_difficulty(+_scoring) / facing_rules / pincer_rules / trade_system / attack_event / battle_status_compat |
| `scripts/iso/` | 29 .gd | battlefield_renderer / iso_board / iso_coords / iso_projection_3d / isometric_camera_3d / column 三件套（terrain_draw/texture_batch/shoreline）/ isometric_terrain_3d / terrain_override_faces / building_interior_view / building_occlusion_controller / battle_occluder / unit_sprite / unit_status_badges / unit_status_fx（地图持续特效）/ character_sheet / profession_visual / torch_block / battle_environment（一战一场风场）/ weapon_visual（武器像素贴装）/ battle_sky（云鸟）/ battle_weather_audio / river_course+falls+reflections（河流三件套）/ map_animal（装饰动物）/ building_models + building_model_view（参数化 3D 建筑模型） |
| `scripts/story/` | 5 .gd | story_captions / story_bindings / story_loader / story_progress / story_act_scheduler（章回剧情幕，四类钩子） |
| `scripts/campaign/` | 9 .gd | campaign_session（1770 行）/ campaign_config / campaign_difficulty / profile_codec + profile_store / roster / shop_catalog / srpg_campaign_adapter / campaign_world_map（世界地图）/ campaign_save_recovery |
| `scripts/studio/` | 16 .gd | studio_client / installer / package / manifest / release_assets / seed_content_resolver(+pack) / local_sync / blob_cache / archive_paths / dialogue / unit_visual / pixel_effect_library / live 回路（live_diff + live_watcher + legacy_gate） |
| `scripts/assets/` | 5 .gd | user_asset_service / user_asset_visual_adapter + 内置建筑素材 |
| `scripts/audio/` | 2 .gd | game_sfx（Sfx，含角色语音双轨接入）/ game_bgm（Bgm） |
| `scripts/ui/` | 4 .gd | ui_factory / ui_theme 等 |
| `scripts/ui_gallery/` | 9 .gd | 组件画廊支持（basic_pages/battle_page/cursor_page/frame_pages/layout_page/widgets 等） |
| `scripts/characters/` | 4 .gd | FreeCharacterSheet / character_animator / riding_frames（骑乘帧表）/ outfit_frames（换装图层合成） |
| `scripts/world/` | 2 .gd | terrain_material_parser + registry（studio 地形导出链路，世界引擎残留仅此） |
| `scripts/tests/` | 2 .gd | debug_test / test_skills |
| `scripts/` 根 | 6 .gd | settings / game_cursor / hint_bar / isometric_view / isometric_column_batch / sunlight_system |
| `ui/` | components 27 + srpg 27 + theme | Pixel* 组件库 / SRPG 子库（SrpgUi 工厂 + views 并入 + wardrobe_dialog）/ component_theme（token 唯一实现）；`ui/README.md` |
| `scenes/` | 21 .tscn | 见 entrypoints.md 场景表（+WorldMap/BuildingSample；另有演示 LuminaGlade.tscn） |
| `tests/` | 141 .gd | 126 契约（manifest）+ contract_manifest.json + gdtest/ + 探针（live_visual 等） |
| `tools/` | — | battle_cli / run_simulations + simulation_batch / autosim_* / export_studio_terrain(+_atlas) / prepare_building_demo / prepare_house_demo / studio_live_probe / run_studio_content_baseline |
| `data/` | — | campaign_difficulties / professions / skills / items / equipment / shop / story_bindings / battle_stages / outfit_frames / riding_frames .json + dialogue/ + battlefields/（仅 README；campaign.json 与 building_demo.json 已退役） |
| `config/` | — | startup.cfg / battlefield_materials.json / sunlight.json / README.md |
| `shaders/` | 28 .gdshader + 2 .inc | 9 通用（day_night_overlay / encounter_warp / flower_meadow_wind / forest_stage_wind / isometric_terrain_rotate / tilt_shift_dof / torch_halo / underwater_animal / weather_overlay）+ 19 battle_*（沉浸舞台环境特效：萤火/光柱/天气/屋顶/瀑布/水洼/脚印/建筑模型）+ battle_roof.gdshaderinc / battle_sky.gdshaderinc |
| `addons/` | 6 | breakpoint_mcp / panku_console / at-icons / gdtest / godot_autosim（pixelfx 已移除）+ **game_content_sdk（自研内容 SDK）** |
| `examples/` | — | content_sdk_demo/（SDK 独立演示客户端） |
| `assets/` | — | audio（部分迁 seed；voice/voice_registry.json 语音注册表）/ buildings（recipe.json）/ characters / character_art_registry.json / fonts / markers / props / tiles / ui（skills 图标 .webp）/ bg |
| `music/` `sound_effect/` `tiles/` `srpg-ui-prototype/` | — | BGM mp3 / 环境音效 / animals・decorations・heroes / SRPG UI 素材源 |
| `.dsh/` | — | skills：godot-debug（SKILL.md + tool-names.md）等本仓 skill |

## game-archive/（Node 22.12+，端口 4318）

| 路径 | 内容 |
| --- | --- |
| `README.md` | 权威自述：启动/数据根/插件协议/编辑战场进游戏流程 |
| `server/` | 55 .mjs 模块（各带 .test.mjs）：app(装配) / index / state / data-root / access / projects 系 / maps / levels / story / stages / releases / media-library / resource-tree / live-sync / godot-preview / editor-plugins / generations / trash / seed-builtin / seed-placeables / map-bundle-seed / legacy-map-document / mapThumbnail / asset-files / map-storage / reveal / balance（数值平衡）/ content_publish 系（content_keys + content_routes + content_publish_core） |
| `shared/` | 前后端共享 schema 15 模块：battlefield / block_layout / dialogue / stages / storyGraph / terrainColors / aiBatch / paging / battle_skill / skill_area / weapon / pixel_effect / footprint / skill_icons / worldMap（世界地图坐标）（+ .d.mts + 测试） |
| `src/features/` | projects / **maps（83 文件，最活跃；含 torchBrush/map3d：torchMarkers・amberTown・animals）** / campaigns（DialogueEditor・levelLogic・SkillSnapshotEditor）/ story / assets（资源管理器 + effectTimeline 特效时间轴 + WorldMapEditor 世界地图 + OutfitTab 换装图层）/ balance（数值平衡工作台）/ home / releases |
| `cli/` | batch-cli / commands / index / map-review(+data) / content-publish |
| `tools/`（GA） | pixelfx-* 五件套（bake/cues/import/skill-import/skills）/ battle-skill-expansion（技能池扩容 A/B 批） |
| `scripts/` `test/` `docs/` | 参数化建筑结构配方（export-amber / export-village / export-house / fit-cedar）/ 测试（含 parametric-buildings.test.mjs）/ 平台文档 |
| `server_data/` | 仓库内初始 projects.json（首启动复制到用户数据根） |
| `.env.example` | STUDIO_PORT / STUDIO_DATABASE / STUDIO_MAPS_ROOT / STUDIO_PLUGINS_ROOT |

## 用户数据（user://）

`settings.cfg` / `campaign_saves/` / `battle_saves/` / `battlefields/`（game-archive 导入）/ `custom_assets/` / `studio_projects.cfg`（含 `[development] battle_hot_reload` 开关与 SDK/legacy 项目门控）。

## 已删除（勿引用）

`game/main.gd`、`game/map_editor.gd`、`game/scripts/world/`（除 2 文件）、`game/scripts/ecology|animals|editor|debug`、`game/scripts/core/world_to_chapter.gd`、`game/addons/pixelfx/`、`game/assets/pixelfx_export/`、`game/config/ecology/`、`game/config/asset_source.cfg`、`game/scenes/CharacterMovementTest.tscn`、`game/scenes/PixelFxGallery.tscn`、旧示例战场 JSON（plains/river/ambush/mountain/last_stand/arena_1v1）、旧 5 群系 `*BattleStage.tscn`（并入 BattleStage.tscn）、`game/data/campaign.json`（战役配置改 studio 安装注入）、`game/data/battlefields/building_demo.json`。
