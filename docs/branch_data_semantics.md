# 内置主线的选择与后果

[章节登记](chapter_registry.md)和[内容契约](../game-archive/test/content_interfaces.test.mjs)检查章内跳转、分支后果、路线与结局。ch11 选择决定下一章。ch13b 只写旗标，继续战斗。ch15a 使用 `ending_id`，有意排除结局三。ch15b 的 `next_scene` 直达 ch16，必须和 `effect` 中的结局一致。

## 当前实现

[战斗演出](../game/scripts/battle/battle_story_flow.gd)记录选择 ID，标记已读并展开分支。[剧情记录](../game/scripts/story/story_progress.gd)按章去重。[战斗字幕](../game/tests/story_captions_contract.gd)覆盖跳过停在选择处和选项回应。

- ch10 放行车队直接进入 ch11，截击则进入车队战。ch11 根据下一章套用本路线的战场目标。
- [战役路线](../game/scripts/campaign/campaign_route.gd)按已保存的选择匹配 ch15a 的 `ending_id` 或 ch15b 的 `next_scene`。ch16 只播命中的一幕。决战结算后、选择前退出，读档先补本线选择。
- [画布预览契约](../game/tests/story_flow_preview_contract.gd)从实际章回检查两线共七个选项。章节中的通用效果字符串仍需单独实现和验证。

## 待验收的运行时语义

- 未选择过的场景在跳过时仍须停下，选择前不记已读。选择后立即保存，读档或二周目重现原分支。
- 确认选项时应用其后果，进入分支场景时应用场景后果。把 `effect` 的分号分隔键值对合并到 `effects` 同一处理路径。布尔值与旗标保持幂等，士气和数值增量只结算一次。
- 用选前、选后两份存档复验处决影响 ch10 增援、车队情报与旧友关系、A/B 路线、司祭旗标和[七条终局路径](release_checklist_2026-12-12.md)。数据契约只验证指向与关键字段，以上仍需跨章游玩验证。
