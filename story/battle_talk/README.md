# 战场互动台词（story/battle_talk/）

| 文件 | 内容 | 建议触发 |
|---|---|---|
| [duels.md](duels.md) | 特定角色对上特定敌人 | 两者首次交战，每场一次 |
| [downed.md](downed.md) | 濒死、阵亡遗言、同伴反应 | 生命低于三成；阵亡时 |
| [recruit.md](recruit.md) | 战场劝说与招降 | 指定角色相邻时使用「交谈」 |

Godot 使用 [对白表](../../game/data/battle_talk.json) 和 [章节绑定](../../game/data/story_bindings.json)，按角色 ID 或完整姓名匹配，不根据职业推断。可在[日语试听页](../../gen/audio/battle_ja/index.html#talk)逐句核对。

- 濒死只在我方存活且 HP 低于上限 30% 时触发。阵亡后按原稿顺序取第一位在场的存活同伴回应。
- 对决与濒死的播放记录随战场存档保留。交谈限上下左右相邻，消耗发起者行动。招募对象本场加入我方，下回合可行动。帝国降将仅退场，不计击杀奖励。
- 第 10 章及以后，挚友劝说帝国旧友时检查 `ch10` 的 `allow_convoy` 选择，未放行则播放通用拒绝回应。
