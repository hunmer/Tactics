# 工作台

## 项目简单介绍

React 与 TypeScript 编辑器，使用 Vite 构建。Node 服务管理项目、地图、素材、实时视图与发布版本。

## 约定的规则

- npm 命令在本目录执行。区分仓库内草稿与本机发布快照。
- 修改共享格式时同步检查类型声明、网页校验与 Godot 消费端。

## 文件索引

| 文件 | 用途 | 何时阅读 |
| --- | --- | --- |
| [入口](claude/entrypoints.md) | 构建、浏览器、服务与 CLI | 启动工作台 |
| [模块职责](claude/module-responsibilities.md) | 地图、素材、剧情和发布 | 定位功能 |
| [环境配置](claude/dependencies-and-config.md) | 端口与数据目录 | 核对来源 |
| [测试选择](claude/testing-and-quality.md) | Node 用例和接缝测试 | 验证修改 |
| [操作手册](README.md) | 工作区与插件 | 制作内容 |
| [跨端接口](../claude/public-interfaces.md) | 字段与加载器 | 改格式 |

## 扫描状态

2026-12-25，核对服务、共享校验、前端功能与测试。未逐项审阅项目素材和构建产物。下次关注 `src/features/maps/` 与发布依赖的一致性。
