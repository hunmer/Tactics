# 状态归属

| 作用域 | 标识与原因 |
| --- | --- |
| [战役内容](../docs/archive_flow.md) | 服务器、项目、版本共同确定规则与地图。玩家进度只按服务器和项目隔离，版本间共用 |
| [玩家档案](../game/scripts/campaign/campaign_profile_codec.gd) | 档案 ID 区分冒险。队伍、库存、支线与关系随主档保存。[已读和战斗选择](../game/scripts/story/story_progress.gd)另存同目录 `<stem>.story.json` |
| [章节](../game/scripts/campaign/campaign_route.gd) | `flow.id` 标识章节，一图可复用。`story_cursor` 决定剧情位置，`completed_levels` 决定奖励与重打 |
| [一次出征](../docs/campaign_loop.md) | `attempt` 令牌防重复结算。[战斗快照](../game/scripts/core/battle_save_codec.gd)只在完整行动边界更新，独立战场另存 `user://battle_saves/` |
| [地图剧场](../docs/map_cutscenes.md) | 终点只在当次场景会话生效。对白按剧情身份而非外观匹配 |
