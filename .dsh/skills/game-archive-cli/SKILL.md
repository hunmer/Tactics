---
name: game-archive-cli
description: 用 Tactics 工作台 CLI 查询或编辑草稿、素材、媒体、插件和发布版本，处理修订冲突及 API 测试。
---

# Game Archive CLI

从 `game-archive/` 运行 `node cli/index.mjs commands` 找命令，再用 `node cli/index.mjs describe maps.save` 等离线查询参数和响应类型。[连接、输入输出和退出码](../../../game-archive/README.md#cli) · [地图逐区复核](../game-archive-map-review/SKILL.md)

- 通过环境变量 `STUDIO_TOKEN` 提供令牌，避免写入参数或日志。先查 `session` 和 `projects.list`，从相应列表取真实 ID，重名时核对目标。
- 写前读取最新信封，保留其他字段和 revision。409 后重读合并，写后核对字段与新修订。超时先查服务器状态，避免重复提交。
- 删除、安装插件、发布和更改推荐版前核对授权范围。生成任务有界轮询，只重试失败任务。HTTP 成功仍要检查校验返回的 `data.ok`。
- 路由变更用 `npm run test:cli` 验证 [命令覆盖](../../../game-archive/test/cli-contract.test.mjs)。
