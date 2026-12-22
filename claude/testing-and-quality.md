# 测试与质量

> 命令相对仓库根；Windows 本机 godot 在 `D:/Godot/Godot_v4.7.2-stable_win64[_console].exe`（不在 PATH，需 `--godot` 传给 runner 或加 PATH）。

## 测试入口（金字塔）

| 层 | 命令 | 说明 |
| --- | --- | --- |
| 契约统一 runner（默认） | `python tools/run_contracts.py [--test NAME…|--group G|--changed|--all] [--jobs 1-4] [--godot 路径]` | manifest `game/tests/contract_manifest.json`：**126 契约 + 5 探针**（2026-12-22 起，+10：amber_walk/village_walk/cedar_pilot/bridge_deck/building_models/map_animal/minimap_preview/official_tree_wind/battle_mount/riding_frames）；五状态 pass/fail/timeout/environment-skip/executor-error；`--run-env-skip` 强制跑 env-skip 项。Windows 需显式 `--godot "D:/Godot/Godot_v4.7.2-stable_win64_console.exe"`（runner 默认走 macOS 路径） |
| 单契约（legacy 直跑） | `godot --headless --path game --script res://tests/<name>_contract.gd` | SceneTree 型，跑完即退 |
| 战斗 CLI | `godot --headless --path game --script res://tools/battle_cli.gd -- --scenario-json '<inline>'` | 退出码 0–4 |
| 批量模拟 | `godot --headless --path game --script res://tools/run_simulations.gd` | addons/godot_autosim 框架（`docs/battle_automation.md`） |
| gdtest 后端 | `python tools/run_contracts.py --backend gdtest` | Rust CLI 持久 worker 试点（tests/gdtest/） |
| Node 单测 | `node --test`（game-archive/server、shared、cli 的 *.test.mjs；根 tools/*.test.mjs） | 服务端/共享 schema/工具链 |
| Python 单测 | `python -m unittest`/`node --test`（tools/slice_*.test.*） | 切片/清单工具 |
| 战棋自测场景 | `scenes/SkillTest.tscn` | 64/64（技能池扩容后口径）；自动验收限制见 `rules/skill-item-system.md` |

## 基线台账（历史不改写）

| 日期 | 环境 | HEAD | 口径 | 结果 | 日志 |
| --- | --- | --- | --- | --- | --- |
| 2026-12-22 | Windows 4.7.2 | `5c778bf` | 126 契约（文档增量扫描轮，**未复测全量**；10 新契约已入 manifest） | 待下一轮复测建立新基线 | — |
| 2026-12-15 | Windows 4.7.2 | `caff832` + 未提交角色语音改动（battle_sfx/battle.gd/immersive 契约） | 118 契约 | **pass 105 / fail 10 / env-skip 3** | `%TEMP%/contract_run_mn6p8w3d` |
| 2026-12-12 | Windows 4.7.2 | `4300c4a4` + 未提交 torchBrush 改动 | 83 契约 | pass 76 / fail 3 / env-skip 4 | `.tmp/init_baseline_2026-12-12/` |
| 2026-11-19 | macOS 4.7.1 | `e3df43b` | 旧 110 契约 | pass 105 / fail 0 / env-skip 5 | `.tmp/init_baseline_2026-11-19/` |

### 2026-12-15 失败项（10；多数为表现层断言或 node 驱动环境问题，待查）

| 契约 | 错误摘要（日志抽查） |
| --- | --- |
| `battle_action_chain` | `B2 技能飘字节点数与 impact 呈现不一致: floats=2 expect=1`——演出重复/漏播断言 |
| `battle_automation` | runner assertion `script_exhausted=fail`（模拟脚本耗尽） |
| `battle_3d` / `immersive_stage` / `battle_levelup_flow` | 长耗时表现层契约 fail（45–52s，未逐一定性） |
| `battle_ui_components` | `行动指令应使用角色专属半身像`——单位菜单头像断言（疑与新视觉改动相关） |
| `pixel_fx_orientation` | `brave_heart 首事件与声音同步`/`不提前发声`——pixelfx cue 同步断言 |
| `studio_live_restart` | node 驱动进程退出码 1（3 项断言全挂，驱动内部失败） |
| `studio_content_baseline` | 驱动异常 `ENOENT ... releases\1\manifest.json`（P0 基线驱动找不到临时 release 清单） |
| `content_sdk_demo` | SDK 演示契约 fail（99s，疑依赖服务/夹具环境） |

env-skip 3 项：`immersive_battle_camera` / `sunlight_3d_gl` / `user_asset_source_live`（依赖显示/本机 HTTP 源）。多数契约日志含 `breakpoint_runtime could not listen 9081`（桥被占用噪音，非失败原因）。

### 2026-12-12 失败项（3，均疑与素材迁移中间态/未提交改动相关，旧记录）

| 契约 | 错误摘要 |
| --- | --- |
| `asset_entity_migration` | `ASSET_ENTITY_MIGRATION_FAIL: no duplicate in assets: buildings/medieval_watchtower/sheet.png`——素材迁移断言与盘上状态不一致（2026-12-15 已转 pass） |
| `dialogue_demo` | `ERROR: 原立绘已载入且首位角色高亮`（2026-12-15 已转 pass） |
| `ui_components` | 外部类常量解析失败（2026-12-15 已转 pass） |

## Lint / 静态检查

- `tests/ui_contract.gd`：静态扫描业务脚本禁直建 `Button/CheckButton/OptionButton.new()`（PASS 门禁）。
- 地形/素材类契约用固化 SHA-256 快照检测回归（改确定性会挂）。
- game-archive 侧 TypeScript 构建（`npm run build`）+ 每 server/shared 模块自带 .test.mjs。

## 质量风险与观察项

- **battle.gd 2969 行**、campaign_session.gd 1770 行：连续增长（battle.gd 已拆出 `battle/*_flow.gd` 四流），拆分建议见 `claude/report.md`。
- **跨端 schema 一致性**：game-archive/shared/*.mjs（15 模块）与 Godot battlefield_loader 是同一契约的两端实现，改字段必须两边同步改。
- 契约 110→83→118→126：旧世界/编辑器契约随子系统删除清理，2026-12 后随 SDK/live/剧情/小镇/pixelfx/技能扩容/环境演出/骑乘/建筑模型大量新增；manifest 与盘上 126 个 *_contract.gd 的对应关系以 `contract_manifest.json` 为准。新契约覆盖：暖石阶镇/松风村实图巡检（amber_walk/village_walk）、ch03 雪松（cedar_pilot）、桥面（bridge_deck）、参数化建筑模型（building_models）、装饰动物（map_animal）、小地图预览（minimap_preview）、树风（official_tree_wind）、骑乘（battle_mount/riding_frames）。
- 10 个 fail（上表）多疑与未提交角色语音改动、node 驱动环境（studio 服务/夹具未起）相关；提交语音系统前应复核 battle_* / pixel_fx_orientation 组。
- 拆分护栏沿用：terrain_generation SHA-256 零漂移类快照测试（存档在 docs/plans/split_report_*.md）。
