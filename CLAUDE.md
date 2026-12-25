# Tactics 开发索引

## 项目简单介绍

Godot 4.7 等距回合制战棋，使用 GL Compatibility。网页工作台负责制作和发布，游戏加载所选项目，管理战役、漫步、战斗与存档。

## 约定的规则

- 从仓库根运行 `godot --path game`。默认入口 `res://scenes/Campaign.tscn`，`res://` 相对 `game/`。
- 先读 [AGENTS.md](AGENTS.md)。选测用 `python3 tools/run_contracts.py --test <name>`。图形调试前读 [godot-debug](.dsh/skills/godot-debug/SKILL.md)。
- 修改地图数据时核对两端解析。行动结算走 `BattleActionResolver`。固定 UI 在场景中排版，见[布局规则](rules/ui-layout.md)。

## 文件索引

| 文件 | 用途 | 何时阅读 |
| --- | --- | --- |
| [架构总览](claude/overview.md) | 制作、加载与运行边界 | 首次了解仓库 |
| [开发约定](claude/conventions.md) | 代码风格、确定性与调试 | 动手修改前 |
| [模块职责](claude/module-responsibilities.md) | 从需求定位脚本 | 确定改动范围 |
| [运行入口](claude/entrypoints.md) | 场景与启动命令 | 启动或调试 |
| [接口对照](claude/public-interfaces.md) | 跨端字段与会话方法 | 修改地图或传参 |
| [依赖与配置](claude/dependencies-and-config.md) | 工程设置、插件与环境 | 搭建环境 |
| [数据模型](claude/data-model.md) | 内容身份、进度与快照 | 改读档或结算 |
| [测试选择](claude/testing-and-quality.md) | 契约与工作台用例 | 验证改动 |
| [专题导航](claude/file-map.md) | 源码、设计、发布与历史资料 | 查专题手册 |
| [故障定位](claude/faq.md) | 常见症状与排查顺序 | 排查异常 |
| [更新记录](claude/changelog.md) | 最近五轮索引变更 | 增量续扫 |
| [离线功能图谱](docs/feature_map.html) | 功能、文件与测试互查 | 追踪影响范围 |

## 模块索引

| 模块 | 职责 | 索引 |
| --- | --- | --- |
| `game/` | 战役与战斗运行时 | [游戏](game/CLAUDE.md) |
| `game-archive/` | 编辑、校验和发布 | [工作台](game-archive/CLAUDE.md) |
| `game/addons/game_content_sdk/` | 内容分发与本机读取 | [SDK](game/addons/game_content_sdk/CLAUDE.md) |
| `examples/content_sdk_demo/` | 独立游戏接入验证 | [示例](examples/content_sdk_demo/CLAUDE.md) |

```mermaid
flowchart LR
    Studio[工作台] -->|发布内容| SDK[内容 SDK]
    SDK --> Game[战棋游戏]
    SDK --> Demo[独立示例]
```

## 扫描状态

2026-12-25，代码基线 `b741931e`。盘点 9,550 条跟踪路径，定点核对 4/4 个模块。技能代码覆盖 1,048/1,048。跳过二进制内容、引擎缓存和生成物正文。下次优先核对 `game/tests/` 的契约登记差异和备用场景引用，详见[记录](claude/changelog.md)。
