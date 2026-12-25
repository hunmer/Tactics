# Godot 启动与返回

[project.godot](../project.godot) 注册 11 个 autoload。`SceneArgs` 传参，`GameSession` 与 `CampaignSession` 分管独立战场与冒险档案。`Settings`、`GameCursor`、`FpsDisplay`、`Sfx`、`Bgm`、`LoadingScreen` 提供显示、偏好和声音服务，`BreakpointRuntimeBridge` 与 `Panku` 用于调试。

## 默认 SRPG 流程

1. [Campaign](../scenes/Campaign.tscn) 的 [campaign_main.gd](../scripts/scenes/campaign_main.gd) 在 `_ready` 创建屏幕并读取工作室偏好。`restore_installed_campaign` 尝试恢复所选来源。没有可用内容时转 [StudioProjects](../scenes/StudioProjects.tscn)。
2. 首次恢复远程数字版本时可检查推荐版。安装后若打开失败，`_apply_startup_update` 将激活版本设回原值。
3. 已选工作室项目且没有打开的冒险档时，当前主场景调用 `SceneArgs.enter_project`。[game_entry.gd](../scripts/scenes/game_entry.gd) 消费一次 `pending_project_id`，核对项目后把 Campaign 作为子场景挂载。子场景显示标题菜单，身份不匹配则回到项目选择。
4. 持有冒险档时，`_finish_campaign_startup` 按最近结算选择结果页或 `_home_or_map`。出征通过 [campaign_battle_bridge.gd](../scripts/battle/campaign_battle_bridge.gd) 进入 [Battle](../scenes/Battle.tscn)。

## Game 的其他分支

单独冷启动 [Game](../scenes/Game.tscn) 时，显式 `--battlefield` 或 `--reset-battle` 交给 `GameSession.prepare_entry`。无参数时转 Campaign。已消费启动状态且没有待处理项目时显示战场列表。最近场景记录见[配置](../config/README.md)。

`HomeEntry.tscn` 引用了当前仓库没有的 `scripts/scenes/home_entry.gd`。默认启动链不经过该场景。
