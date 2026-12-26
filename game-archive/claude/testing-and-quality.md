# 工作台验证

在 `game-archive/` 安装锁定依赖后按改动选测。

- `node --test test/content_interfaces.test.mjs` 对照内置主线、分支、地图、房门、舞台和 TypeScript 声明。设 `GODOT` 为引擎路径会追加 headless 解析，逐项检查是否丢失。设 `CONTENT_REGISTRY=1` 输出逐章登记。
- HTTP 保存、导出、安装用 `npm run test:seam`。正式包按[发行验收](../README.md#正式-windows-包验收)执行。CLI 用 `npm run test:cli`。
- 单个模块用 `node --test <路径>.test.mjs`。地形分块和实体见 [map3d](../src/features/maps/map3d/)，建筑同步见 [city-sync](../server/city-sync.test.mjs)。[游戏契约](../../claude/testing-and-quality.md)另测交互与存档。
