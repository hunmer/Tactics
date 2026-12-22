# 抉择回应台词（story/reactions/）

玩家做过的抉择，在之后的营地里被人提起。每条是一两句短对话，营地开放时播一次。

| 文件 | 抉择 | 选项 id |
|---|---|---|
| [ch07_captive.md](ch07_captive.md) | 降将之颈 | `execute_general` / `spare_general` |
| [ch10_convoy.md](ch10_convoy.md) | 暗夜车队 | `allow_convoy` / `intercept_convoy` |
| [ch11_route.md](ch11_route.md) | 分水岭 | `route_a_crush_empire` / `route_b_crush_theocracy` |
| [ch13_priest.md](ch13_priest.md) | 司祭旧账 | `priest_confess_publicly` / `priest_hold_line_first` |

选项 id 与 captions 一致，游戏现在会把它们记进冒险档的剧情 sidecar。这些回应台词本身尚未接入。
第 13 章 captions 里的两个选项是「当众认账」和「先守住防线」，与分支文档的「揭露／隐瞒」不完全一样，这里以 captions 为准。
说话人已离队时跳过该条。
