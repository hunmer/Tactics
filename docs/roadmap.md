# Roadmap — 后续可逐步完善清单

> 生成：2026-11-15（/init-project 扫描产出）；状态更新：**2026-12-15 第七轮全量清理**（HEAD `caff832`）——补 11-19 后两轮架构巨变的账：世界生态删除（12-12）、game-archive/studio 大迁移（12-12）、章回剧情幕/小镇/热重载/内容 SDK/语音（12-15）。已完成项归档、随世界删除失效项移除、载体变更项改写。
> 用法：从 P0 开始自上而下做；同一层内按前置依赖排序。每项给「做什么 / 为什么 / 前置 / 验收 / 规模」。
> 完成一项就把它标 ✅ 并在 `claude/changelog.md` 记一笔；本文档随进度滚动维护。
> **玩法元素差距**（对照高完成度战旗的胜负条件/增援/转职/经济等）另见 [gameplay_gap.md](gameplay_gap.md)，两份互补：本文管工程与内容管线，那份管玩法机制。

## 总览

| 层 | 主题 | 条目 |
| --- | --- | --- |
| **P0** | 堵漏（小时–天级） | 1 十个 fail 契约复核 + 语音音档落盘 · 2 campaign.json 退役引用核查 |
| **P1** | 保正确 & 收敛（天级） | 3 story ↔ 运行时差距映射表（**关键路径根**）· 4 双对话格式收敛 · 5 素材源/用户资产文档收尾 |
| **P2** | 内容扩张（story 目标态） | 6 职业扩 12→13 · 7 技能/道具后端扩容（前端 A20+B32 已落）· 8 战役章节扩容（studio 载体）· 9 新手引导对话接入 · 10 用户素材四向展开 |
| **P3** | 重构 & 打磨（有余力再做） | 11 装配层持续治理（battle.gd 2806 / campaign_session.gd 1678）· 12 SDK/legacy 双通道收敛 · 13 UI 组件库推广余项 · 14 CI/lint · 15 导出配置 · 16 音乐/语音扩容 |

### 依赖关系（箭头 = 前置）

```mermaid
graph LR
    A[P0-1 契约复核] --> G[P2-7 技能扩容]
    B[P1-3 差距映射表] --> C[P2-6 职业]
    B --> G
    B --> H[P2-8 战役章节]
    B --> I[P2-9 引导对话]
    J[P3-11 装配层治理] -.建议先于.-> H
```

---

## 已完成归档（2026-11-19 → 12-15 收口，细节见 `claude/changelog.md`）

**2026-12-12 第六轮（世界删除 + game-archive/studio 大迁移）：**

- **世界生态子系统整体删除** ✅：main.gd/map_editor.gd/scripts/world 大部/ecology/animals/editor/debug、8 个旧示例战场 JSON 移除；B1 就地战斗入口（P 键）随之删除，战斗固定 B2。旧 roadmap 的 P1-4（地形覆盖 7→11）、P1-5（B2 世界路径验证）、P3-14（生态双轨配置迁移）、P3-18（世界状态持久化）**全部随之失效移除**。
- **编辑器迁 game-archive 网页工作台** ✅：Node 22 服务（现 54 路由模块）+ shared 14 schema + cli + 前端 features；Godot 侧只留 `BattlefieldLoader` 严校验。
- **studio 内容管线** ✅：`scripts/studio/` 16 .gd（REST catalog/manifest/blob + installer + seed_content_resolver + live 热重载雏形）；素材迁 server/seed/content/ 固定档案 UUID。
- **SRPG 全幅 HUD** ✅：`ui/srpg/` 26 .gd + `srpg_battle_adapter` 只读翻译。
- **对话系统** ✅：`data/dialogue` + `studio_dialogue_overlay`（graph 格式）+ DialogueEditor。

**2026-12-15 第七轮（剧情幕/小镇/热重载/SDK/语音/舞台）：**

- **P0-2 清理脏文件** ✅：`data/battlefields/*.bak` 与 `assets/ui/tmp/` 均已不存在；`data/battlefields/` 现仅 README（building_demo.json 退役）。
- **章回剧情幕** ✅：`scripts/story/` 5 .gd（四类钩子 pre_battle/turn_start/boss_engage/battle_won）+ `data/story_bindings.json` + captions 演出（`story_captions_overlay` 复用 SRPG 对话视图）+ 幕标记 sidecar `<stem>.story.json` 幂等。
- **小镇 Hub** ✅：`campaign_town` 棋盘漫步 + NPC 气泡（user_assets dialogues 按 level/map 条件）+ 居民日语招呼。
- **战斗语音双轨（代码）** ✅：`battle_sfx.gd` 218 行 action/reaction 双轨 + VOICE_REGISTRY；**音档未落盘**（见 P0-1）。
- **参数化舞台** ✅：`BattleStage.tscn` + `battle_environment` 一战一场风场（替换旧 5 群系舞台）；**武器视觉层** `iso/weapon_visual`（不动结算）。
- **battle.gd 流拆分（第一波）** ✅：history/settlement/sprite/story_flow/test_cheats 五流拆出；本体仍 2806 行（见 P3-11）。
- **studio live 热重载** ✅：watcher→diff→campaign 三段式（`studio_live_watcher`/`studio_live_diff` + CampaignSession.prepare/commit_live_reload，`user://studio_projects.cfg` 开关）。
- **自研内容 SDK** ✅：`addons/game_content_sdk` 14 .gd（manifest v2 + RSA 签名 + blob store + 回滚 + LRU 资源 API + 离线 ZIP + examples demo）。
- **技能扩容（前端）** ✅：game-archive 侧 A20（20 技能）+ B32（平衡扩展 32）两批落地；**运行时池仍 8**（见 P2-7）。
- **campaign.json 退役** ✅：战役配置改由 studio 安装链路注入（`campaign_config.gd set_context`，未安装时引导安装；`docs/chapter_registry.md`、`docs/launch_scope.md`）。
- **职业扩 8→12** ✅（2026-12-15 实测 `data/professions.json` = 12 职业；story 目标 13，见 P2-6）。
- **测试基线**：manifest 83→**118 契约 + 5 探针**；2026-12-15 Windows 全量 pass 105 / fail 10 / env-skip 3（旧 3 fail asset_entity_migration/dialogue_demo/ui_components 已转 pass；新 10 fail 见 P0-1）。

---

## P0 — 堵漏（小时–天级，无前置，可立即做）

### 1. 十个 fail 契约复核 + 语音音档落盘 ⭐

- **做什么**：2026-12-15 基线的 10 个 fail 逐个定性修复：battle_3d / battle_action_chain（`B2 技能飘字节点数与 impact 呈现不一致: floats=2 expect=1`）/ battle_automation（script_exhausted）/ battle_ui_components（`行动指令应使用角色专属半身像`）/ immersive_stage / battle_levelup_flow / pixel_fx_orientation（`brave_heart 首事件与声音同步`）/ studio_live_restart（node 驱动 3 断言全挂）/ studio_content_baseline（`ENOENT ... releases\1\manifest.json`）/ content_sdk_demo（99s 超时）。台账见 `claude/testing-and-quality.md`。其中语音相关（battle_ui_components 等）大概率等 `.ogg` 落盘即转绿：`game/assets/audio/voice/voice_registry.json`（16 情绪槽 × 日语）已入库但音频文件全缺。
- **为什么**：基线 fail 10 是回归护栏的破洞；语音系统是未提交改动（`battle_sfx.gd` +63 / `battle.gd` +1 / 契约 +20），不收尾则基线永远红。
- **前置**：无。**验收**：`python tools/run_contracts.py --godot "D:/Godot/Godot_v4.7.2-stable_win64_console.exe" --all` 全绿（或 fail 清零 + 剩余项定性为 env 限制并录 manifest）。**规模**：中（语音素材生成 + 逐项定性）。

### 2. campaign.json 退役引用核查（小）

- **做什么**：campaign.json 与 building_demo.json 已退役（战场/战役内容均走 studio 安装）。全仓 grep 残留引用（docs / tools / 测试 fixture / README），清理或改指向 `docs/chapter_registry.md` 与 `docs/launch_scope.md`。
- **为什么**：新 agent 或旧脚本按文档找到不存在的文件会浪费一轮排查。
- **前置**：无。**验收**：`grep -r "campaign.json\|building_demo" --include="*.md" --include="*.py" --include="*.mjs"` 剩余引用全部是有意的历史记述。**规模**：小。

---

## P1 — 保正确 & 收敛（天级）

### 3. story ↔ 运行时差距映射表 ⭐（P2 的根）

- **做什么**：建 `docs/story_gap.md`（或并入本文）：13 职业 vs 12（只差哪些、素材在哪）、27 技能 vs 后端 8（**注意前端 A20+B32 已在 game-archive 落地**——映射对象是 studio release 内容 vs `data/skills.json` 运行时池的落差）、25 道具 vs 8、15 章 vs studio 已发布章节（`docs/chapter_registry.md` 口径）、8 角色 vs 现有单位命名。
- **为什么**：没有映射表，每次扩张都要重读 22 篇 story 文档；有了它，P2 各项可并行派发。现在多了「前端已扩/后端未跟」的双层落差，更需要一张表钉住。
- **前置**：无。**验收**：表覆盖 4 类内容全量 ID 对照 + 建议实现顺序 + 前端/后端两层标注。**规模**：中（纯文档）。

### 4. 双对话格式收敛（graph vs captions）

- **做什么**：当前两套并行——`studio_dialogue_overlay`（graph 格式，编辑器产出）与 `story_captions_overlay`（captions 格式，章回剧情幕）。评估统一为一种内核两种前端，或明确分工边界写入 `claude/overview.md`。
- **为什么**：`claude/report.md` 已列为并行态观察项：两套解析/演出/进度语义重复，长期双维护。
- **前置**：无。**验收**：决策落档（合并或分工），新增对话内容只有一个正确入口。**规模**：中（决策为主，重构量看结论）。

### 5. 素材源 / 用户资产文档收尾（小）

- **做什么**：`docs/user_assets.md` 按 studio 固定档案 UUID 迁移后的事实复核（换机器重建源的最小步骤、断网降级行为）；素材源三档配置（`user://asset_source.cfg`）在网页工作台时代的实际语义核对。
- **为什么**：该文档停留在 Godot 内编辑器时代，与 `docs/asset_entity_migration.md` 可能互相矛盾。
- **前置**：无。**验收**：文档与 `UserAssetService`/seed 管线实测行为一致。**规模**：小。

---

## P2 — 内容扩张（向 `story/` 目标态推进）

> **先做 3（差距映射表），再并行推进 6–10。** 运行时事实 = `data/` + studio 安装内容；`story/` 只准绳。

### 6. 职业扩 12→13 收尾

- **做什么**：按映射表补最后 1+ 个职业进 `data/professions.json` + 武器/成长（九键 growths 契约就绪：缺键逐键回退 `_GROWTH_FALLBACK`）；职业素材映射按现有 ch01/ch02/ch03 切片目录约定（旧 `tiles/heroes/` 24 png 口径已过时）。
- **前置**：3。**验收**：新职业过 `scenes/SkillTest.tscn` + 契约；studio 战场可引用。**规模**：小–中。

### 7. 技能/道具后端扩容（8→27/25）

- **做什么**：前端 A20+B32 已定义（game-archive），后端 `data/skills.json`/`data/items.json` 仍 8。把 studio release 中的技能批量落进运行时池：iconId 用 `'01'..'53'` 既有子集（**稳定契约勿重排**，未知 ID 回退默认图标）；新效果类型超出 damage/heal/aoe/buff/debuff 枚举时先扩 `systems/` 结算与 `battle_action_resolver`，**同步扩 automation 场景库**（新效果必须有 CLI 无头断言）；进商店的同步 `data/shop.json`。
- **前置**：3；P0-1（基线绿）更稳。**验收**：SkillTest + battle_cli 场景断言全绿。**规模**：大（分批）。

### 8. 战役章节扩容（studio 载体，向 story 15 章推进）

- **做什么**：战役容器已退役 data 载体（campaign.json 删除），扩容战场在 **game-archive 战役编辑器**：按 story 15 章产出章节 → 战场规格/敌方配置/first_clear/repeat 奖励/loot_table/解锁顺序 → release 发布 → 游戏侧 studio 安装（`campaign_config.gd set_context` 注入）。当前已发布章节数以 `docs/chapter_registry.md` 为准。
- **前置**：3（章节↔战场映射）；6/7 部分到位（章节引用的职业/技能存在）。**验收**：一条可从头打到尾的章节链 + campaign 存档/续玩正确（`campaign` / `campaign_battle_integration` 契约扩展覆盖）。**规模**：大（分批，内容制作为主）。

### 9. 新手引导对话接入

- **做什么**：按 `story/15_onboarding.md` 把首章开场对话接到 **Campaign 小镇/首关入口**。对话系统双格式已就绪（graph + captions），章回剧情幕的 pre_battle 钩子是现成挂点；`DialogueDemo.tscn` 仍为孤立演示，可降级为测试台。
- **前置**：3（引导文案依 story）；建议 8 先行（接首章即可）。**验收**：新开档可见引导对话且可跳过；无对话死路。**规模**：中。

### 10. 用户素材 render.mode 四向展开

- **做什么**：单图素材目前只有 `full` 等有限模式；做四向展开/切块模式（一张方块图 → 顶面+四侧面），扩展 descriptor `render` 协议 + `UserAssetVisualAdapter.bake_image()`。建筑素材四方向（`direction_mode=four_directions` + 4:1 sheet + `BuildingLayout`）走 recipe.json 独立契约（`docs/building_assets.md`），与本通道互不影响，可参考其帧选择公式。
- **前置**：5（文档复核）更稳，非硬依赖。**验收**：新契约（bake 结果像素断言）+ 工作台预览正确。**规模**：中–大。

---

## P3 — 重构 & 打磨（有余力再做，勿阻塞 P2）

### 11. 装配层持续治理（battle.gd 2806 / campaign_session.gd 1678）

- **背景**：第一波流拆分已出（history/settlement/sprite/story_flow/test_cheats 五流），但 battle.gd 仍 **2806 行**（连续三轮 +100 行级回涨：SRPG HUD → 沉浸舞台 → 剧情幕接线）；campaign_session.gd **1678 行**（+热重载 + 幕标记落盘）——证据与建议见 `claude/report.md`。
- **做什么**（增量拆分，沿用"模块 RefCounted + Callable 注入 + 同名薄委托"模式）：battle.gd 继续按流拆（下一个候选：语音/SFX 接线、升级演出、沉浸舞台接线）；campaign_session.gd 拆 `campaign_settlement` 结算簇与 live_reload 编排，autoload 收敛为档案路由 + 存储。
- **红线**：结算逻辑行为不得变（`campaign` / `battle_drop` / `battle_levelup_flow` 契约是护栏）；每抽一簇跑相关契约 + terrain 快照。
- **前置**：无。**验收**：每次抽取独立 commit、相关契约绿、无行为 diff。**规模**：中（分多次）。

### 12. SDK / legacy 双通道收敛

- **做什么**：`addons/game_content_sdk`（manifest v2 + 签名）与 studio 安装管线（legacy）并行，`studio_legacy_gate` 按项目回退开关保证两通道同数字结果。评估择一为主通道，另一条降级为迁移兼容层；明确签名/离线 ZIP 是否进主流程。
- **为什么**：双通道长期并行的维护成本（同一安装语义两处实现、两套测试）。
- **前置**：无。**验收**：决策落档 + `docs/content_sdk_acceptance.md` 更新；主通道单一。**规模**：中–大（决策先行）。

### 13. UI 组件库推广余项

- **现状**：`ui/components/` 27 件 + `ui/srpg/` 26 .gd（SRPG HUD 已是新体系）+ 根 `DESIGN.md` token 规范；campaign 七屏全量消费 ✅。
- **做什么**：迁移剩余老手搓 UI——**`battle_ui` 老四件**（最大头）与战斗设置页；按"改哪个界面迁哪个"渐进，不专门停功能做大迁移。
- **前置**：无。**验收**：被迁移界面过既有契约（`ui_contract` 静态扫描 + 画廊视觉对齐）。**规模**：中–大（按界面摊平）。

### 14. CI / lint 引入

- **做什么**：最小可行：脚本化跑 `node --test`（game-archive server/shared/cli）+ 冒烟契约子集 + GDScript 语法级检查（godot --check-only 或 headless parse）；本地一键脚本起步，GitHub Actions 视托管情况。runner 自带 JUnit 输出（`--junit`）；**Windows 注意 runner 必须显式传 `--godot` 路径**（默认取 macOS 路径）。
- **前置**：P0-1（基线绿）更稳。**验收**：一条命令出汇总。**规模**：小–中。

### 15. 导出配置（export_presets.cfg）

- **做什么**：建导出预设；排除 `addons/at-icons/`、`docs/`、`story/`、`tests/`、`plans/`、`.codegraph/`、`.tmp/`；验证导出包内 `user://startup.cfg` 回退、**战役内容来源**（campaign.json 退役后新装机器无内置内容——评估随包预装一份 studio release 或首启引导安装，衔接 `docs/launch_scope.md`）、Panku/Breakpoint 桥在发布版处置（建议禁用或仅 debug）；campaign 存档目录 `user://campaign_saves/` 与 `user://studio_projects.cfg` 随包说明。
- **前置**：无。**验收**：导出包在干净机器可跑主流程（Campaign 入口 → 打完一关 → 重启续玩）。**规模**：中。

### 16. 音乐 / 语音扩容

- **做什么**：`assets/music/` 现仍 night/normal 两曲；按 `story/12_audio_design.md` 补战斗曲/胜负面/环境变奏（seed-audio 内容经 studio 注入）；**语音**按 `voice_registry.json` 16 情绪槽批量生成/采购 `.ogg` 落盘（衔接 P0-1），扩角色覆盖（现仅部分角色有条目）。
- **前置**：无（语音部分与 P0-1 同批）。**验收**：进出战斗音乐切换正确无爆音；语音契约全绿。**规模**：中（素材为主）。

---

## 已知但暂不立项（记录在案）

- `plans/` 目录定位（开发计划存档 vs 本 roadmap 的关系，可日后合并）。
- `scenes/HomeEntry.tscn` / `Isometric3DTest.tscn` / `FlowerMeadowBattleTest.tscn` 等占位/探针场景的去留。
- `ai_difficulty` 评分系统与托管（autoplay）策略的进一步调参。
- 章回剧情幕内容扩容（`story_bindings.json` 绑定覆盖面）——等 P2-8 战役章节扩容时一并推进。
- ~~沉浸演出在 B1 模式下的完整验证~~（B1 已随世界引擎删除，条目失效）。
- ~~campaign 关卡加 B1 世界就地变体~~（同上，失效）。
