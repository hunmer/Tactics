# 地图剧场（cutscenes）交接 · 2026-12-24

## 当前状态

用户已有 `story/captions` 剧情、若干地图和沉浸式演出，希望把单独弹出的 captions 对话改成在 Godot 地图上让人物**面对面对话、镜头跟随、自己走到目标点**，并能在 studio 地图上绑定多个剧场。按「先跑通最简 demo」的计划，M1–M5 已全部实现：

- **数据**：地图文档顶层可选 `cutscenes` 数组，一张图可挂多个剧场。8 种 op：`cinematic / camera / follow / move / face / say / wait / join`。`say.line` 引用 captions 幕的第 n 行，`cast` 把 captions 的 speaker 映射到地图单位，所以台词不在剧场里重写。单位引用写 `@leader` 或单位的 asset_id / characterId / 显示名，同一素材多次出现时加 `#n`。完整说明见 [map_cutscenes.md](../docs/map_cutscenes.md)。
- **Godot**：目前只支持场景地图（`mapType: "scene"`，即 `campaign_town`）。
  - 有演员的台词显示为头顶气泡，旁白或没有演员的台词显示为对话框。
  - 点击、Enter 或空格推进，Esc 跳过。跳过时进行中的走位用 `Tween.custom_step` 快进到终点，结果和完整播放一致。
  - `on_enter` 剧场在冒险模式首次进入时播放一次。已看标记在播放前写入 story sidecar，键为 `cutscene:<地图 id>`。
- **studio**：地图编辑器新增「剧场」标签页。
  - 表单编辑元数据，`cast` 和 `steps` 用 JSON 文本框编辑并即时校验；
  - 辅助功能：插入选中格、点击台词参考插入 `say.line`、提示地图上找不到的演员；
  - 「在 Godot 测试」用当前编辑快照启动场景测试并播放该剧场（`--cutscene=<id>`）。服务端把引用的 captions 章节内嵌进快照的 `cutscene_captions`，只用于预览，不进入发布产物。
- **Demo**：灰石关驿站（`fr_greystone_pass_inn`，地图 UUID `d4d35c80-…`，revision 已 +1）。
  - `inn_council_rift`（on_enter）：引用 ch02「兄弟决裂」幕第 0–2 行。旁白之后，队长走到主和派议员身旁面对面对话，驿站长异步走近插话。
  - `refugee_aunt_plea`（manual）：纯文本台词，用 `npc_refugee#0` 和 `npc_refugee#1` 区分两位难民。

- **批量剧场（第二轮）**：其余 32 张地图新增 64 个剧场，地图上暂时没有的同伴用 cast 写显示名占位（台词退成带名字的对话框），自写旁白用 `actor: "narrator"`。清单见 [map_cutscenes.md](../docs/map_cutscenes.md)「已写剧场的地图」。全部通过共享 schema 校验，captions 行号都在范围内，**但没有逐个实机试播**；其中 29 个在场景地图上可以直接播，35 个在战斗地图上，要等 M6 才能播。

**未做人眼验收**：开发机是 Linux，没有显示器、Xvfb 或浏览器。Godot 的实际画面（气泡位置、朝向观感、走位节奏）和网页剧场面板的交互都还没人看过，接手后第一件事应在 Windows 上实看这两个剧场。

## 接续入口

| 要查什么 | 入口 |
| --- | --- |
| 解析/校验（宽容：坏剧场或坏步骤丢弃并 warning）、单位引用、`say` 展开 | [cutscene_script.gd](../game/scripts/story/cutscene_script.gd) |
| 播放器：步骤编排、async/join、同一演员串行、打字机、推进与跳过；只调用 host 鸭子接口（接口清单在文件头） | [cutscene_player.gd](../game/scripts/story/cutscene_player.gd) |
| 小镇舞台 host：寻路避人、台阶限制复用 `_can_cross`、气泡复用 `town_bubble`、对话框复用 `story_captions_overlay`（battle_mode） | [town_cutscene_host.gd](../game/scripts/scenes/town_cutscene_host.gd) |
| `play_cutscene` / `play_entry_cutscenes` / `_staging` 输入屏蔽 / `set_follow_target` | [campaign_town.gd](../game/scripts/scenes/campaign_town.gd)（文件末尾「地图剧场」段） |
| 冒险模式的点击转发与进入触发 | [campaign_main.gd](../game/scripts/scenes/campaign_main.gd) `_on_town_click` / `_unhandled_input` / `_build_town` |
| loader 透传 `cutscenes` 和 `cutscene_captions` | [battlefield_loader.gd](../game/scripts/core/battlefield_loader.gd)，chapter 组装后的 6b 段 |
| Web 端严格 schema 与编辑器辅助（与 GDScript 同一契约，**改字段两边同步**，测试断言两端 OPS 一致） | [cutscene.mjs](../game-archive/shared/cutscene.mjs)；保存校验接在 [battlefield.mjs](../game-archive/shared/battlefield.mjs) `inspectPreserved` |
| 剧场面板 | [CutscenePanel.tsx](../game-archive/src/features/maps/CutscenePanel.tsx)，挂在 `MapEditorPanels.tsx` 的 `cutscene` 标签 |
| 预览 `cutscene` 参数与 captions 内嵌 | [maps.mjs](../game-archive/server/maps.mjs) `godot-preview` 路由与 `cutsceneCaptions`；[godot-preview.mjs](../game-archive/server/godot-preview.mjs) |

命令行试播：`godot --path game res://scenes/Battle.tscn -- --studio-map-preview=<快照.json> --cutscene=<id>`。快照是 `info.json` 的 `document` 合并 `blocks.json`。

## 设计取舍与坑

- **只做场景地图**：场景地图没有结算，走位直接调用 `grid.place_unit`，终点只在本次会话内保留，不写存档。走动过的居民以终点为新的闲逛中心（`_homes` 更新）。战斗地图必须遵守纯表现约束，见「后续」。
- **气泡不能挂在 `_bubbles` 下**：`_set_cinematic` 会把 `_bubbles` 整个隐藏。演出期间也**不能**设 `_talking`，否则 `town_bubble._suppressed()` 会把气泡藏起来。所以新增了独立的 `_staging` 标志，用来屏蔽输入、闲逛和闲聊调度。
- **冒险模式的点击先被 `_screens` 的 GUI 层吃掉**，所以要在 `_on_town_click` 里转发给 `cutscene_advance()`。按键由播放器的 `_unhandled_input` 先处理（节点更深），`campaign_main._unhandled_input` 在 staging 时直接让路。
- **`applyEdit` 只拦截地形错误**，剧场问题只会降级为警告，到保存时才被服务端 400 拒绝。所以面板写入前先用 `cutscenesProblem` 校验整个列表（含 id 重复）。
- **GDScript 项目把 Variant 推断警告当错误**：`var x := 返回 Variant 的函数()` 会编译失败，要显式写 `: Variant`。另外不能把协程存成变量再 await。
- **headless 契约前要先跑 `godot --headless --path . --import` 预热**，否则 class cache 和 imported 贴图缺失，会报一串 `SrpgSkin` 等错误。预热会顺带生成 `game/scripts/campaign/support_graph.gd.uid`，这个文件不属于本次改动，没有提交。
- 7GB 内存的机器上，一次跑 `node --test shared/ server/` 全量会被 OOM kill（137），Godot 回归改成 `--jobs 1` 串行跑。

## 验证记录

- `python3 tools/run_contracts.py --godot <linux godot> --no-warmup --jobs 1 --test …`：16/16 通过。包括新增的 `cutscene_script`、`cutscene_player`、`town_cutscene`，以及受影响的 `story_captions`、`story_flow_preview`、`campaign_town_movement`、`campaign_town_bubbles`、`campaign_town_npc`、`town_sidequests`、`town_talk_lines`、`building_occlusion`、`amber_walk`、`battlefields`、`game_archive_battlefield`、`ui`、`campaign_ui`。回归在当天最新提交（`2ab9332`）之后执行。
- `town_cutscene` 用真实灰石关地图覆盖了以下场景，约 50 秒：
  - 旁白框，以及议员说话时队长已站到其身旁、两人互相朝向；
  - 驿站长异步走近，结束后解锁输入、黑边收起、镜头回到队长；
  - `#1` 引用加 Esc 跳过（预览不会退出）；
  - `on_enter` 只播放一次，且播放前已写入标记；
  - 目标格被占时改走邻格。
- node：`shared/cutscene.test.mjs`、`server/maps.test.mjs`（新增预览剧场用例）、`levels`、`story`、`storyGraph` 共 63 项通过、1 项跳过。`npm run build`（tsc + vite）通过。
- 已有问题，与本次无关：`shared/battlefield.test.mjs` 读取不存在的 `server_data/` 夹具目录，撤掉本次改动后同样失败；runner 提示 `bridge_deck` 和 `minimap_preview` 契约未登记到 manifest。

## 后续

1. **在 Windows 上实看**两个 demo 剧场和网页面板，按观感调整 `WALK_STEP_SECONDS`、`RUN_STEP_SECONDS`、打字速度 `REVEAL_CHARS_PER_SECOND` 和镜头时长。
2. **战斗地图 host（M6）**：在 `battle_story_flow` 的战前和战后钩子里接入，幕里有剧场就走播放器，否则退回 captions 对话框。约束：不调用 `grid.place_unit`，结束时 sprite 回到逻辑格位，不消耗战斗随机数，播放期间 mode=ANIMATING。
3. **`manual` 剧场的游戏内触发**：比如和某个 NPC 交谈、走进某片区域、完成任务。
4. 可视化时间轴和走位编辑器，取代 JSON 文本框；新增 op：出场/退场、表情和动作切换、音效和 BGM、分支选项。

## Suggested skills

- `godot-debug`：确实需要桌面画面或断点时使用，逻辑验证仍优先走现有 headless 契约。
- `game-archive-cli`：查询或编辑实时档案、处理修订冲突。
- `ego-browser`：验证剧场面板的表单、校验提示和「在 Godot 测试」按钮。
