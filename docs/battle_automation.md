# 战场自动化（声明式战场 CLI）

对战棋（`scripts/scenes/battle.gd` + `scripts/systems/`）做**无表现、可复现、可断言**的 headless 自动化执行：一份 JSON 场景声明 → 一次确定性对局 → 一份结构化战报 + 退出码。CI / 回归 / 平衡性批量模拟 / bug 最小复现均走这条链路。

```
场景 JSON ──BattleScenarioLoader──▶ scenario ──BattleRunner──▶ events[] + result ──BattleReport──▶ events.jsonl / result.json / summary.txt
                                                    │
                                                    ▼
                                     BattleActionResolver（与战场行动执行模块共享）
```

## 快速上手

以下命令均为 **PowerShell**（在本仓库根目录运行；每条一行，可直接复制执行）：

```powershell
# 跑内置示例（Godot 4.7 console 版；-- 之后是 CLI 参数）
godot --headless --path game --script res://tools/battle_cli.gd -- --scenario res://tests/fixtures/battle_scenarios/quick_duel.json

# 指定 seed 与输出目录
godot --headless --path game --script res://tools/battle_cli.gd -- --scenario res://tests/fixtures/battle_scenarios/deterministic_replay.json --seed 42 --out E:/reports/dr_42

# 内联场景（不经文件；JSON 用单引号整体包裹，内部双引号原样保留）
godot --headless --path game --script res://tools/battle_cli.gd -- --scenario-json '{"version":1,"id":"tiny","battlefield":"res://tests/fixtures/battlefields/building_demo.json","seed":1,"factions":{"player":{"mode":"ai"},"enemy":{"mode":"ai"}}}'
```

退出码（脚本/CI 判定依据）：

| 码 | 含义 |
| --- | --- |
| 0 | 正常结束且全部断言通过（含 `stop_after_steps` 短复现） |
| 1 | 断言失败（战报 `result.assertions` 里有明细） |
| 2 | 输入参数 / 场景校验 / 非法操作（错误信息带 step 定位） |
| 3 | `max_turns` / `max_steps` 僵持保护触发——**未预期僵持不判成功** |
| 4 | 战报写盘 / 运行器内部失败 |

## 场景 JSON（version 1）

```jsonc
{
	"version": 1,                        // 必填，当前只支持 1
	"id": "my_scenario",                 // 可选，缺省取文件名
	"battlefield": "res://tests/fixtures/battlefields/building_demo.json",  // 引用预制战场（与 inline 二选一）
	"inline": { /* 内联战场，字段同 data/battlefields/*.json：rows/map、legend、playerUnits、enemyUnits、victory、reinforcements（按回合或战场条件增援，事件流输出 reinforce 条目） */ },
	"seed": 7,                           // 整数；命中/必杀/技能/升级成长共用这一条 randf 流
	"limits": { "max_turns": 50, "max_steps": 1000 },   // 可选，僵持保护
	"stop_after_steps": 12,              // 可选，短复现：执行到第 N 步正常停（exit 0）
	"overrides": { "u_p_0": { "hp": 999, "mp": 30 } },  // 可选，按单位 ID 覆盖 hp/mp/level/exp/hasMoved/hasActed
	"factions": {
		"player": {
			"mode": "script",            // script | ai
			"script": [ /* 见下 */ ],
			"script_exhausted": "wait"   // wait（缺省）| fail（脚本耗尽报 exit 2）
		},
		"enemy": { "mode": "ai" }
	},
	"assertions": [ /* 见下 */ ]
}
```

单位 ID 规则与 `BattlefieldLoader` 一致：玩家方 `u_p_0..`、敌方 `u_e_0..`（按数组下标）；`inline` 战场走同一套校验管线（地形注册、行宽、职业存在、站位合法、不重叠）。

### 任务与事件

在工作台的胜负条件面板设置保护名单、目标与失守区域。关卡的高级规则可覆盖整组 `defeat` 或 `battle_events`。内联战场也使用这些字段。区域按左、上、右、下填写，包含边界。角色可填名字、角色 ID 或战斗单位 ID。

```json
{
  "victory": { "type": "reach_zone", "zone": [3, 2, 5, 4], "unit": "灰母", "label": "祭坛" },
  "defeat": {
    "protect": ["灰母"], "turn_limit": 15,
    "escape": { "zone": [0, 0, 1, 4], "units": ["车队"], "start_turn": 7, "label": "山口" }
  },
  "battle_events": [
    { "id": "rain", "trigger": { "type": "turn", "turn": 2 }, "action": { "type": "weather", "weather": "rain" } },
    { "id": "truth", "trigger": { "type": "enter_zone", "zone": [3, 2, 5, 4] }, "action": { "type": "story", "act": "ch09_mid_truth" } },
    { "id": "aid", "trigger": { "type": "boss_hp", "fraction": 0.5 }, "action": { "type": "reinforcement", "wave": { "units": [{ "class": "archer" }], "positions": [{ "x": 5, "y": 3 }] } } },
    { "id": "clear", "trigger": { "type": "unit_dead", "unit": "车队" }, "action": { "type": "weather", "weather": "clear" } }
  ]
}
```

- `reach_zone` 在行动后或阶段开始时检查落点，省略 `unit` 时任一我方单位均可达成。指定角色阵亡或未出战会失败。保护对象与困难模式关键角色阵亡、敌军抵达失守区域优先于胜利。回合上限在最后一轮结束时结算。
- `escape.units` 内的敌军从 `start_turn` 开始主动撤离，默认首轮出发。省略名单时所有敌军沿用原有战术，任何敌军进入该区域均判负。
- `reach_zone` 和 `escape` 用 `min_units` 指定同时在区内的人数。`hold_turns` 要求连续守到指定轮末，离开区域导致人数不足时重新计数。`or_defeat` 指定另一条击杀胜利路径。
- `require_defeated` 指定进区或击破首领前需打倒的敌人。`defeat_boss` 也可按 `rout_fraction` 达到歼敌比例获胜。防守战启用 `full_duration` 后，提前全灭敌军仍要守满回合。
- `route_objectives` 按剧情出口覆盖本场胜负条件。第十一章的 B 线取 `ch12b` 条目，A 线沿用地图默认值。
- `{"type":"boss_hp","fraction":0.5}` 可作胜利条件或事件触发条件。要求唯一敌方首领，剩余生命不超过最大值的一半时达成。比例大于 0 且小于 1。
- 我方增援波次（`faction: "player"`）可将 `turn` 替换为下表中的一个条件或一组组合条件。每个敌方阶段开始时，先按当前战场状态统一判定，再刷入满足条件的波次。每波只消费一次。数值条件支持 `lte`（小于等于）或 `gte`（大于等于），阈值用非负整数，百分比范围为 0～100。

  | 波次字段示例 | 判定方式 |
  | --- | --- |
  | `"enemy_remaining_percent": {"lte": 70}` | 剩余敌军不超过 70%。存活数和总数均计入待入场的预定敌援，无敌军时不触发。 |
  | `"player_hp_percent": {"lte": 50}` | 已登场我方当前生命总和不超过生命上限总和的 50%。上限包含装备加成，阵亡者当前生命按 0 计，保留其上限。 |
  | `"player_deaths": {"gte": 2}` | 已登场我方至少 2 人阵亡。 |
  | `"player_occupies": [9, 4]` | 检查时有存活我方单位驻守指定格。坐标从 0 开始，顺序为 x、y。经过后离开不算占领。 |

- 我方波次可用 `and`（全部满足）和 `or`（任一满足），也接受大写 `AND`、`OR`。值必须是非空数组，每项只写一个条件，最多嵌套 16 层。所有条件按同一次检查的战场状态判断，不累计此前满足过的条件。`turn` 表示从指定轮次起一直成立。敌方波次仍使用单独的 `turn`。
- 下例从第 2 轮起，若我方生命比例不超过 50% 或已有至少 1 人阵亡，弓手就会到场。若一直未触发，则第 5 轮到场。

  ```json
  {
    "faction": "player",
    "or": [
      {"turn": 5},
      {"and": [
        {"turn": 2},
        {"or": [
          {"player_hp_percent": {"lte": 50}},
          {"player_deaths": {"gte": 1}}
        ]}
      ]}
    ],
    "units": [{"class": "archer", "level": 1}],
    "positions": [{"x": 2, "y": 3}]
  }
  ```

- 事件按数组顺序触发，编号唯一。存档保留已触发编号，悔棋还原天气和待刷增援。剧情引用本章幕编号，无头战报用 `battle_event` 记录动作。事件援军在下一个敌方阶段开始时入场，指定回合的援军会阻止提前歼灭判胜。

### 脚本（script 阵营）

按**轮次相位**逐条出队，一条 = 一个单位的复合行动（`move` + 至多一个终结构动作）：

```jsonc
{ "unit": "u_p_0", "move": { "x": 2, "y": 2 }, "attack": "u_e_0" },  // 移动后攻击（贴脸流）
{ "unit": "u_p_0", "skill": "fireball", "targets": ["u_e_0"] },      // 技能（id + 目标单位列表）
{ "unit": "u_p_0", "item": "hpPotion", "targets": ["u_p_0"] },       // 物品
{ "unit": "u_p_0", "wait": true },                                   // 等待
{ "end_turn": true }                                                 // 阵营立即结束本相位
```

- `move` 可省略（原地行动）；终结构动作也可省略（纯移动 = 移动后等待）。
- 校验失败（单位不存在/已死/已行动/距离超出/路径不可达/技能未拥有或冷却/物品耗尽等）→ `exit 2`，错误信息带 `step=N` 定位，**无静默 AI 回退**。
- 队列耗尽：`script_exhausted=wait`（缺省）时剩余单位按等待处理；`fail` 时报 exit 2。
- 战斗提前结束（分胜负 / 僵持保护 / `stop_after_steps`）时，**尚未消费的脚本条目直接作废**——不执行、不报错、不计步。
- `end_turn` 提前结束相位；未行动单位的标志由下一相位开始复位（与游戏一致）。

### AI（ai 阵营）

走游戏同款 `EnemyAI` / `PlayerAI`（确定性评分，无随机）。可选 `ai_pref`：

```jsonc
"ai_pref": {
	"strategy": "auto",          // auto | aggressive | defensive | nearest | weakest（仅玩家侧生效）
	"priorityTargetId": "u_e_1", // 优先目标（仅玩家侧 strategy 非 auto 时生效）
	"difficulty": "normal"       // novice | normal | hard（两侧阵营通用）
}
```

#### 冒险三档平衡回归

##### 连续通关

从仓库根目录运行。默认每档 10 个新档，可在局数后指定 squire、regular 或 veteran。默认跑前五章。难度后追加 `a` 或 `b` 会走[完整主线](chapter_registry.md#双线验收)，选择截击车队并核对尾声进度。

```powershell
godot --headless --path game --script res://tools/campaign_balance.gd -- 20
$env:BALANCE_FIRST_SEED = "201"
godot --headless --path game --script res://tools/campaign_balance.gd -- 20
$env:BALANCE_FIRST_SEED = "501"
godot --headless --path game --script res://tools/campaign_balance.gd -- 20
Remove-Item Env:BALANCE_FIRST_SEED
```

脚本串联工作台地图和已发布关卡的奖励。每个种子独立建档，固定正常 AI 托管，不悔棋、不刷关、不重试。用已有金币先维修武器，再按携带模板补生命药和魔力药。每次胜利按冒险流程结算并重新读档，核对金币、库存、名册、等级、经验和阵亡去留。开启永久阵亡时，已出战的关键角色倒下即判负。全员出征时，正式队员全灭也会失败。

每条 `RUN` 输出一个档案的逐章 JSON。spent 为整备总支出，repairs 为其中的维修费，dead 含援军，lost 计入永久损失与剧情离队，defeat_reason 记录战败原因。clears 汇总每章累计通过数，分母始终是新建档案数。战败停止该档，超限退出码为 3，结算或继承异常为 1，配置错误为 2。正常结束返回 0，通关率需单独比较。

以下是加入新同伴和关键角色规则之前的历史数据。种子 1–20、201–220、501–520，每档 60 个新档，共 873 场战斗，超限 0。后两列取通关档均值，不计临时援军。

| 难度 | 一 | 二 | 三 | 四 | 五 | 通关率 | 整备支出 | 结局正式队员 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 简易 | 60 | 60 | 60 | 60 | 60 | 100% | 968 G | 6 |
| 正常 | 60 | 60 | 60 | 56 | 42 | 70% | 1,082 G | 6 |
| 困难 | 60 | 58 | 55 | 44 | 23 | 38.3% | 576 G | 1.30 |

前两章降低突进和法术集火压力，第三、四章首通分别补 240 G 与生命药、260 G 与魔力药，按难度调整。正常第三章保留首领与两名枪兵，第五章增加一名重装骑兵。困难通关档平均永久损失 4.70 人，后续章节需要关注幸存人数。

##### 单章独立测试

从仓库根目录运行。默认读取工作台全部 18 张主线地图，也可指定地图文档 ID 或使用固定测试地图。

```powershell
godot --headless --path game --script res://tools/difficulty_balance.gd -- 20
$env:BALANCE_FIRST_SEED = "201"
godot --headless --path game --script res://tools/difficulty_balance.gd -- 20
Remove-Item Env:BALANCE_FIRST_SEED
godot --headless --path game --script res://tools/difficulty_balance.gd -- 10 ch04_elf_slave_camp
godot --headless --path game --script res://tools/difficulty_balance.gd -- 100 fixtures
```

每图每档默认使用种子 1 到 N，玩家固定正常 AI。每章独立建队，应用分档阵容、补给、敌军等级、战术站位和原图胜负条件。未模拟跨章成长、永久阵亡累积、玩家悔棋或手动操作。旧存档的英雄、传奇和噩梦映射为困难，保留自定义覆盖项。

每局上限 50 回合或 2000 步。胜率分母包含超限局，平均回合和阵亡按停止时统计。超限独立计数，全部地图跑完后有超限返回 3，模拟错误返回 1，参数或地图读取错误返回 2，正常完成返回 0。无普攻仍可能有技能或物品行为。

单章数据和连续通关的初始队伍不同。历史单章基准见提交 `784b4368`，本次调整后以连续回归为准。

第二、四章原先按直线距离追敌，遇到必须先远离敌人的绕路时会原地等待。现在按地形移动消耗搜索可达攻击格，保留单位、建筑阻挡和武器最小射程。三个难度均主动追击。

#### AI 难度档（difficulty）

| 档位 | 击杀加分（普攻/技能/物品） | 反击权重 | 残血集火 | 候选选择 | 无目标时 |
| --- | --- | --- | --- | --- | --- |
| `novice` 简易 | 0 / 0 / 0 | ×0（无视反击） | 无 | 选**最差**候选 | 追向可达攻击格 |
| `normal` 正常（缺省） | 5000 / 4000 / 3000 | ×1.0 | 无 | 选最佳 | 追向可达攻击格 |
| `hard` 困难 | 12000 / 10000 / 8000 | ×2.0 | ×3.0/缺失血 | 选最佳 | 追向可达攻击格 |

- `normal` 与历史行为**逐值等价**（缺省不写 = 原样）；残血集火只在目标已损血时生效（满血恒 0）。
- 敌方（`factions.enemy`）与玩家侧（`factions.player`，托管/`ai` 模式）通用；玩家侧 `strategy` 非 `auto` 时集火分与难度选择同样叠加。
- 声明式场景里**非法难度名严格报错**（exit 2）；游戏内 `Settings`（`enemy_ai_difficulty` / `host_ai_difficulty`，`user://settings.cfg` `[battle]` 节）宽容回 `normal`。

### 断言

```jsonc
{ "type": "winner", "op": "==", "value": "player" }          // player | enemy | ""（未分胜负）
{ "type": "battle_over", "op": "==", "value": true }
{ "type": "unit_alive", "unit": "u_p_0", "op": "==", "value": true }
{ "type": "unit_hp", "unit": "u_e_0", "op": "<=", "value": 10 }
{ "type": "unit_position", "unit": "u_p_0", "x": 2, "y": 2 }
{ "type": "turn_number", "op": "<=", "value": 5 }
{ "type": "steps", "op": "==", "value": 12 }
{ "type": "event_count", "op": ">=", "value": 20 }
```

数值断言支持 `== != <= >= < >`；`winner` / `battle_over` / `unit_alive` 只允许 `== / !=`。

## 战报

输出目录：`--out <dir>`，缺省 `user://battle_reports/<scenario_id>/run_<seed>/`。不同 seed（或不同 scenario_id）写入不同子目录、互不干扰；**同 scenario_id + 同 seed（或 `--out` 指向同一目录）重复运行会覆盖重写该目录下的三个文件，旧报告不保留**——需要留档请用不同 `--out`。

- **events.jsonl** —— 每行一个事件的 JSON。公共字段：`seq`（全局序号）、`turn`、`phase`、`actor`、`source`（`script` / `ai` / `runner` / `resolver`）。事件类型：`battle_start`（seed + 初始地图 + 全部单位快照）、`phase_start`、`move`（from/to/path）、`attack`（命中/未命中/必杀/反击/追击/双方伤害与血量）、`skill`（MP 扣减/冷却/逐目标命中）、`item`（剩余次数/HP·MP 变化）、`death`、`exp`、`level_up`（升到几级 + `gains` 各属性成长明细）、`wait`、`turn_end`、`battle_end`（winner）、`stop`（停止原因）。
- **result.json** —— 版本 / seed / 来源 / outcome（winner、battle_over、stop_reason、turns、steps）/ limits / 初始与最终全体单位快照（含死亡单位）/ 逐条断言评估（passed + 实际值 + 人读 summary）。
- **summary.txt** —— 人读摘要（事件流水 + 最终单位 + 断言结果）。

## 确定性契约

- 同 `seed` + 同场景 + 同 Godot 版本 ⇒ `events.jsonl` **逐字节一致**（`deterministic_replay` fixture 即此回归锚点；契约测试双跑比对）。
- **随机源边界（如实说明）**：runner 开局调用一次 Godot **进程级全局 RNG** 的 `seed(scenario_seed)`（`battle_runner.gd`），命中 / 必杀 / 技能 / 升级成长共用这一条全局 `randf` 流——**不是可注入的独立 RNG 实例**（规划阶段曾拟独立 RNG，实际实现选择了全局流）。这之所以安全，是因为 CLI 每次运行都是独立的短命 headless 进程，runner 是该进程内唯一的随机消费者（战场构建固定职业 / 武器 / 站位，不消耗随机数）。因此「同 seed 复现」的承诺限定于**单次运行单 runner** 的用法；若未来要在同一进程内跑多个 runner（或与其他随机逻辑共存），必须改为独立 RNG。可复现性还限定同一 Godot 引擎版本（`randf` / `randi` 实现属引擎内部，跨版本不承诺）。
- 单位 ID、行动顺序、AI 评分全部确定；**文件路径、显示名、时间戳不参与任何随机决策**（遵守项目确定性契约）。

## 实现边界（改动前必读）

- [共享结算器](../game/scripts/battle/battle_action_resolver.gd) 处理普攻、技能、物品、死亡标记、经验及行动状态。自动化直接调用结算器。战场通过[行动执行模块](../game/scripts/battle/battle_action_execution.gd)调用同一结算器，并等待剧情、演出与奖励展示完成。
- runner（`scripts/battle/automation/battle_runner.gd`）复刻 `turn_director.gd` 的行动驱动（move→终结构动作、敌方行动后无条件 hasActed、无敌人时全员待命），但**不带任何演出**（Tween/timer/精灵均不依赖）。
- 战报 / 存档边界：战报只写自己的输出目录；`user://settings.cfg` 与 `user://battle_saves/`（玩家进度）不受影响。
- 规则改动要同时核对战斗与 CLI 契约。技能历史场景的适用范围见[技能与物品规则](../rules/skill-item-system.md)。
