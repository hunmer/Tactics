# 技能与物品

新技能在工作台「素材 → 技能 → 战斗」中创建。战役快照优先，其次是内置档案中带 `skillId` 的正式技能。缺库或旧库未建档时才用 [skills.json](../game/data/skills.json)。主动清空的库必须保持空表。

- [新单位装配](../game/tests/game_rules_contract.gd)区分 `professionIds` 缺省与空数组。前者沿用武器推荐，后者取消自动授予。职业非空 `defaultSkills` 优先。保留已有存档的技能与冷却。
- 背包条目是 `{id, uses}`。[职业归一化](../game/scripts/core/professions.gd)当前不传递 JSON 的 `defaultItems`，默认背包在 [ItemData](../game/scripts/core/items.gd)。[UnitFactory](../game/scripts/core/unit.gd) 接受直接注入的职业字典。`PlacedUnit.skillIds/itemIds` 仅兼容旧格式。
- 玩家和 AI 共用 [SkillSystem.area_options](../game/scripts/systems/skill_system.gd)。范围中心可为空地，确认时需覆盖合法目标。用 [BuffSystem.effective_stat](../game/scripts/systems/buff_system.gd) 读生效值，用 [EquipmentData](../game/scripts/core/equipment.gd) 读 HP/MP 容量。反击按守方射程判定，法杖在射程内保留掷骰以兼容回放。
- [回合开始](../game/scripts/systems/turn_manager.gd)先处理全员持续伤害、恢复和跳过行动，再处理强制攻击，避免额外行动。元素抗性影响技能直接伤害，满抗仍算命中，免疫单独判定。战役我方出场位的抗性和免疫仅在本关生效。
- 结算先于演出。多段飘字不能重复结算。击退时飘字锚定原格，动画结束后移到结算格。致死时先展示 HP 变化，等图集和尾粒子结束再倒地淡出。

## 按改动选测

- 档案字段、命中附效和持续状态示例见 [Web 校验用例](../game-archive/shared/battle_skill.test.mjs)。执行 `node --test tools/game_rules.test.mjs game-archive/shared/battle_skill.test.mjs game-archive/shared/skill_area.test.mjs`。
- 运行 `python3 tools/run_contracts.py --test <名称...>`，按下表选取。

| 变更 | 契约 |
| --- | --- |
| 初始配置、道具消耗、MP、冷却、选格 | [game_rules](../game/tests/game_rules_contract.gd)、[skill_expansion](../game/tests/skill_expansion_contract.gd) |
| 反击、治疗、满值过滤 | [counter_heal_rules](../game/tests/counter_heal_rules_contract.gd) |
| 吸血、击退、抗性、控制、状态叠加与读档 | [attack_event](../game/tests/attack_event_contract.gd)、[battle_status_compat](../game/tests/battle_status_compat_contract.gd)、[status_icons](../game/tests/status_icons_contract.gd) |
| 致死飘字、特效与退场次序 | `immersive_stage`、`immersive_battle_integration`、`immersive_stage_fx_real` |
| 自动决策与实战 | `battle_automation`、[托管](autoplay-hosting.md) |

[SkillTest.tscn](../game/scenes/test/SkillTest.tscn) 是历史自测，使用随机种子且汇总后不会主动退出。自动验收用带断言和退出码的契约。
