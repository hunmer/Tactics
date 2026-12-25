# 场景出入口（portals）

场景地图之间的门：从室外走进室内，再从室内走回来。数据写在地图文档顶层的 `portals` 字段，只在**场景地图**（`mapType: "scene"`，即 `campaign_town`）上生效；战斗忽略。

```json
{
  "portals": [
    { "id": "tavern", "label": "进入老酒馆", "x": 24, "y": 8,
      "to": { "map": "in_moonbay_tavern", "x": 8, "y": 9 } }
  ]
}
```

| 字段 | 说明 |
| --- | --- |
| `id` | 图内唯一 |
| `label` | 提示文字，1–32 字 |
| `x`, `y` | 门口格。必须是主角走得到的空地；门本身占满格子时，写在门前那一格 |
| `to.map` | 目标地图**文档的 id**（如 `in_moonbay_tavern`），不是地图 UUID |
| `to.x`, `to.y` | 到达后主角站立的格子。不要直接写成对面的门口格，留一格更自然 |

返回的门要在目标地图里另写一条，两边互不推导。一张地图最多 32 个入口。

## 玩法行为

- 门口格上方悬浮蓝色门牌。主角站在门口格或相邻一格时按 E / Enter 进入；点击门口格会走过去并直接进入。路过不会自动触发。
- 门优先于附近的营地设施；与居民相邻时先交谈，站到门口格上才优先进门。
- **冒险模式**：目标地图必须作为场景关卡随同一战役发布，否则这扇门不显示。切图由转场遮罩覆盖，目标地图的 `on_enter` 剧场照常触发。所在场景不写存档，读档仍回默认场景。
- **工作台「在 Godot 测试」**：当前地图用编辑快照，走进门后读目标地图**已保存**的版本，因此未发布也能试走。目标是战斗地图时按场景加载，不带敌人；但直接测试战斗地图会进入战斗，门不生效。
- 到达格被占或不可站立时，改用目标地图自带的主角位置，并输出 warning。

## 代码入口

| 内容 | 文件 |
| --- | --- |
| Godot 解析（坏条目丢弃并 warning） | `game/scripts/core/scene_portals.gd`，由 `battlefield_loader.gd` 6c 段调用 |
| Web 端严格校验（改字段两边同步） | `game-archive/shared/portal.mjs`，接在 `battlefield.mjs` `inspectBattlefield` |
| 提示、门牌、点击进门 | `campaign_town.gd` `_setup_portals` / `_enter_portal`，`town_markers.gd` `doors` |
| 冒险模式切图 | `campaign_main.gd` `_use_portal`，`campaign_session.gd` `scene_for_map` |
| 场景测试切图 | `battle.gd` `_open_preview_town`，`scripts/studio/workspace_scenes.gd`，启动参数 `--studio-maps` |

测试：`game/tests/scene_portals_contract.gd`（会检查工作区里每个入口能走到、能站立、能走回来）和 `game-archive/shared/portal.test.mjs`。

## 工作台配置

1. 在地图编辑器中独立创建室内地图，放置一名我方角色作为默认出生点。在「房门」勾选「室内地图」并保存。顶层 `indoor: true` 会关闭室外远景、日照、天气及天气声音。未设置时按室外显示。
2. 在室外地图的「房门」填写入口 ID 和提示，在画布选取房屋旁可站立的门口格。选择目标地图，在俯视图上点击可通行格指定落点，建议落在门旁。橙框标记落点，蓝色为入口，绿色为出生点，深灰格不可选。大地图可放大滚动，也可复制入口坐标后微调。
3. 保存入口和地图，在目标图重复操作配置返程。跨图落点是固定坐标，目标图调整画布后需复核另一张图的落点。
4. 以场景模式测试。每次切图随机选择圆形缩放、横条平移或渐隐渐显，连续两次不会重复。冒险发布时将两图都配置为场景关卡。

现有入口清单见 [interior_scenes.md](../story/maps/interior_scenes.md)。
