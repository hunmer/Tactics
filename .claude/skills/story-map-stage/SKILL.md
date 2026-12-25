---
name: story-map-stage
description: "为 Tactics 的剧情幕制作地图舞台：建场景地图、摆 NPC、写 trigger=story 的地图剧场，让章回剧情在地图上演出并保留底部对话框，再试演、截图和发布。用户要求「给剧情加地图」「这段对话改成在地图上演」「给某章某幕加走位、NPC 或劇場模式」，或要修改、排查已有剧情舞台时使用。普通战斗地图、只改台词文本、on_enter 或 manual 剧场不需要。"
---

# 剧情幕搬上地图舞台

流程播到某一幕时，若有场景地图的剧场以 `trigger: "story"` 绑定该幕，就在那张地图上演出。发布和实时同步会自动附带地图，**不要另建关卡**。字段、步骤和运行规则以 [docs/map_cutscenes.md](../../../docs/map_cutscenes.md) 为准，动手前先读其中的「步骤」表和「章回舞台」。

现成样例是「序章 · 纯白祭坛」和「第一章 · 边境望楼与西街口」，地图 ID 见该文档。

## 流程

1. **读剧本**。在 `game-archive/game_data/projects/<档案>/story/captions/` 找到目标幕，记下幕 id、`lines` 行号、speaker 和 `location`。`story.json` 的 `flows` 决定它在哪一章播放。
2. **找地图**。先查 `maps/*/info.json` 有没有合适的**场景地图**（`mapType: "scene"`）。战斗地图不能播剧场，只能参考它的素材和配色。同一地点的连续几幕共用一张图。
3. **选素材**。在 `game-archive/game_data/assets/<档案>/library.json` 按 `kind`（terrain / building / character）和名称筛选。建筑看 `render.footprint` 的占格。
4. **写生成脚本**。复制 [scripts/example_stage.mjs](scripts/example_stage.mjs) 到同目录改写，每张新图用一个固定的 UUID v4。先不带参数运行校验，通过后加 `--write` 写入项目。写完后脚本可删，地图数据才是交付物。只改几步剧场时，用工作台「剧场」标签页更快。
5. **试演**。下面的命令逐幕核对台词是否全部播完、有无剧场警告：

   ```bash
   node .claude/skills/story-map-stage/scripts/play_story.mjs --scene <幕id>,<幕id> --godot <Godot 路径>
   ```

6. **看画面**。加 `--shots <临时目录>` 逐句截图，至少看每幕的开场、有走位的句子和最后一句。通过试演不代表画面正确，遮挡和站位只能看图发现。
7. **补测试和文档**。把地图 ID 和幕 id 加进 `game/tests/cutscene_script_contract.gd` 的 `_check_story_maps()`，更新 `docs/map_cutscenes.md` 的舞台表，然后运行：

   ```bash
   python3 tools/run_contracts.py --test cutscene_script story_flow_preview
   cd game-archive && node --test shared/cutscene.test.mjs server/story-stages.test.mjs
   ```

   改到播放器、对话框或步骤类型时，再加 `cutscene_player town_cutscene story_captions campaign`。
8. **交付**。说明怎么看：重启工作台或重新发布，重启游戏后开新冒险，或在故事画布点「试玩」。已看过该幕的存档不会重播，网页样章不带舞台。按 [rules/game-recording.md](../../../rules/game-recording.md) 询问是否录制。

## 编排剧场

- **每幕自己摆位**。读档可能从任意一幕开始，开头用 `place` 放好所有演员，未出场的写 `null`。不要依赖上一幕的终点。
- **主角默认在场**。`playerUnits` 必须有一个单位，主角没参与的幕要 `place("leader", null)`，并在 cast 写 `leader: "@leader"`。
- **同名演员从 0 编号**。第一个写 `守卫`，第二个写 `守卫#1`。写成 `#2` 会找不到人。
- **每行台词恰好说一次，按原顺序**。不改写台词文本，旁白也要 `say`。
- **不用 `cinematic`**。底部对话框已占去约三分之一画面，再加黑边会挤掉舞台。
- **先走位再说话**。多人同时移动用 `async: true` 加 `joinMoves()`。走位期间对话框停在上一句，单段空档控制在 3 秒左右。
- **换地点**用 `camera(格子, 0)` 瞬切，配合 `place` 重新摆人。离画后要消失的角色，走到边缘再 `place(null)`。
- **环境变化**用 `weather("snow")` 等步骤，需要恢复的下一幕开头写 `weather("clear")`。

## 摆放地图

- 坐标原点在画面最上方，x 向右下，y 向左下。`(x+k, y+k)` 在 `(x, y)` 正前方，高的柱子、房屋和烛台放在演员前方会挡住人。高物放在 x 或 y 较小的后排，演员前方约 4 格内只放矮物。
- 相邻格高差超过 1 走不过去。高台每层加 1，逐层铺出台阶。
- 对话框挡住下方，镜头已自动上移。镜头焦点设在演员中间，不必手动补偿。
- 一次能看到焦点周围约 10 到 15 格。同图有两个时空（如灾变前后），两区至少隔 20 格，截图确认开场看不到后面的布景。
- `time` 是开场小时。夜戏靠 `light` 打亮演员所在区域，否则脸和动作看不清。
- 立绘出现在左右两侧，关键演员放在画面中间。

## 常见问题

| 现象 | 原因与处理 |
| --- | --- |
| 仍是全屏对话 | 剧场不是 `story`、`captions.scene` 不匹配、发布版没更新，或地图校验失败。先跑试演脚本，再看工作台日志中的「剧情舞台」警告 |
| `演员不存在` | cast 引用写错，多半是 `#n` 编号 |
| `无法走到` | 目标被建筑、水面或高差隔开。改目标格或补台阶 |
| 建筑是洋红色方块 | 素材索引没对上。`--studio-assets-root` 目录名必须以 `studio-godot-preview-` 开头，且含 `sources.json`。试演脚本已处理 |
| 发布返回 422「剧情舞台《…》无法发布」 | 按返回的 `path` 修地图。实时同步遇到同样问题只告警并退回全屏对话 |
| 契约只跑了一个 | `--test` 后面用空格列出多个名字，重复写 `--test` 只有最后一个生效 |

## 录制

```bash
node .claude/skills/story-map-stage/scripts/play_story.mjs --scene <幕id>,<幕id> --prepare
python3 tools/record_game.py .tmp/story.mp4 --driver "$PWD/.claude/skills/story-map-stage/scripts/record_story.gd" <上一条命令输出的两个 --arg>
```

录完删除 `--prepare` 建立的临时目录。没有显卡的 Linux 需要 Xvfb，软件渲染 1280×800 约 1 秒一帧，会超过录制工具的 10 分钟上限。这种机器上逐幕录制、降低分辨率或帧率，并在交付时说明。
