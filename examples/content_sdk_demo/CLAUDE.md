# Tide Pool 接入示例

## 项目简单介绍

独立 Godot 示例，用海岸与潟湖验证启动资源、按需组和离线恢复。

## 约定的规则

- 从仓库根使用 `node tools/test_content_sdk_demo.mjs`。驱动在临时工程内装配 SDK 与配置。
- 仓库中的示例目录只存源码。手动演示使用 `--serve` 输出的工程路径。

## 文件索引

| 文件 | 用途 | 何时阅读 |
| --- | --- | --- |
| [接入路径](claude/entrypoints.md) | 临时工程、场景与驱动 | 跟踪启动 |
| [操作与验收](README.md) | 环境要求和请求计数 | 验证离线恢复 |
| [SDK 接口](../../game/addons/game_content_sdk/claude/public-interfaces.md) | 调用顺序和状态 | 接入其他游戏 |

## 扫描状态

2026-12-25，核对工程、场景、接入脚本和驱动入口。未生成临时包。下次检查 `main.gd` 和驱动中的按需下载断言。
