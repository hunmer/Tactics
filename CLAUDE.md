# Tactics — AI 上下文索引

## 项目简单介绍

Tactics 是一个 **Godot 4.7（GL Compatibility）等距回合制战棋游戏**（单体 Node2D/3D 正交），主入口 `res://scenes/Campaign.tscn`：存档选择 → 营地/小镇 Hub（棋盘漫步 + NPC 对话气泡）→ 关卡列表 / 世界地图（`WorldMap.tscn`，解锁状态由当前战役提供）→ 出征（先落盘快照再进战斗）→ 结算（首通/重复奖励 + 独立 RNG 掉落 + 升级差分演出）→ 回营地（权威文档 `docs/campaign_loop.md`）。战棋含胜利条件 rout/defend_turns/seize、波次增援、背击/夹击、行动历史【记录】Tab、战斗内升级演出、**章回剧情幕**（`scripts/story/` 四类钩子 + captions/演出）、战斗语音双轨（`battle_sfx.gd`，内置档案持有 15 人共 315 个 OGG，见 battle_voice 契约）、沉浸舞台（纯表现）、**参数化舞台** `BattleStage.tscn`（一战一场风场）、**战场环境演出**（云鸟/天气音效/河流倒影/装饰动物）、**骑乘系统**（上下坐骑=战棋行动）、**换装外观**（outfit_frames 外观键只用于渲染）、**职业进化树**（战前六高级兵种分支与晋升）与 **SRPG 全幅 HUD**（`ui/srpg/` 27 .gd + `srpg_battle_adapter` 只读翻译）；装备四槽（weapon/shield/staff/relic，`core/equipment.gd` 单一权威 + 双口径加成）。战役配置 `campaign.json` 已退役，改由 studio 安装链路注入（`campaign_config.gd set_context`）。

战场内容由 **game-archive 网页工作台**（本仓库自带 Node 22 本地服务，端口 4318）制作：地图/关卡/战役/素材/发布编辑器 + 前后端共享 schema + 插件协议，产出战场 JSON 与 studio release。游戏侧通过 **studio 内容管线**（`scripts/studio/` 15 .gd：REST 拉取 catalog/manifest/blob → 本地安装 → seed 内容解析 → **live 热重载**）消费；素材迁移至固定档案 UUID（`docs/asset_entity_migration.md`）。另有自研 **`addons/game_content_sdk`**（14 .gd：manifest v2 + RSA 签名验证 + blob store + 回滚，负责 studio 本地同步读取）。角色立绘走 LibTV 生成流水线（`docs/character_portraits.md`）。

运行 `godot --path game`。纯单机：磁盘持久化 = `user://settings.cfg`、`campaign_saves/`（冒险档案）、`battle_saves/`（战旗存档）、`battlefields/`（导入战场）、`custom_assets/`、`user://studio_projects.cfg`（live 热重载开关）；调试用 `game/config/startup.cfg`。

## 约定的规则（高优先级）

- **运行**：`godot --path game`。本机 Windows：`D:/Godot/Godot_v4.7.2-stable_win64.exe`（console 版 stdout 全缓冲：管道无输出 ≠ 没输出，看退出码）。主场景 Campaign.tscn；`config/startup.cfg` 可让 F5 直跳最近场景。
- **测试**：默认入口 `python tools/run_contracts.py`（manifest **126 契约 + 5 探针**；`--test/--group/--changed/--all/--jobs/--godot/--backend`）。**Windows 必须传 `--godot "D:/Godot/Godot_v4.7.2-stable_win64_console.exe"`**（runner 默认取 macOS 路径，不传直接 WinError 2）。最近全量基线 **2026-12-15：pass 105 / fail 10 / env-skip 3**（118 契约口径；2026-12-22 扩到 126 契约后未复测，台账见 `claude/testing-and-quality.md`）。单契约 `godot --headless --path game --script res://tests/<name>_contract.gd`；批量模拟 `tools/run_simulations.gd`；战棋自测 `scenes/test/SkillTest.tscn`。**地形/素材类契约用固化 SHA-256 快照检测回归——改确定性会挂**。game-archive 侧 `node --test`（server/shared/cli 各模块自带 .test.mjs）。
- **编辑器缓存坑**：运行态验证先确认新代码已加载；出现旧脚本缓存问题时再清理 `game/.godot/editor` 并重启编辑器；纯 headless / 文档改动无需此步骤。tab 缩进；文件名 `snake_case.gd`；顶部带 `## file.gd — 职责` 注释。
- **确定性契约**：内容 ID / 稳定 iconId（skill '01'..'53' 子集、items '01'..'08'、equipment '01'..'11'）**永不重排**；文件路径与显示名绝不能当随机种子；**冒险模式掉落用独立 RNG**（种子=战场 id+出征令牌），不触战斗随机流。
- **装备单一权威 + 双口径**：装备规则（四槽/职业限制/加成/容量）只改 `scripts/core/equipment.gd`；战斗 buff 加成 = base + `stat_bonus`，HP/MP 容量 = base + 装备（**不含 buff**），两口径勿混用；实际武器一律 `WeaponData.unit_weapon()`；equip/unequip 先落盘后内存、幂等。
- **冒险模式磁盘安全**（`docs/campaign_loop.md`）：出征先落盘快照+attempt 再进战斗；`settle_battle(token)` 幂等；购买先落盘后内存；限购周期=通关数；campaign 存档与 battle_saves 隔离（出征 `save_identity` 留空）。
- **结算与表现分离**：`battle_action_resolver.gd` 是共享结算内核，勿在演出层/srpg_battle_adapter/UI 复写结算（预测一律走 CombatSystem/SkillSystem.preview）；沉浸舞台、章回剧情幕、pixelfx 命中特效、语音同此约束——纯表现，不碰结算。建筑占用/重叠校验只走 `BuildingLayout`。
- **跨端 schema 一致性**：`game-archive/shared/*.mjs`（15 模块）与 Godot `battlefield_loader.gd` 是同一战场契约的两端实现，**改字段必须两边同步改**并跑各自测试。
- **studio 链路**：内容解析只走 `seed_content_resolver`（勿旁路直读 seed JSON）；live 热重载走 watcher→diff→campaign 热重载三段式（`studio_live_watcher`/`studio_live_diff` + CampaignSession.prepare/commit_live_reload）；studio REST 契约见 `plans/game-archive-execution-plan.md` §4；本地数字版和 live 均由 SDK 原位读取并复核大小与哈希。
- **章回剧情幕**：绑定匹配 `campaign_level_id` > `chapter.id`（`data/story_bindings.json`）；幕标记 sidecar `<stem>.story.json` 幂等（不改 campaign_profile_codec）；播幕期间 mode=ANIMATING 锁输入。
- **UI 走 DESIGN.md + 组件库**：新界面一律用 `ui/components/` Pixel* 组件（27 件）或 `ui/srpg/`（27 .gd）+ `component_theme` token，禁裸数字样式值 / 自建 StyleBox / 绝对定位 / 横向滚动（规范见根 `DESIGN.md`）；`tests/ui_contract.gd` 静态扫描禁直建 `Button/CheckButton/OptionButton.new()`。
- **视角只支持 4 正交角度**（0/90/180/270，`isometric_view.gd`）：素材其余角度有拼缝，勿放开连续角度。
- **骑乘/换装/环境演出只碰表现**：骑乘上下坐骑是战棋行动（同步地形范围与回退状态），但骑乘/换装外观（riding_frames/outfit_frames，外观键只用于渲染）、战场环境演出（battle_sky/河流/装饰动物 map_animal **不注册战斗单位、不消耗战斗随机数**）均不动结算。
- **`story/`（21 篇）是目标态设计 bible**，运行时事实是 `data/` 的 professions/skills/items/equipment JSON + studio 安装的战役内容——勿混用；差距见 `docs/gameplay_gap.md` 与 `docs/roadmap.md`；功能级目标态见根 `roadmap/`（16 篇）。
- **MCP 运行态调试按会话激活**（详见根 `AGENTS.md` 与 skill `godot-debug`）：工具默认不在工具表里，`tool not found` ≠ 没装 godot MCP，也不允许改用 bash 跑 godot 替代；先选代码测试，确需运行态时 preview-activate → activate；`dbg_launch` 必传 `scene`；验证用 `runtime_assert_*` 自动断言，不要 `print` 后肉眼判断。

> 详细命令、规范与禁忌见 [conventions.md](claude/conventions.md)；agent 工作约束见根 `AGENTS.md`。

## 文件索引

| 文件 | 用途 | 何时阅读 |
| --- | --- | --- |
| [claude/overview.md](claude/overview.md) | 架构总览、子系统边界、关键设计取舍 | **先读** —— 建立全局认知 |
| [claude/conventions.md](claude/conventions.md) | 命令、代码风格、内容规范、调试方法、安全边界 | 动手改代码 / 加内容前 |
| [claude/module-responsibilities.md](claude/module-responsibilities.md) | 子域职责划分、数据流、依赖方向 | 定位"某逻辑在哪/该改哪" |
| [claude/entrypoints.md](claude/entrypoints.md) | 引擎入口、10 autoload、21 场景表、Campaign/Game 启动流程 | 理解启动 / 入口 |
| [claude/public-interfaces.md](claude/public-interfaces.md) | 输入映射、SceneArgs/Settings/GameSession/CampaignSession 契约、studio REST/live 回路、章回剧情契约、JSON 战场 schema、信号表 | 理解跨场景/跨模块接口 |
| [claude/dependencies-and-config.md](claude/dependencies-and-config.md) | 依赖（6 addons：5 vendored + 自研 SDK）、全部配置文件、game-archive 环境变量 | 改配置 / 排查版本 |
| [claude/data-model.md](claude/data-model.md) | chapter/UnitData/装备双口径/冒险档案/存档模型/章回剧情 sidecar/SDK manifest v2/共享 schema | 理解运行时数据结构 |
| [claude/testing-and-quality.md](claude/testing-and-quality.md) | 测试机制（126 契约 + runner + autosim + node --test）、基线台账、质量风险 | 跑测试 / 评估改动风险 |
| [claude/file-map.md](claude/file-map.md) | 完整目录树、scripts 文件级地图 | 找具体文件 |
| [claude/faq.md](claude/faq.md) | 常见问题与定位路径（30 问） | 卡住时先查 |
| [claude/report.md](claude/report.md) | **代码自检报告**：结构/重复/可复用资产 + 复用守则 6 条 | 写新功能前先查"有没有现成的" |
| [claude/changelog.md](claude/changelog.md) | 本索引自身的生成/更新记录（最近 5 条） | 查索引何时/how 更新 |
| [DESIGN.md](DESIGN.md) | **UI 设计规范单一事实来源**：token 体系、六薄容器、禁忌、三档分辨率验收 | 写任何新 UI 前 |
| [docs/roadmap.md](docs/roadmap.md) | 后续完善项清单：优先级分层 + 前置依赖 + 验收方式 | 规划下一步工作 |

另有专题文档：`rules/`（4 篇 agent 规则：godot-tools-map 295 工具/49 可激活地图、mcp-debugging、autoplay-hosting、skill-item-system）、`story/`（21 篇目标态设计 bible + captions/maps/talks 资源子目录）、`roadmap/`（**16 篇功能路线图**：元素系统/地形效果/剧情编辑器/HD2D 升级等，目标态=可自定义剧情×可自定义地图）、`handoff/`（22 篇专题交接：isometric-rotation / game-sfx-system / immersive-battle-presentation / building-assets-front-back / campaign-save-hub / srpg-ui-prototype / game-archive / ch01-silver-tear-ford-map / weapon-equip-system / battle-stage-editor / npc-dialogue-bubbles / pixelfx-immersive-preview / story-flow / battle-skills-and-status / character-normal-map / parametric-buildings / best-friend-outfit-preview / mannequin-export-batches-01-07 / 8dir-turnaround-sprite-transfer / best-friend-actions-gemini-split / battle-npc-and-eight-direction-attacks / map-cutscenes）、`docs/`（campaign_loop 冒险权威 / map_cutscenes 地图剧场（走位+面对面气泡+镜头，地图文档 `cutscenes`，两端 schema `cutscene_script.gd`↔`shared/cutscene.mjs`） / scene_portals 场景出入口（室内外切图，地图文档 `portals`，两端 schema `scene_portals.gd`↔`shared/portal.mjs`） / chapter_registry / launch_scope / asset_entity_migration / character_portraits / building_assets / battle_automation / test_automation / startup_config / user_assets / gameplay_gap / battle_skill_* 三篇 / archive_flow / branch_data_semantics / lumina_effects / outfit_catalog 选款档案 / feature_map.json+.html）、`plans/`（game-archive-execution-plan 等 3 篇）、`skills/`（真身技能目录：character-sprite-actions 等）、`ui/README.md`（UI 组件库）、`game-archive/README.md`（网页工作台权威自述）。

## 模块索引

本仓库是**单体 Godot 游戏 + 自带网页工作台**，无多包管理器子工作区。源码子域统一在 [claude/module-responsibilities.md](claude/module-responsibilities.md) 描述；vendored 与自研模块见下表。

| 模块 | 职责 | 索引 |
| --- | --- | --- |
| `game/addons/breakpoint_mcp/` | vendored 调试插件（loopback JSON 桥接编辑器 9080 / 运行时 9081，v1.23.0） | [addons/breakpoint_mcp/CLAUDE.md](game/addons/breakpoint_mcp/CLAUDE.md) |
| `game/addons/panku_console/` | vendored 游戏内 `~` REPL 控制台 v1.7.9（autoload `Panku`） | 上游 README |
| `game/addons/at-icons/` | vendored SVG 图标库 v1.6.0（插件未启用） | 上游 README |
| `game/addons/gdtest/` | vendored gdtest Rust CLI 运行时侧（worker + Gdt 断言/mock + gdUnit4 兼容层） | 上游 README |
| `game/addons/godot_autosim/` | vendored 通用对局模拟框架（adapter+bot+runner+report） | 上游 README |
| `game/addons/game_content_sdk/` | **自研内容 SDK**（manifest v2 + RSA 签名 + blob store + 回滚 + LRU 资源 API + 离线 ZIP；examples/content_sdk_demo 独立客户端） | 各 .gd 头注释 |
| `game-archive/` | **网页工作台**（Node 22 服务 55 路由模块 + shared 15 schema + cli + 前端 features） | [game-archive/README.md](game-archive/README.md) |
| `skills/` + `.agents/skills/` | 22 个项目内 agent 素材生成 skill（像素流水线脚本；skills/ 为真身目录，.agents/skills/ 部分为 symlink stub） | 各 skill 目录 |

```mermaid
graph TD
    subgraph 冒险模式（当前主入口）
        Camp[Campaign.tscn + CampaignSession autoload<br/>存档/小镇/关卡/商店/装备/出征结算/热重载]
        CampScr[scripts/scenes/campaign_*.gd<br/>七屏 UI 全 Pixel* 组件]
        Town[campaign_town + town_*<br/>小镇棋盘 + NPC 气泡（user_assets dialogues）]
        WorldMap[campaign_world_map + WorldMap.tscn<br/>世界地图（解锁状态由战役提供）]
    end
    subgraph 战棋战斗子系统
        Core[scripts/core/ 纯逻辑<br/>battlefield_loader/装备/建筑/图标]
        Sys[scripts/systems/<br/>结算+AI难度+背击夹击+交换+状态兼容]
        Battle[scripts/scenes/battle.gd 2704 行 + scripts/battle/ 46 .gd<br/>演出/SRPG HUD/历史/升级/沉浸舞台/剧情幕/骑乘/拆分流]
        Story[scripts/story/ 章回剧情<br/>四类钩子+captions+sidecar]
        Chars[scripts/characters/<br/>riding_frames 骑乘 + outfit_frames 换装]
        Iso[scripts/iso/ 29 .gd<br/>Camera3D/柱地形/风场/河流/天空/武器视觉/建筑模型]
    end
    subgraph game-archive 网页工作台 + studio 管线 + 内容 SDK
        GA[game-archive Node 22 服务 :4318<br/>maps/levels/story/stages/素材/插件/发布/数值平衡]
        Studio[scripts/studio/ 15 .gd<br/>REST 拉取/安装/seed 解析/live 热重载]
        SDK[addons/game_content_sdk 14 .gd<br/>manifest v2 + 签名 + blob store]
    end
    Campaign[scenes/Campaign.tscn 主入口] --> Camp --> CampScr --> Town
    Camp --> WorldMap
    Camp -- "prepare_battle/settle_battle/live_reload<br/>campaign_battle_bridge" --> Battle
    Battle --> Sys --> Core
    Battle --> Story
    Battle --> Iso
    Battle --> Chars
    GA -- "战场 JSON / release blob" --> Studio
    GA -- "manifest v2" --> SDK
    Studio -- "本地原位读取" --> SDK
    Studio -- "seed 内容（音乐/地形/立绘/战役配置）" --> Core
    GA -. "共享 schema（battlefield/block_layout/dialogue/worldMap）" .- Core
```

## 扫描状态

- **更新时间**：2026-12-22（第八轮增量：**战场天气/环境表现（云鸟/河流/装饰动物）+ 换装系统（18 职业 338 帧）+ 素体 sprite 流水线 + 骑乘系统 + 职业进化树 + 世界地图 + 数值平衡工作台 + 参数化建筑模型 + 沉浸近战挥击**；HEAD `5c778bf`，130 commits（12-15 起），Windows，Godot 4.7.2，工作区干净）。
- **已扫描**：根目录全部源码结构（`scripts/` 205 .gd〔battle 46 / scenes 35 / iso 29 / core 21 / studio 15 / systems 14 / campaign 9 / ui_gallery 9 / story 5 / assets 5 / ui 4 / characters 4 / world 2 / tests 2 / audio 2 / 根 6〕、`ui/` components 27 + srpg 27、`tests/` 126 契约 + 5 探针、21 .tscn、28 .gdshader〔9 通用 + 19 battle_*〕+ 2 .inc、6 addons、game-archive 全仓〔server 55 .mjs / shared 15 / src/features 275 ts·tsx·mjs〕、`data/`+`config/` JSON〔+outfit_frames/riding_frames〕、`rules/`+`story/` 21 篇+`handoff/` 21 篇+`roadmap/` 16 篇+`docs/`+`plans/` 文档级、`skills/` 真身 + `.agents/skills/` 22 skill、根 `tools/` 新增换装/骑乘导入 5 件 + bake_building_relief.mjs、gitignored `gen/`〔素体/植物/树/音频生成输出〕）。
- **运行态验证**：最近全量基线 **2026-12-15 pass 105 / fail 10 / env-skip 3**（118 契约口径）；2026-12-22 扩到 126 契约后**未复测全量**（本轮零代码改动，按「不盲目跑全量」未执行；台账见 `claude/testing-and-quality.md`）。
- **功能依赖图谱**：`docs/feature_map.json` + `feature_map.html` 已更新 —— **14 顶级功能类 / 83 功能节点（+6）/ 923 代码文件 100% 覆盖**（shared 多挂、vendored 5 目录、unmapped 显式列出；`feature_map.py all` check 全过，HTML 641430 字节）。新节点：campaign.worldmap / characters.outfit / battle.mount / battle.env / buildings.model / editor.balance。
- **跳过**：`.godot/`（引擎生成）；`.tmp/`（跨机调试工作目录）；`gen/`（gitignored 生成素材）；`.libtv/`（LibTV 缓存）；二进制素材 `.png`/`.mp3`/`.webp`；引擎生成物 `.import`/`.uid`。
- **下一步建议**：① 复测 126 契约全量基线；② `.agents/skills/sprite-to-mannequin` symlink stub 目标不存在（broken，需修复或删除）。完整清单见 [docs/roadmap.md](docs/roadmap.md) 与根 `roadmap/`（16 篇功能路线图）。
