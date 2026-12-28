# Godot 启动与返回

[project.godot](../project.godot) 注册 11 个 autoload。`SceneArgs` 传参，`GameSession` 与 `CampaignSession` 分管独立战场与冒险档案。`Settings`、`GameCursor`、`FpsDisplay`、`Sfx`、`Bgm`、`LoadingScreen` 提供显示、偏好和声音服务，`BreakpointRuntimeBridge` 与 `Panku` 用于调试。

## 测试场景音乐

直接运行 `res://scenes/test/`、`res://tests/`、`res://ui/` 下的场景，或通过工作台调试入口运行场景时，默认关闭全局 BGM。按钮音效、语音和环境声保持原设置。需要试听时，在 Godot 的 `--` 后追加 `--test-bgm`。

```sh
godot --path "game" "res://scenes/test/PrepPreview.tscn" -- --test-bgm
```

## 默认 SRPG 流程

1. [Campaign](../scenes/Campaign.tscn) 的 [campaign_main.gd](../scripts/scenes/campaign_main.gd) 在 `_ready` 创建屏幕并读取工作室偏好。`restore_installed_campaign` 尝试恢复所选来源。没有可用内容时转 [StudioProjects](../scenes/StudioProjects.tscn)。
2. 首次恢复远程数字版本时可检查推荐版。安装后若打开失败，`_apply_startup_update` 将激活版本设回原值。
3. 已选工作室项目且没有打开的冒险档时，当前主场景调用 `SceneArgs.enter_project`。[game_entry.gd](../scripts/scenes/game_entry.gd) 消费一次 `pending_project_id`，核对项目后把 Campaign 作为子场景挂载。子场景显示标题菜单，身份不匹配则回到项目选择。
4. 持有冒险档时，`_finish_campaign_startup` 按最近结算选择结果页或 `_home_or_map`。出征通过 [campaign_battle_bridge.gd](../scripts/battle/campaign_battle_bridge.gd) 进入 [Battle](../scenes/Battle.tscn)。

## 战斗开场与恢复

[战斗场景](../scripts/scenes/battle.gd) 在 `_ready` 调用[启动模块](../scripts/battle/battle_startup.gd)。纯地图预览在网格与显示层装配后返回。正式战斗装配核心、渲染、UI 和演出，跨过一帧后连接回合信号并锁定输入。

- 普通开局依次处理工作室对话、序章、章回幕、教学卡和遭遇演出。首次玩家回合初始化或快照恢复完成后才发出 `battle_ready`。恢复快照时跳过回合重置。
- [热重载控制器](../scripts/battle/battle_hot_reload.gd) 在[战役热重载事务](../../docs/campaign_loop.md#战役热重载)准备成功后预建候选，收到 `prebuilt_ready` 时存档仍休眠。提交成功才调用 `start_prebuilt` 接管音频、自动存档和监听，然后进入同一开场流程。提交失败保留旧战场。

## Game 的其他分支

单独冷启动 [Game](../scenes/Game.tscn) 时，显式 `--battlefield` 或 `--reset-battle` 交给 `GameSession.prepare_entry`。无参数时转 Campaign。已消费启动状态且没有待处理项目时显示战场列表。最近场景记录见[配置](../config/README.md)。
