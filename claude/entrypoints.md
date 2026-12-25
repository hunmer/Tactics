# 运行入口

从仓库根运行 `godot --path game`。[project.godot](../game/project.godot) 指定 `Campaign.tscn`。冷启动的项目恢复、标题菜单和战斗返回路径见[游戏启动流程](../game/claude/entrypoints.md)。

| 目标 | 入口 | 前提 |
| --- | --- | --- |
| 玩家主流程 | [Campaign](../game/scenes/Campaign.tscn) | 无可用战役时先选工作室项目 |
| 项目与版本管理 | [StudioProjects](../game/scenes/StudioProjects.tscn) | 本地来源、远程下载或导入包见[内容流程](../docs/archive_flow.md) |
| 会话路由、单战场列表 | [Game](../game/scenes/Game.tscn) | 冷启动、携项目参数和战斗返回走不同分支 |
| 战斗场景 | [Battle](../game/scenes/Battle.tscn) | 正常出征由桥接脚本组装参数，独立调试见 [AGENTS](../AGENTS.md) |
| 制作与发布 | [工作台启动](../game-archive/claude/entrypoints.md) | 从 `game-archive/` 运行 npm 命令 |
| 内容接入示例 | [Tide Pool](../examples/content_sdk_demo/CLAUDE.md) | 由 `tools/test_content_sdk_demo.mjs` 创建临时工程 |

调试用的 [startup.cfg](../game/config/startup.cfg) 记录最近场景。当前两个入口都未调用 `StartupConfig.launch_scene()`，修改 `last_scene` 无法改变默认启动路径。
