# 选择验证方式

从仓库根执行。先用 `python3 tools/run_contracts.py --list` 查名。Windows 可将 `GODOT` 指向本机 Godot 控制台程序，或传 `--godot`。`--dry-run` 只检查选项与命令。

| 改动 | Godot 契约名（接在 `--test` 后） | 工作台测试（从 `game-archive/` 运行） |
| --- | --- | --- |
| 出入口与落点 | `scene_portals` | `node --test shared/portal.test.mjs src/features/maps/portalLanding.test.mjs` |
| 地图剧场与章回舞台 | `cutscene_script cutscene_player town_cutscene story_flow_preview` | `node --test shared/cutscene.test.mjs server/story-stages.test.mjs` |
| 支线与对白 | `town_sidequests town_talk_lines battle_talk` | 关系图排版另测 `node --test shared/supportLayout.test.mjs` |
| 桥面与小地图 | `bridge_deck minimap_preview` | 分别检查通行与渲染高度、按压与拖动预览 |
| 固定布局 | `ui` | 依[布局规则](../rules/ui-layout.md)检查场景唯一节点 |
| 战斗开场与热重载 | `studio_presentation_scene story_captions battle_hot_reload battle_hot_reload_ui campaign_battle_integration` | 检查对话顺序、教学、预建交接与提交失败回退 |
| 战役项目切换 | `studio_install studio_local_sync studio_projects_startup studio_live_restart project_content_context` | 检查版本迁移、旧包剧情补读、启动恢复和切换失败后原项目可用性 |
| 战役热重载 | `battle_live_session battle_hot_reload_ui battle_hot_reload` | 验证多次准备、跨项目拒绝、库存隔离、写失败重试和场景交接 |
| 战斗输入与城镇移动 | `battle_key_input battle_turn_visibility campaign_town_movement` | 方向键重复、技能确认、地图缩放和城镇跟随 |
| 移动与撤销 | `battle_movement battle_mount battle_unit_menu battle_action_history` | 检查子菜单返回、占位、朝向、光标、骑乘模式及回溯 |
| 战斗预览与行动 | `pincer_marks battle_action_chain battle_levelup_flow battle_talk` | 检查路径和标记。伤害数字由 `HitFeedback` 显示，治疗与闪避走通用飘字层 |
| 环境与地块 | `battle_environment official_tree_wind battlefield_render isometric_column_projection building_occlusion` | 检查植被风摆、雨中灯光、斜光边界、跨块瀑布、倒影回收、景深、脚印、投影和遮挡 |
| 战役整备 | `equipment equipment_integration campaign campaign_ui` | 检查装卸与补领、出征限制、写入失败回滚、通知次数及转职换装 |
| 冒险与交易 | `campaign battle_drop shop_catalog campaign_save_recovery` | [接缝测试](../game-archive/claude/testing-and-quality.md) |
| 内容来源 | `studio_local_sync studio_live_diff` | [SDK 验收](../docs/content_sdk_acceptance.md) |

运行器返回成功后仍需检查日志中的脚本错误和退出泄漏。多个 headless 实例争用调试端口 9081 时，用 `--jobs 1` 复测受影响的契约。

[存档故障夹具](../game/tests/fixtures/faulty_profile_store.gd) 供战役、装备集成、存档恢复和热重载契约共用。`fail_saves` 默认开启，关闭后使用同一目录重新写入，验证失败回滚与重试。

带音效的战斗契约在销毁场景后调用 [音效清理夹具](../game/tests/fixtures/sfx_cleanup.gd) 停止池中播放器，断言混音线程已释放播放实例。自行创建的 `CampaignSession` 节点由对应契约统一释放。

## 契约登记

[清单](../game/tests/contract_manifest.json) 登记 134 项普通契约和 5 项探针。`bridge_deck` 归入 `battle-3d-editor`，`minimap_preview` 归入 `battle-presentation`。两者均串行执行，保留正常渲染和帧时序。

新增契约后同步核对 `groups` 计数，执行 `python3 tools/run_contracts.py --list` 检查漏登和失效路径。`known_status` 记录登记状态，当前结果以实际运行报告为准。

独立 SceneTree 契约可用 `godot --headless --path game --script res://tests/<name>_contract.gd`。场景探针按各自驱动启动。详见[运行器参数](../docs/test_automation.md)、[战场自动化](../docs/battle_automation.md)和[调试规则](../AGENTS.md)。
