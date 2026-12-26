---
name: story-map-stage
description: 为 Tactics 剧情幕制作、试演或排查 trigger=story 的地图舞台。普通战斗、manual、on_enter 和纯对白修改另走对应流程。
---

# 剧情舞台

先查 [剧场语义](../../../docs/map_cutscenes.md)。按幕 id 查档案里的 `story/captions` 和 `story.json`。同地点优先复用场景地图。发布与实时同步自动附带舞台，无需另建关卡。

1. 从档案素材库选择地形、建筑和 NPC，按实际 footprint 摆放。复制 [可执行示例](scripts/example_stage.mjs)，新图使用固定 UUID v4。无参数先校验，确认目标后加 `--write` 会覆盖同图并递增修订。
2. 每幕可能独立读档。[生成器](scripts/stage_builder.mjs) 在写入前核对演员、摆位和台词。主角默认在场，缺席也要绑定 `@leader` 并用 `place` 设为 null。同名第二人用 `守卫#1`。台词按原行号从 0 开始，包含旁白。底部对白框已经占屏，勿加黑边。
3. 高物放后排。坐标 x 向右下、y 向左下，演员正前方约 4 格内避免高物。相邻高差超过 1 需补台阶。镜头自动上移，对准演员中间，左右留给立绘。昼夜按 time 和局部光核对。同图两处布景应避免相互入镜。
4. 多人同走用 `async` 和 `joinMoves()`，对白空档尽量控制在三秒内。换地点用零秒镜头和重新摆位。下一幕按需重置天气。
5. 从仓库根运行 `node --test .claude/skills/story-map-stage/scripts/stage_builder.test.mjs game-archive/test/content_interfaces.test.mjs`。新舞台补入 [Godot 用例](../../../game/tests/cutscene_script_contract.gd) 后选测 `cutscene_script story_flow_preview`。改播放器再测 `cutscene_player town_cutscene story_captions campaign`。
6. [试演脚本](scripts/play_story.mjs) 用 `--scene 幕id,幕id --godot 路径` 逐幕检查。按 [调试规则](../../../.dsh/skills/godot-debug/SKILL.md) 获授权后用 `--shots 临时目录` 检查开场、走位和末句的遮挡。录制用 `--prepare` 输出的参数配合 [录制驱动](scripts/record_story.gd) 和 [实录流程](../../../rules/game-recording.md)，完成后清理本次临时目录。

仍是全屏对白时检查幕绑定、版本和工作台告警。发布遇到无效舞台会拒绝，实时同步则回退。已看过的幕不会重播，用故事画布试玩或新冒险核对。
