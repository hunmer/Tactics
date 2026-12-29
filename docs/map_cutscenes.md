# 地图剧场（cutscenes）

地图剧场让场景地图上的角色**走位、面对面对话、镜头跟随**，取代单独弹出的 captions 对话框。一张地图可以挂多个剧场，数据写在地图文档顶层的 `cutscenes` 字段，在 game-archive 地图编辑器的「剧场」标签页编辑。台词可直接引用 `story/captions` 的幕，不必重写。

场景地图和战斗地图共用播放器。场景地图在漫步或章回流程中演出，战斗地图在战前、战中和战后的剧情钩子中演出。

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
| `trigger` | `manual`（默认，测试或以后的事件触发）/ `on_enter`（冒险模式首次进入该场景时播放一次）/ `story`（章回流程播到 `captions` 指定的幕时在本图演出，见[章回舞台](#章回舞台)） |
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
| `say` | `line` 或 `text`（二选一），`actor?`，`style?`（`bubble`/`box`），`gesture?`（地图对白框用 `raise_staff` 举杖，台词结束后放下，缺动作时照常播放），`emote?`（章回舞台、战场的底部对白可用 `alert` 感叹、`question` 疑问、`silence` 无语、`anger` 愤怒，随本句显示在说话人头顶） | 有演员的台词显示为头顶气泡，旁白或没有演员的台词显示为对话框。`story` 剧场默认全部显示为底部对话框。说话人不在画面内时，镜头会先移过去 |
| `wait` | `seconds` | 停顿 |
| `join` | — | 等待所有 async 走位结束 |
| `place` | `actor`，`to`（`[x, y]` 或 `null`） | 直接落位，用于出场和开幕站位。`null` 退场并让出格子，之后可再次出场 |
| `weather` | `mode`（`clear`/`rain`/`snow`/`fog`/`sandstorm`），`level?` | 雨、雪、迷雾和沙尘暴均可设整数 1–5 级，默认 3 级。`clear` 不带等级，让天气逐渐转晴 |

例如 `{ "op": "weather", "mode": "snow", "level": 4 }` 会在 2 秒内过渡到四级雪。再次指定 `snow` 并将 `level` 改为 1 可减弱雪势，用 `{ "op": "weather", "mode": "clear" }` 停雪。切换天气不阻塞后续动作，若要等过渡完成再执行下一步，插入 `{ "op": "wait", "seconds": 2 }`。

同一演员的动作串行执行：上一个 async 走位没走完时，对该演员的 `face`/`say`/`move` 会等它走完。

- **自写旁白**：`{ "op": "say", "actor": "narrator", "text": "…" }`，显示为不带说话人名的对话框；`narrator` 不是地图单位，编辑器不会提示缺席。
- **占位人物**：地图上暂时没有的人物，`cast` 里直接写显示名（如 `"elf": "精灵同伴"`）。播放时该演员的 `move`/`face` 跳过，台词退成对话框，名字取 captions 说话人名；没有 captions 名字时用 cast 引用（去掉 `#n`）。等地图摆上同名单位后自动变成真人走位和气泡，剧本不用改。

## 运行时行为

- 头顶台词只显示文字框。使用底部对白时，发言人头顶循环显示三点气泡。换人时跟随新演员，旁白、演员缺席或台词结束时隐藏。剧本指定的表情显示在气泡左侧。[表情图集](../game/assets/markers/emotes.png)按感叹、疑问、无语、愤怒排列，每种占三行，以每秒 30 帧播放，前 7 帧入场一次，后 47 帧循环。
- 演出期间锁住漫步输入，NPC 闲逛和闲聊气泡暂停；**点击、Enter、空格或 E 推进台词**（打字未完时先显示全文），**Esc 跳过**，跳过时进行中的走位直接到达终点，之后的步骤都瞬时执行，终点位置和完整播放一致。
- 场景地图没有结算，走位会直接改变单位格位，终点只在本次会话内保留，不写存档。走动过的居民以终点为新的闲逛中心。
- `on_enter` 剧场等加载遮罩和弹窗关闭后才播放。已看标记在播放**前**写入冒险档案的 story sidecar（键为 `cutscene:<地图 id>`），所以崩溃、读档或中途跳过都不会重播。
- 坏数据一律降级：未知 op、演员不存在、captions 行越界时跳过该步并 `push_warning`，不阻断场景。
- 纯表现：不参与地形和素材的确定性快照，不消耗任何随机数。

## 章回舞台

章回流程（故事画布里的分组）播到某一幕时，如果有地图剧场以 `trigger: "story"` 绑定了这一幕，就在那张地图上演出，否则照旧全屏对话。

- 底部对话框从第一句一直留到幕末，保留立绘、历史对话和跳过。走位期间显示上一句并停用「继续」。镜头整体上移，演员不会被对话框挡住。
- 在章回 `lines` 的台词或旁白上填写 `"sfx": "sfx_alarm_bell"` 等[已登记的音效](../game/scripts/story/story_sfx.gd)。地图舞台、战场和全屏对白在显示该句时播放一次，换句或跳幕即停止。音效走 Effects 总线，有配音时降低 5 dB，不延长自动推进时间。
- 连续几幕绑定同一张地图时沿用同一个舞台，不重新加载。从中途读档会直接从某一幕开始，所以每幕开头都要用 `place` 摆好全部演员，不要依赖上一幕的终点。
- 主角默认站在 `playerUnits` 的位置。主角没有出场的幕用 `{ "op": "place", "actor": "@leader", "to": null }` 收起。
- 舞台上不生成野生动物，也不显示漫步 HUD。对话框已经占去下方画面，一般不需要再开 `cinematic` 黑边。
- **不用建关卡**：发布和实时同步按绑定关系把地图自动附在 `campaign.json` 的关卡之后（带 `story: true`，不出现在场景列表），并在 `opening.stages` 登记 `幕 id → { level, cutscene }`。多张地图绑定同一幕时取地图 ID 靠前的一张。
- 舞台地图校验不通过时，发布返回 422，实时同步则告警并让该幕使用全屏对话。游戏端加载失败时同样退回全屏对话。
- 故事画布的「试玩」会内嵌已保存的舞台地图。网页样章（`scripts/web-sample.mjs`）不带舞台，仍用全屏对话。

以下各幕使用独立舞台。

| 地图 | 幕 |
| --- | --- |
| 序章 · 纯白祭坛（`1f6a0c52-…-a100`） | `ch00_prologue_ritual`、`ch00_prologue_fracture`、`ch00_prologue_parting` |
| 第一章 · 边境望楼与西街口（`1f6a0c52-…-a101`） | `ch01_pre_battle` |
| 第二章 · 灰石关难民马厩（`1f6a0c52-…-a102`） | `ch02_pre_hire_allies` |
| 第三章 · 焚毁的天马牧场（`1f6a0c52-…-a103`） | `ch03_ranch_whistle`，随后回到山道接 `ch03_pre_pegasus_join` |
| 第六章 · 黑市囚牢与金库（`1f6a0c52-…-a106`） | `ch06_mid_thief_defects`、`ch06_mid_vault_breach` |

第六章第 2 回合起，主角招降黑市窃贼后进入囚牢。接敌首领或第 5 回合进入金库，窃贼缺席时仅播放夺卷对白。战斗中用独立视口承载舞台，保留战场和原镜头。舞台缺失或台词行号与章节不一致时，继续使用战场演出或对白。

## 战场演出

战棋地图上，`move` 默认跟拍移动的演员。多人同时移动时优先跟拍最后开始移动的人，走完后回到仍在移动的上一人。`follow` 可指定跟拍对象，设为 `null` 可固定镜头。切换机位或聚焦发言人时停止当前跟拍，下一次走位恢复自动跟拍。

工作台将战场剧场引用写入 `opening.battleActs`。战前有专用场景舞台时优先在该舞台播放，其余符合条件的幕交给战场。战斗端按章和幕匹配，带选项、缺少绑定或台词顺序不完整时沿用全屏对话。

[战场宿主](../game/scripts/battle/battle_cutscene_host.gd)单独记录演员位置。移动只作用于精灵，靠近演员时优先寻找可达空格。缺席演员的动作跳过，台词照常显示。播放期间锁住战斗输入，跳过和正常结束都会恢复位置、朝向和镜头。用 `battle_story_stages` 核对主线剧场、回退、单位格位和战斗随机序列。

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

快照使用工作台导出的完整地图，或用 [readMapEnvelope](../game-archive/server/map-storage.mjs) 读取 `info.json` 后取返回值的 `document`，其中已合并格网、剧场和素材等分文件。灰石关驿站（`fr_greystone_pass_inn`）的 `inn_council_rift` 进入时播放，引用 ch02「兄弟决裂」幕。手动剧场 `refugee_aunt_plea` 分别用 `npc_refugee_aunt` 和 `npc_refugee` 绑定两位难民。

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
| `game/scripts/scenes/story_flow_preview.gd` | 章回流程播放器：按 `stages` 打开舞台、逐幕演出、失败时退回全屏对话 |
| `game-archive/server/story-stages.mjs` | 查找 `story` 剧场，把舞台地图附进发布与实时同步 |
| `game/scripts/scenes/campaign_town.gd` | `play_cutscene` / `play_entry_cutscenes`、演出期间的输入屏蔽、镜头跟随目标 |
| `game/scripts/core/battlefield_loader.gd` | `cutscenes` / `cutscene_captions` 透传 |
| `game-archive/shared/cutscene.mjs` | Web 端 schema（严格）与编辑器辅助；与 GDScript 版同一契约，**改字段要两边同步** |
| `game-archive/src/features/maps/CutscenePanel.tsx` | 「剧场」面板 |
| `game-archive/server/maps.mjs` | 预览接口的 `cutscene` 参数与 captions 内嵌 |

测试：`tests/cutscene_script_contract.gd`、`tests/cutscene_player_contract.gd`、`tests/town_cutscene_contract.gd`（真实地图演出）、`tests/story_flow_preview_contract.gd`（章回舞台与回退）；`shared/cutscene.test.mjs`、`server/story-stages.test.mjs`、`server/maps.test.mjs`（预览剧场）。

## 后续

- 可视化的时间轴和走位编辑器，取代 JSON 文本框。
- 更多 op：表情或动作切换、音效和 BGM、并行镜头轨、分支选项。
- `manual` 剧场的游戏内触发，比如和某个 NPC 交谈、走进某片区域。
