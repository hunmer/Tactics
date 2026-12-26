# 工作台配置

[服务](../server/index.mjs) 和 [Vite](../vite.config.ts) 从 `game-archive/.env` 取值。默认 API 仅监听本机。切换到账号鉴权用 `STUDIO_ACCESS=accounts`，显式设 `STUDIO_SEED_BUILTIN=1` 才播种内置档案。

- `STUDIO_DATABASE`、`STUDIO_MAPS_ROOT`、`STUDIO_ASSETS_ROOT`、`STUDIO_SEED_CONTENT` 与 `STUDIO_RELEASES_ROOT` 的相对路径从工作台根解析。[草稿与发布目录](../../docs/archive_flow.md)分开排查。
- 预览读取 `STUDIO_GAME_ROOT` 和 `GODOT_BIN`。[跨端契约](testing-and-quality.md)用 `GODOT`。
