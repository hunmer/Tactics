# 状态归属与存储

## 区分三种身份

| 数据 | 标识 | 生命周期 |
| --- | --- | --- |
| 战役内容 | `server_id, project_id, version` | 安装、选版、本地 live 和热更新 |
| 玩家进度 | 项目作用域与档案 ID | 同服务器同项目的 live 与数字版共用档案，见[读档路径](../docs/archive_flow.md) |
| 一次出征 | `attempt` 中的令牌 | 从出征前落盘到胜利、失败或放弃，重复结算不能重复发奖 |

[档案编解码](../game/scripts/campaign/campaign_profile_codec.gd)维护 `roster`、`inventory`、`carry_templates`、`shop_purchases`、难度、`attempt` 和时间戳。战斗快照使用 [BattleSaveCodec](../game/scripts/core/battle_save_codec.gd)。独立战场另存 `user://battle_saves/`。

## 进度与剧情

- [CampaignRoute](../game/scripts/campaign/campaign_route.gd) 用 `flow.id` 区分章节。同一战场能出现在多个流程中。`story_cursor` 标记位置，`completed_levels` 用于通关奖励与重打。
- 支线状态 `sidequests`、追踪目标 `tracked_quest`、关系进度 `supports` 随主档保存。章回幕与教学已看标记由 [StoryProgress](../game/scripts/story/story_progress.gd) 使用同目录 `<stem>.story.json` 维护。
- 战斗对白从 [battle_talk.json](../game/data/battle_talk.json) 按剧情身份匹配，触发记录限当前战场。地图剧场走位保留在当前场景会话内。

## 战场数据

[加载器](../game/scripts/core/battlefield_loader.gd)将文档转换为含地图、尺寸、阵营和胜利条件的 chapter。`victory` 支持 `rout`、`defend_turns`、`seize`。修改增援时核对刷新回合、占位和剩余波次。

- 装备槽为 `weapon/shield/staff/relic`。战斗属性考虑临时加成，HP/MP 容量按基础值和装备计算。详见 [equipment.gd](../game/scripts/core/equipment.gd)。
- `chapter.pending_loot` 暂存击杀掉落，胜利后合并关卡掉落。失败和放弃恢复出征前状态。
- `outfit_frames.json` 与 `riding_frames.json` 提供外观帧。上下坐骑是战棋行动，需同步移动范围与回退状态。
