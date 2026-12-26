# 托管

托管只接管玩家方，不要同时注入手动行动或改正常开局默认值。用隔离存档，恢复快照会带回托管状态和偏好。

- [场景用例](../game/tests/battle_action_chain_contract.gd) 展示实战开关。新战斗可在实例化前准备含 chapter 和 `hosting: true` 的 `SceneArgs.battle_args`。无参 Battle 打开单挑示例。
- [TurnDirector](../game/scripts/battle/turn_director.gd) 控制自动阶段，[PlayerAI](../game/scripts/systems/player_ai.gd) 定义偏好和策略。卡住时依次检查托管开关、玩家阶段、动画等待、可达目标和结束标记。
- 选测 `python3 tools/run_contracts.py --test battle_action_chain battle_save`。模拟只验证规则。若需现场观察，按 [调试流程](../.dsh/skills/godot-debug/SKILL.md) 限时等待并断言回合推进与胜负。
