# 支援对话（story/supports/）

营地日常事件对话，按角色两两之间的好感分 C → B → A 三级解锁。共 24 组、72 段、898 条台词。
角色设定依据 [04_characters.md](../04_characters.md)，时间线依据 [05_story_branches.md](../05_story_branches.md) 与 [captions/](../captions/)。

> 本目录是导入源。Studio「关系图谱」编辑项目目录的 `supports.json`，随实时战役和正式版本发布。仓库根目录运行 `node game-archive/scripts/import-supports.mjs` 可首次生成内置项目图谱。已有文件默认拒绝覆盖，`--replace` 会丢弃图谱手工修改。

## 目录

章节两列数字为该级对话可观看的章节范围（含首尾）。

| 组合 | 主题 | C 级章节 | B 级章节 | A 级章节 | 文件 |
|---|---|---|---|---|---|
| [主角] × [主角挚友] | 挚友之间 | 2–15 | 6–15 | 9–12 | [剧本](hero__best_friend.md) · [数据](hero__best_friend.json) |
| [主角] × [精灵同伴] | 兜帽与汤勺 | 4–8 | 8–11 | 9–11 | [剧本](hero__elf.md) · [数据](hero__elf.json) |
| [主角] × [骑士团副官] | 军纪与人情 | 2–15 | 7–15 | 11–15 | [剧本](hero__adjutant.md) · [数据](hero__adjutant.json) |
| [主角挚友] × [骑士团副官] | 毒舌与铁板 | 2–15 | 6–15 | 9–12 | [剧本](best_friend__adjutant.md) · [数据](best_friend__adjutant.json) |
| [天马斥候] × [精灵同伴] | 从敌视到护卫 | 4–7 | 8–13 | 9–13 | [剧本](pegasus__elf.md) · [数据](pegasus__elf.json) |
| [佣兵弓手] × [天马斥候] | 佣兵课堂 | 3–8 | 7–15 | 9–15 | [剧本](merc__pegasus.md) · [数据](merc__pegasus.json) |
| [精灵同伴] × [随军司祭] | 安神药水 | 4–8 | 9–12 | 13–13 | [剧本](elf__priest.md) · [数据](elf__priest.json) |
| [骑士团副官] × [佣兵弓手] | 账本两本 | 2–8 | 7–15 | 9–15 | [剧本](adjutant__merc.md) · [数据](adjutant__merc.json) |
| [主角挚友] × [精灵同伴] | 安静的人 | 4–8 | 8–13 | 9–13 | [剧本](best_friend__elf.md) · [数据](best_friend__elf.json) |
| [黑市窃贼] × [佣兵弓手] | 同行 | 6–8 | 8–15 | 9–15 | [剧本](thief__merc.md) · [数据](thief__merc.json) |
| [烬民狂战士] × [随军司祭] | 石臂与白发 | 9–10 | 9–12 | 13–13 | [剧本](berserker__priest.md) · [数据](berserker__priest.json) |
| [老将盾卫] × [天马斥候] | 老兵的灶台 | 3–8 | 7–15 | 9–15 | [剧本](shield_veteran__pegasus.md) · [数据](shield_veteran__pegasus.json) |
| [主角] × [佣兵弓手] | 雇主与佣兵 | 2–8 | 7–12 | 9–12 | [剧本](hero__merc.md) · [数据](hero__merc.json) |
| [主角] × [天马斥候] | 团长与斥候 | 3–7 | 8–11 | 9–11 | [剧本](hero__pegasus.md) · [数据](hero__pegasus.json) |
| [主角] × [随军司祭] | 棋局与忠告 | 2–8 | 9–12 | 14–15 | [剧本](hero__priest.md) · [数据](hero__priest.json) |
| [主角挚友] × [天马斥候] | 木枪与木剑 | 3–8 | 8–13 | 9–15 | [剧本](best_friend__pegasus.md) · [数据](best_friend__pegasus.json) |
| [主角挚友] × [佣兵弓手] | 毒舌对毒舌 | 2–8 | 7–13 | 9–12 | [剧本](best_friend__merc.md) · [数据](best_friend__merc.json) |
| [骑士团副官] × [老将盾卫] | 两代老兵 | 2–8 | 7–13 | 9–15 | [剧本](adjutant__shield_veteran.md) · [数据](adjutant__shield_veteran.json) |
| [骑士团副官] × [天马斥候] | 军纪课 | 3–7 | 8–13 | 9–15 | [剧本](adjutant__pegasus.md) · [数据](adjutant__pegasus.json) |
| [黑市窃贼] × [精灵同伴] | 锁与疤 | 6–8 | 8–12 | 9–13 | [剧本](thief__elf.md) · [数据](thief__elf.json) |
| [烬民狂战士] × [精灵同伴] | 烬海的账 | 9–11 | 9–12 | 9–13 | [剧本](berserker__elf.md) · [数据](berserker__elf.json) |
| [主角] × [主角兄长] | 一母所生 | 12–13 | 13–15 | 14–15 | [剧本](hero__brother.md) · [数据](hero__brother.json) |
| [天马斥候] × [年轻圣裁骑士] | 信过同一本书 | 12–13 | 13–15 | 14–15 | [剧本](pegasus__young_paladin.md) · [数据](pegasus__young_paladin.json) |
| [主角挚友] × [帝国旧友] | 碎月湾旧识 | 11–13 | 13–15 | 14–15 | [剧本](best_friend__imperial_friend.md) · [数据](best_friend__imperial_friend.json) |

## 分支限定

这几组只在对应分支下开放，条件写在每幕的 `support.requires` 里。

| 组合 | 条件 |
|---|---|
| [主角] × [主角兄长] | `route=B`（第 11 章选 `route_b_crush_theocracy`） |
| [天马斥候] × [年轻圣裁骑士] | `route=B` |
| [主角挚友] × [帝国旧友] | `choice=allow_convoy`（第 10 章放行车队） |

## 解锁规则（建议值，可调）

| 等级 | 累计好感 | 前置 |
|---|---|---|
| C | 20 | 两人均已入队 |
| B | 50 | 看过 C |
| A | 90 | 看过 B |

有效治疗或增益每名友军 +5。主动普攻或伤害技能每次为正交相邻的存活友军各 +2。仅胜利结算入档。
双方在队、章节及分支符合时，与营地居民交谈可选择「支援会话」。按 E 继续，Esc 中断，读完才记为已读。

## 章节范围的理由（防剧透）

- 精灵的族长之女身份在第 9 章公开，此前的对话只留疑点。
- 献祭代价在第 12 章只告诉主角，并要求保密。主角 × 精灵的支援止于第 11 章，其他人的支援不知情。
- 精灵在 14A／15B 牺牲，与她相关的支援最晚到第 13 章。
- 司祭的旧账在第 13 章公开，涉及「原谅」的对话只在第 13 章。
- 「第 13 章」包含 13A 与 13B。窗口只有一章的对话需要在营地优先提示，否则容易错过。

## 数据格式

沿用 captions 的 `speakers` + `scenes[].lines`，每幕另加 `support` 字段：

```json
{"pair": ["hero", "elf"], "rank": "B", "required_points": 50,
 "min_chapter": 8, "max_chapter": 11, "requires_scene": "support_hero__elf_c"}
```

`trigger` 为 `support_c` / `support_b` / `support_a`。营地按支援条件单独调度，使用角色立绘文件名作为战场 ID，保留旧地图的姓名匹配。

角色 id 统一为 `merc`、`shield_veteran`（captions 各章里混用了 `merc_archer`／`mercenary`、`veteran_shield`／`shield_vet`）。
