---
name: battle-skill-fx
description: 为 Tactics 创建或修改战棋技能、PixelFX 像素特效、音效时间轴和伤害或治疗事件。适用于把技能分配给职业、配置群体选格、将档案特效接入 Godot 战棋与沉浸式战斗、排查预览与实战差异及发布验收。
---

# 战斗技能与特效

先按 [技能与物品规则](../../../rules/skill-item-system.md) 确定交付到预览、内置实战还是指定战役。仅调演出时保留原数值、装配和目标。核对施法武器、MP、冷却、目标中心、命中次数与显示段数、音轨和事件帧。

## 读真实数据

在工作台「素材 → 技能」编辑或用 [defaultDescriptor / validateAssetDescriptor](../../../game-archive/src/features/assets/descriptor.mjs) 创建和校验。正式技能有 skillId，演示技能不进战斗表。新条目 id 与 skillId 一致，保留旧映射如 power_surge → powerSurge。职业列表为空不自动授予。iconId 保留前导零。查询当前支持的类型、目标、状态和范围：

```powershell
node --input-type=module -e "import * as b from './game-archive/shared/battle_skill.mjs'; import {areaNames} from './game-archive/shared/skill_area.mjs'; console.log(b.skillTargets,b.conditionLabels,b.periodicKinds,areaNames)"
node --test tools/game_rules.test.mjs game-archive/shared/battle_skill.test.mjs game-archive/shared/skill_area.test.mjs
```

按 [battle_skill.mjs](../../../game-archive/shared/battle_skill.mjs) 校验 onHit、condition、属性、费用和射程。状态与实际结算用 [attack_event 契约](../../../game/tests/attack_event_contract.gd) 检查。预览和结算击退时传 grid。抗性与免疫分开测。致死时保留飘字与尾粒子再退场，读档不重复结算。

## 装配与选格

- 用新建单位核对 [职业默认技能](../../../game/scripts/core/unit.gd) 和 [技能推荐](../../../game/scripts/core/skills.gd)。显式 defaultSkills 可能覆盖推荐，单一单位沿实际构建路径写 unit.skills。单查旧存档与战役快照。检查 [武器和耐久](../../../game/scripts/battle/battle_ui_unit_menu.gd)。
- [范围几何](../../../game-archive/shared/skill_area.mjs) 的编辑器示例朝上。实际方向按施法者到中心的主轴，等距优先横向，原地向上。中心可空，范围内要有合法目标。边界截断，覆盖可伸出施法射程。新增形状同步 SkillData、SkillSystem.area_contains、编辑器、AI、威胁图和 targets_for。

## 特效与发布

[特效与音轨操作](references/pixelfx.md)。实战 blizzard 和演示 demo_frost_nova 可共用 fx_frost_nova。改色、粒子或战棋倍率优先用 effectParams。改共享事件、音轨前查其他使用者，独立版本另分配特效 ID。核对内置库的真实载荷与帧号。飘字只显示结算结果。真正的多段命中、分波死亡或新状态要同步结算、预览、事件、AI 和契约。

优先检查目标战役的显式快照与 [实际内容上下文](../../../game/scripts/core/game_content_context.gd)。技能快照不带图集，须另查内置库。仅按要求发布，不改历史文件。发布后回读目标版本的内容指针、条目和职业，再重载战役。

按[验收与排错](references/verification.md)选测。报告技能与特效 ID、职业、武器、关键帧及秒数、保存或发布状态、实测范围和复现步骤。
