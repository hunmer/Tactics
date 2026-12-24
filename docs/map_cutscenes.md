# 地图剧场（cutscenes）

地图剧场让场景地图上的角色**走位、面对面对话、镜头跟随**，取代单独弹出的 captions 对话框。一张地图可以挂多个剧场，数据写在地图文档顶层的 `cutscenes` 字段，在 game-archive 地图编辑器的「剧场」标签页编辑。台词可直接引用 `story/captions` 的幕，不必重写。

当前范围：**场景地图（`mapType: "scene"`，即 `campaign_town`）**。战斗地图可以先写剧场，但还不能播放（见文末「后续」）。

## 数据格式

```json
{
  "cutscenes": [{
    "id": "inn_council_rift",
    "title": "议事厅前 · 求和之争",
    "trigger": "on_enter",
    "captions": { "chapter": "ch02", "scene": "ch02_pre_brothers_rift" },
    "cast": { "hero": "@leader", "council_envoy": "npc_noble" },
    "steps": [
      { "op": "cinematic", "on": true },
      { "op": "camera", "focus": "council_envoy", "seconds": 0.8 },
      { "op": "say", "line": 0 },
      { "op": "follow", "actor": "hero" },
      { "op": "move", "actor": "hero", "to": "council_envoy" },
      { "op": "face", "actor": "hero", "to": "council_envoy" },
      { "op": "face", "actor": "council_envoy", "to": "hero" },
      { "op": "say", "line": 1 },
      { "op": "cinematic", "on": false }
    ]
  }]
}
```

| 字段 | 说明 |
| --- | --- |
| `id` | 图内唯一，Godot 测试（`--cutscene=`）与已看标记都用它 |
| `trigger` | `manual`（默认，测试或以后的事件触发）/ `on_enter`（冒险模式首次进入该场景时播放一次） |
| `captions` | 可选。`{ chapter, scene }`，指向 `story/captions` 里的一幕；声明后 `say` 可用 `line` 引用第 n 行 |
| `cast` | 角色键 → 单位引用。captions 行的 `speaker` 命中 cast 键时由该演员说出 |

**单位引用**：`@leader` 表示场景主角；其余按单位的 `asset_id` → `characterId` → 显示名依次匹配，同一素材出现多次时用 `#n` 选第 n 个（从 0 开始，按地图里的顺序），例如 `npc_refugee#1`。步骤里的 `actor` 先查 cast 键，查不到就当作单位引用。

**步骤**：

| op | 字段 | 行为 |
| --- | --- | --- |
| `cinematic` | `on` | 黑边并隐藏 HUD；剧场结束时恢复到开始前的状态 |
| `camera` | `focus`（演员或 `[x, y]`），`seconds?`（默认 0.6） | 镜头移过去，并停止跟随 |
| `follow` | `actor`（`null` 表示停止跟随） | 镜头持续跟随该演员 |
| `move` | `actor`，`to`（`[x, y]` 或演员），`async?`，`run?` | 寻路走过去。目标是演员时走到其相邻格；目标格被占时改走最近的空邻格。`async: true` 表示不等走完就执行下一步 |
| `face` | `actor`，`to`（演员或 `[x, y]`） | 转向 |
| `say` | `line` 或 `text`（二选一），`actor?`，`style?`（`bubble`/`box`） | 有演员的台词显示为头顶气泡，旁白或没有演员的台词显示为对话框。说话人不在画面内时，镜头会先移过去 |
| `wait` | `seconds` | 停顿 |
| `join` | — | 等待所有 async 走位结束 |

同一演员的动作串行执行：上一个 async 走位没走完时，对该演员的 `face`/`say`/`move` 会等它走完。

- **自写旁白**：`{ "op": "say", "actor": "narrator", "text": "…" }`，显示为不带说话人名的对话框；`narrator` 不是地图单位，编辑器不会提示缺席。
- **占位人物**：地图上暂时没有的人物，`cast` 里直接写显示名（如 `"elf": "精灵同伴"`）。播放时该演员的 `move`/`face` 跳过，台词退成对话框，名字取 captions 说话人名；没有 captions 名字时用 cast 引用（去掉 `#n`）。等地图摆上同名单位后自动变成真人走位和气泡，剧本不用改。

## 运行时行为

- 演出期间锁住漫步输入，NPC 闲逛和闲聊气泡暂停；**点击、Enter、空格或 E 推进台词**（打字未完时先显示全文），**Esc 跳过**，跳过时进行中的走位直接到达终点，之后的步骤都瞬时执行，终点位置和完整播放一致。
- 场景地图没有结算，走位会直接改变单位格位，终点只在本次会话内保留，不写存档。走动过的居民以终点为新的闲逛中心。
- `on_enter` 剧场等加载遮罩和弹窗关闭后才播放。已看标记在播放**前**写入冒险档案的 story sidecar（键为 `cutscene:<地图 id>`），所以崩溃、读档或中途跳过都不会重播。
- 坏数据一律降级：未知 op、演员不存在、captions 行越界时跳过该步并 `push_warning`，不阻断场景。
- 纯表现：不参与地形和素材的确定性快照，不消耗任何随机数。

## 编辑与测试

1. 在 game-archive 打开一张场景地图，切到「剧场」标签页，点「新建剧场」会生成一个模板：主角走到第一位居民身旁对话。
2. 用表单设置 id、标题、触发方式，以及引用的台词章节和幕。在文本框里编辑 `cast` 和 `steps`，下方会即时显示校验结果。
   - 在地图上点选一个格子，再点「插入选中格」可填入坐标；
   - 展开「台词参考」，点某一行即可插入对应的 `say` 步骤；
   - 地图上找不到的演员会以黄字提示。
3. 点「应用」写入地图（可撤销），再点「在 Godot 测试」：用当前编辑快照启动场景测试并直接播放该剧场，不需要先保存。服务端会把剧场引用的 captions 章节内嵌进快照（`cutscene_captions`，只用于预览，不进入发布产物）。

不经过网页的命令行测试：

```bash
godot --path game res://scenes/Battle.tscn -- --studio-map-preview=<地图快照.json> --cutscene=<剧场 id>
```

快照即地图 `info.json` 的 `document` 合并 `blocks.json`。Demo 数据在灰石关驿站（`fr_greystone_pass_inn`）：`inn_council_rift`（on_enter，引用 ch02「兄弟决裂」幕）和 `refugee_aunt_plea`（manual，用 `#n` 区分两位难民）。

### 已写剧场的地图（2026-12-24，未逐个实机试播）

除测试图 `test_plain_all_classes` 和已有 demo 的灰石关驿站外，内置档案其余 32 张地图新增 64 个剧场：

| 类别 | 地图 | 内容 |
| --- | --- | --- |
| 场景地图（可直接播） | 8 张 `fr_*` + `pinebrook_camp_56` | 每张 1 个 `on_enter`（进场迎接/点题）+ 2 个 `manual`（和代表性居民面对面交谈）。`fr_shattered_moon_camp` 用 ch08 四幕 captions（伤兵篝火为 on_enter），同伴全是占位 |
| 主线战场 | ch01–ch05、map_07/09/10/12a | 引用对应章节 captions 的战前/战中幕，全部 `manual`，镜头在敌我将领间切换；同伴多为占位。等战斗地图 host（M6）接入后由战前/战中钩子触发 |
| 支线战场 | 12 张 `sq_*` | 按 `story/sidequests/MAPS.md` 的默认支线自写开场（缘由 + 胜利条件提示），全部 `manual` |
| 演示战场 | `amber_steps_town`、`amber_city` | 一段自写开场 |

批量写入脚本不在仓库里；改单张图直接用 studio「剧场」标签页。

## 文件

| 位置 | 职责 |
| --- | --- |
| `game/scripts/story/cutscene_script.gd` | 解析与规范化（宽容），单位引用，台词展开 |
| `game/scripts/story/cutscene_player.gd` | 播放器：步骤编排、async/join、打字机、推进与跳过；只通过 host 鸭子接口操作舞台 |
| `game/scripts/scenes/town_cutscene_host.gd` | 小镇舞台 host：寻路走位、转向、镜头、气泡（复用 `town_bubble`）、对话框（复用 `story_captions_overlay`） |
| `game/scripts/scenes/campaign_town.gd` | `play_cutscene` / `play_entry_cutscenes`、演出期间的输入屏蔽、镜头跟随目标 |
| `game/scripts/core/battlefield_loader.gd` | `cutscenes` / `cutscene_captions` 透传 |
| `game-archive/shared/cutscene.mjs` | Web 端 schema（严格）与编辑器辅助；与 GDScript 版同一契约，**改字段要两边同步** |
| `game-archive/src/features/maps/CutscenePanel.tsx` | 「剧场」面板 |
| `game-archive/server/maps.mjs` | 预览接口的 `cutscene` 参数与 captions 内嵌 |

测试：`tests/cutscene_script_contract.gd`、`tests/cutscene_player_contract.gd`、`tests/town_cutscene_contract.gd`（真实地图演出）；`shared/cutscene.test.mjs`、`server/maps.test.mjs`（预览剧场）。

## 后续

- **战斗地图 host**：在 `battle_story_flow` 的战前和战后钩子里接入，幕里有剧场就走播放器，没有就退回 captions 对话框。必须遵守纯表现约束：不调用 `grid.place_unit`，结束时 sprite 回到逻辑格位，不消耗战斗随机数。
- 可视化的时间轴和走位编辑器，取代 JSON 文本框。
- 更多 op：演员出场和退场、表情或动作切换、音效和 BGM、并行镜头轨、分支选项。
- `manual` 剧场的游戏内触发，比如和某个 NPC 交谈、走进某片区域。
