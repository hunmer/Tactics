# 选择验证方式

从仓库根执行。先用 `python3 tools/run_contracts.py --list` 查名。Windows 可将 `GODOT` 指向本机 Godot 控制台程序，或传 `--godot`。`--dry-run` 只检查选项与命令。

| 改动 | Godot 契约名（接在 `--test` 后） | 工作台测试（从 `game-archive/` 运行） |
| --- | --- | --- |
| 出入口与落点 | `scene_portals` | `node --test shared/portal.test.mjs src/features/maps/portalLanding.test.mjs` |
| 地图剧场 | `cutscene_script cutscene_player town_cutscene` | `node --test shared/cutscene.test.mjs` |
| 支线与对白 | `town_sidequests town_talk_lines battle_talk` | 关系图排版另测 `node --test shared/supportLayout.test.mjs` |
| 固定布局 | `ui` | 依[布局规则](../rules/ui-layout.md)检查场景唯一节点 |
| 冒险与战斗 | `campaign battle_drop shop_catalog` | [接缝测试](../game-archive/claude/testing-and-quality.md) |
| 内容来源 | `studio_local_sync studio_live_diff` | [SDK 验收](../docs/content_sdk_acceptance.md) |

## 登记差异

2026-12-25 扫描时 [manifest](../game/tests/contract_manifest.json) 登记 132 项普通契约和 5 项探针。运行器另报 `bridge_deck_contract.gd`、`minimap_preview_contract.gd` 两个文件未登记。`--all` 按清单选取，无法涵盖上述两项。`known_status` 是登记值，最近一次执行结果以对应的报告为准。

独立 SceneTree 契约可用 `godot --headless --path game --script res://tests/<name>_contract.gd`。场景探针按各自驱动启动。详见[运行器参数](../docs/test_automation.md)、[战场自动化](../docs/battle_automation.md)和[调试规则](../AGENTS.md)。
