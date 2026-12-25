# 游戏工程

## 项目简单介绍

Godot 4.7 战棋客户端。`project.godot` 定义主场景和全局服务。工作室项目提供战役，冒险档保存玩家进度。

## 约定的规则

- `res://` 从本目录解析。仓库根执行 `python3 tools/run_contracts.py --test <name>`。
- 固定 UI 直接在场景排版。行动演出消费结算结果。战斗和冒险存档分开写入。

## 文件索引

| 文件 | 用途 | 何时阅读 |
| --- | --- | --- |
| [启动与返回](claude/entrypoints.md) | 项目恢复、战斗开场、预建接管与单战场入口 | 排查路由 |
| [场景职责](claude/module-responsibilities.md) | 存档、漫步、剧情、战斗与渲染 | 修改场景 |
| [配置](config/README.md) | 材质、日照与最近场景 | 调整环境 |
| [固定布局](ui/layouts/README.md) | UI 场景清单 | 调整界面 |
| [状态归属](../claude/data-model.md) | 存档、剧情和战场数据 | 修改存档 |
| [测试选择](../claude/testing-and-quality.md) | 契约与探针 | 验证功能 |

## 模块索引

| 模块 | 职责 | 索引 |
| --- | --- | --- |
| `addons/game_content_sdk/` | 自研内容传输与读取 | [SDK](addons/game_content_sdk/CLAUDE.md) |

## 扫描状态

2026-12-25，增量核对战役项目身份、切换失败回退和热重载交接。验证范围与结果见[变更记录](../claude/changelog.md)。
