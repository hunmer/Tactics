# 环境与数据位置

[服务入口](../server/index.mjs) 和 [Vite](../vite.config.ts) 读取工作台目录下的 `.env`。仓库文档推荐 Node 22.12+。脚本清单声明的版本范围是 `^20.19.0 || >=22.12.0`。

| 配置 | 默认值或作用 |
| --- | --- |
| `STUDIO_PORT` | API 监听 `127.0.0.1:4318`，Vite 代理 `/api` 和变更通知 `/api/v1/changes` |
| `STUDIO_DATABASE` | [默认路径](../server/data-root.mjs)为 `game_data/projects.json` |
| `STUDIO_MAPS_ROOT`、`STUDIO_ASSETS_ROOT` | 覆盖项目地图和资产库位置。相对路径以工作台目录解析 |
| `STUDIO_RELEASES_ROOT` | 默认 `~/.tactics/studio/releases/`，与游戏本机来源保持一致 |
| `STUDIO_SEED_CONTENT`、`STUDIO_SEED_BUILTIN` | 前者覆盖内置内容根。后者仅显式设为 `1` 时启动播种 |
| `STUDIO_GAME_ROOT`、`GODOT_BIN` | 预览用工程与引擎 |
| `STUDIO_PLUGINS_ROOT`、`STUDIO_ACCESS` | 插件根与访问模式。默认 `local`，账号模式为 `accounts` |

地图的 `info.json` 保存文档，`blocks.json` 保存分块数据。复查导出时区分 Git 管理的工作区和单机保存的发布快照。
