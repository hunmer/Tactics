# best_friend 职业套装交接 · 2026-12-16

## 当前状态

默认档案的网页换装预览已交付，见提交 `43ec827`。本轮没有待执行的生成任务，Gemini 浏览器控制已结束。用户最后确认技能已更新，尚未指定下一套职业或参考图。

用户最终选择整套职业换装。把 `best_friend` 视为含头发、脸、披风和装备的完整原皮。早期九部件方案已撤回，旧图层与中间 ZIP 仅供追溯。插件只做临时试穿，不写入角色数据。未要求修改 Godot 运行时或复制 LPC 素材。

## 接手入口

- [预览入口与套装扩展说明](../game-archive/README.md#角色换装预览)
- [默认档案套装清单](../game-archive/game_data/plugins/.projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/outfit-preview/outfits.json) 和 [动作帧映射](../game-archive/game_data/plugins/.projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/outfit-preview/cape/best_friend_6x25.json)
- [已导入的补充表和配套 JSON](../game-archive/game_data/plugins/.projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/outfit-preview/supplement/) 中使用 A、B 两组同名文件。已确认的本地生成稿位于 `gen/mannequin/64px_3h_editor15/best_friend/grid8/review/`，该目录可能不会随 Git 同步。

## 验证与边界

已检查 33 个动作共 138 个有效帧，原皮图对应格均非空。临时浏览器测试覆盖动作切换、帧数、试穿状态保持，以及基础和两组补充动作的同帧原皮对照。临时测试脚本已移除。尚未用第二套职业验证完整切换。

两个独立 Gemini 标签页已并发提交并各自返回有效 JSON。并发生图的吞吐量和稳定性尚未验证。若后续要求批量生成，先用两批验证，按各自表名核对文件与有效帧，避免把重叠参考帧重复导入。

## Suggested skills（建议技能）

- [sprite-to-mannequin](../.agents/skills/sprite-to-mannequin/SKILL.md) 管理动作库、参考图和本地浏览器操作经验。浏览器操作说明留在本地。
- [sprite-outfit-layer-workflow](../.agents/skills/sprite-to-mannequin/sprite-outfit-layer-workflow/SKILL.md) 是交给 Gemini 的流程。沿用整套模式，直接取透明 PNG 与 JSON，不让 Gemini 写代码处理图片。
- [octopath-sprite-sheet-72](../.agents/skills/octopath-sprite-sheet-72/SKILL.md) 用于 8×8 原始模板分批生成和像素检查。保持原角色参考图统一，重点核对披风与透明边缘。
- `ego-browser` 用于实际操作 Gemini。局部修图走图片右上角的编辑工具。下载扩展接管时先监听下载目录及分类子目录，持续无变化再提醒用户。
- `libtv-cli` 仅在动作库确实缺少素体动作时配合主技能使用。
