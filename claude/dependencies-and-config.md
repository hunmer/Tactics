# 依赖与配置

| 配置 | 影响范围 |
| --- | --- |
| [game/project.godot](../game/project.godot) | Godot 4.7、GL Compatibility、1280 × 800 基准视口、输入与 autoload |
| [游戏配置](../game/config/README.md) | 最近场景、战场材质、太阳光 |
| [game-archive/package.json](../game-archive/package.json) | React、Vite、TypeScript、Express、Three.js、WebSocket。版本与命令以清单为准 |
| [服务端配置](../game-archive/claude/dependencies-and-config.md) | 本机监听、项目数据、发布目录、预览和播种 |
| [契约运行器](../tools/run_contracts.py) | Python 3。Godot 可执行文件按 `--godot`、`GODOT`、macOS 默认路径依次选取 |
| [内容示例](../examples/content_sdk_demo/README.md) | 由驱动生成连接参数、公钥和缓存位置 |

## 插件

`game/addons/` 下自研 [game_content_sdk](../game/addons/game_content_sdk/CLAUDE.md) 用于内容读取与分发。其余五个上游目录由图谱的 `vendored` 清单登记。

- `breakpoint_mcp` 与 `panku_console` 在编辑器插件列表中启用，对应运行时桥和游戏内控制台。
- `at-icons` 提供图标，`gdtest` 提供测试运行时，`godot_autosim` 供对局模拟使用。需要 gdtest 后端时另配 CLI。
- 导出时内置媒体位置见[素材迁移](../docs/asset_entity_migration.md)。工作台与游戏共用的磁盘路径由 [game-paths.mjs](../game-archive/game-paths.mjs) 和 [archive_paths.gd](../game/scripts/studio/archive_paths.gd) 解析。
