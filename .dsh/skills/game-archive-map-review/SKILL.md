---
name: game-archive-map-review
description: 对照原图分区检查 Game Archive 地图，试改方块、验收候选、排查网页同步。
---

# 逐区复核地图

从编辑页取档案和地图 UUID，确认与 [CLI](../game-archive-cli/SKILL.md) 连接同一服务。复制 [示例计划](../../../game-archive/cli/review-plan.example.json) 到自己的工作目录，替换 ID、原图和区域。格区从零开始，参考裁切用像素。每个计划独用输出目录。

在 `game-archive/` 执行 `node cli/map-review.mjs --help` 查参数。`status --plan <路径>` 可离线验证计划结构，[地图测试](../../../game-archive/test/map-review.test.mjs) 覆盖保护区和冲突。

- inspect 时同时看原图、现状、格点标注和高度。按桥台、岸线和路口对齐，先判断通行和台阶，再判断贴图。
- preview 后复检候选、差异、警告和邻区接缝。只要求预览就交付候选，不保存。遮挡或歧义用 defer 记下位置与理由。
- 在授权范围内用 accept，记录验收依据。冲突后重新 inspect，保留原批次和证据。报告通过及待核区域、实际修订和图片路径。
- 网页未更新时先查 maps.get，再核对网页的项目和地图、未保存编辑及 [WebSocket 事件](../../../game-archive/README.md#api)。
