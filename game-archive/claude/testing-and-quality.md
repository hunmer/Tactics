# 工作台验证

从 `game-archive/` 运行。先按[跨端接口表](../../claude/public-interfaces.md)定位相关用例。

- 房门和目标格用 `node --test shared/portal.test.mjs src/features/maps/portalLanding.test.mjs`。
- 剧场、关系排版用 `node --test shared/cutscene.test.mjs shared/supportLayout.test.mjs`。
- 地形分块与实体用 `node --test src/features/maps/map3d/terrainChunks.test.mjs src/features/maps/map3d/entityVisuals.test.mjs`。
- 建筑同步用 `node --test server/city-sync.test.mjs`。CLI 用 `npm run test:cli`。
- `npm run test:seam` 检查 Godot 接缝，`npm run test:release` 检查发布。跨端改动需核对[游戏契约](../../claude/testing-and-quality.md)。
