# 从内容到战斗

[工作台](../game-archive/CLAUDE.md)保存草稿，生成本机实时视图或发布版本。[游戏](../game/CLAUDE.md)把所选来源还原成战役，玩家在同一个项目下管理多个冒险档。查问题时先区分三个时点。

| 时点 | 输入与输出 | 核查位置 |
| --- | --- | --- |
| 制作 | 地图文档、关卡、素材和剧情 → 草稿 | `game-archive/src/features/`、`shared/`、`server/` |
| 发布与加载 | 草稿 → 发布清单或 live → 已解析的战役上下文 | [发布与读档](../docs/archive_flow.md)、[内容 SDK](../game/addons/game_content_sdk/CLAUDE.md) |
| 运行 | 战役选关 → 出征快照 → 战场 chapter → 结算收据 | [冒险闭环](../docs/campaign_loop.md)、[接口](public-interfaces.md) |

## 运行边界

- 工作台在浏览器编辑地图，群系生成在 `src/features/maps/biomes/`。Godot 的 `BattlefieldLoader` 消费固定文档。场景地图供漫步，战场按回合结算。
- `CampaignSession` 维护玩家进度。`GameSession` 管理单独战场的续玩。场景间临时参数交给 `SceneArgs`。
- `battle_action_resolver.gd` 统一行动结算。战场、沉浸舞台和 UI 消费事件，自动化执行也走同一规则。渲染分块只延迟视觉资源，完整格网仍可用于寻路。
- 战棋客户端使用工作室战役协议。独立示例使用 SDK 的 v2 内容分发协议。示例的内容回滚与玩家存档恢复分开处理。
