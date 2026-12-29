# CV01 · 灰雪之夜 · 未竟仪式（序章开场过场动画）

## 一、视频元信息

| 字段 | 值 |
|---|---|
| `video_id` | `cv01_prologue_ash_snow` |
| `chapter_id` | `ch00`（序章 · 二十年前的灰雪） |
| `insert_trigger` | 新游戏开始 / 序章开场（可替代或紧接 `ch00_prologue_ritual` → `ch00_prologue_fracture` → `ch00_prologue_parting`） |
| `duration` | ~65 秒（11 镜头，S09 与 S10 在分镜工程中合为一段） |
| `aspect_ratio` | 16:9（1280×720 交付 / 1080p 母版） |
| `route` | 共通（全路线开篇） |
| `bgm` | `bgm_prologue_ritual` → `bgm_ash_cataclysm` → `bgm_grey_snow_parting` |
| `color_script` | 深夜墨蓝 + 圣金白光 → 惨白过曝 → 铅灰死寂石粉 |

---

## 二、演出定位与情感曲线

- **类火纹定位**：开场序幕灾变 CG（类似《火焰纹章：风花雪月》赤红谷序幕 / 《觉醒》断章），在玩家进入第一章战棋前，用 1 分钟建立全作核心世界观——**四卷禁忌、灰潮起源、精灵血债、双祭司宿命分歧**。
- **情感曲线**：庄严压抑（祭坛祷告）→ 狂热失控（许愿撕裂源脉）→ 屏息窃卷（精灵族长中箭，拼死携卷脱身）→ 窒息死寂（全坛石化与灰雪初降）→ 寒意伏笔（两人背道而驰）。

---

## 三、出场角色视觉锚点

| 角色（占位） | 关键视觉特征 |
|---|---|
| `[上任圣座]` | 花白长发、繁复象牙白配圣金与深紫长袍、枯瘦双手紧握金色权杖、狂热浑浊的双眼 |
| `[精灵族长]` | 初登场混在内圈信徒中，白金兜帽遮住银白长发与尖耳、翠绿决绝双眸、额头正中燃烧般发亮的**银白母晶**、藏在袍下的细长精灵剑 |
| `[神权国圣座]`（青年） | 白金祭司袍、兜帽被狂风吹落、平静偏执的眼神（二十年后现圣座年轻态） |
| `[随军司祭]`（青年） | 同款白金祭司袍、未白头、神色惊恐痛苦、结尾解下白袍留在灰雪中 |

---

## 四、逐镜头分镜脚本（Shot-by-Shot）

| 镜头 | 时间轴 | 景别 / 运镜 | 画面内容与构图 | 字幕 / 台词（外挂） | 音频（BGM / SFX） |
|---|---|---|---|---|---|
| **S01** | 00:00–00:06 | 大远景 / 缓慢俯冲推进 | 黑屏淡入。二十年前东南高原深夜，尚未石化的荒原上，一座纯白环形祭坛矗立在夜幕下。数百名白金祭司匍匐成同心圆，阵眼上方四卷古老羊皮卷轴缓缓旋转。 | 旁白：「有人想替全世界许愿，于是世界开始了漫长的石化。」 | `bgm_prologue_ritual` 低沉圣咏起；夜风呼啸 |
| **S02** | 00:06–00:13 | 仰拍中近景 → 极特写 | 祭坛最高处，`[上任圣座]` 迎着狂风张开双臂，法袍猎猎作响；切至他高举权杖的颤抖枯手与疯狂瞳孔。一道近乎失色的惨白源脉光柱轰然冲破云层，照亮夜空。 | `[上任圣座]`：「以四卷之名，我向源脉立誓——愿新世界降临，愿一切不信神者皆化作尘土！」 | `sfx_leyline_surge` 源脉撕裂轰鸣；石板龟裂声 |
| **S03** | 00:13–00:18 | 双人中景（低角度侧拍） | 石阶下，两名年轻白袍祭司并肩而立。左侧青年 `[神权国圣座]` 仰望光柱神色痴迷；右侧青年 `[随军司祭]` 紧攥圣徽、惊恐盯着阵眼边缘剧烈扭曲的冷蓝排斥光晕。 | `[随军司祭]`：「不对……师兄！『灵语残卷』在排斥——！」<br>`[神权国圣座]`：「住口！低头祈祷！」 | 狂风呼啸；低频共鸣刺耳拉高 |
| **S04A** | 00:18–00:23 | 低位横移 → 缓抬定镜 | 白金兜帽信徒俯首合掌，右前方一人的袖口露出一截浅金编绳。沿指尖方向左移，越过发亮的阵纹，抬镜至阵眼上方四卷同框。右前方的「灵语残卷」离镜头最近。尾帧使用去掉右侧披风的 `C04_scrolls_clean.png`。 | （无台词） | 衣料轻响渐入阵眼低鸣 |
| **S04B** | 00:23–00:28 | 四卷近景 → 跟拍回摇 | 承接同一张四卷图。一条浅金编绳从右侧甩入，活套越过右前方那卷的顶端，滑到卷腰收紧。信徒猛地回拉，镜头跟着卷轴向右移动，其余三卷仍悬在阵中。他左手接卷，绳圈松垂，阵眼的金色封印却仍牵着残卷。风掀起帽沿，露出银发、尖耳与额心母晶。是 `[精灵族长]`。他护卷拔剑。 | （无台词） | 甩绳破空、绳结勒紧、羊皮纸摩擦与骤起的风声 |
| **S05** | 00:28–00:36 | 侧面近景 → 残刃特写 → 硬切高座全景 | **0–1 秒**，族长护卷引风。**1–2.5 秒**，一箭自右后方射入左肩胛下方，箭尾颤动，白袍洇红。他单膝跪倒，以剑撑入阵眼石缝。母晶骤暗，风止尘落。**2.5–4.5 秒**，他带箭喘息，颤手压下剑柄。母晶闪了两次才亮起，旋风合拢，封印崩断，银剑折断。族长负伤携卷消失，镜头在石缝中的残刃和血滴上停半秒。**4.5 秒硬切**，高座上的 `[上任圣座]` 惊愕前倾，向左伸手急喊。众人尚未石化。 | `[上任圣座]`：「不——！！还我圣卷！！」 | 弓弦骤响、闷哼，风声中断；急喘、剑折、风啸，硬切后喊声回荡 |
| **S06** | 00:36–00:44 | 震撼全景 → 连续快切 | 失去收束的光柱轰然逆流！画面闪白一帧后褪为死寂铅灰。快切：`[上任圣座]` 向前伸出的指尖瞬间化作粗糙灰岩，裂纹爬上惊恐扭曲的脸；数百名信徒与俘虏齐齐凝固为灰白石像林；其余三卷化作三道流光射向天际。 | （无台词，留白给视觉冲击） | 声音瞬间抽空半秒，随即玻璃崩碎巨响 + 万物结晶咔嚓声 |
| **S07** | 00:44–00:50 | 特写俯拍 / 缓慢拉升 | 天空开始飘落温热死寂的**灰雪**。一片灰雪落在枯草上，草叶瞬间褪色化作灰白脆石。镜头拉升，整座纯白祭坛已成死寂石林。 | 旁白：「天空开始下雪了。带着石粉味的灰雪。」 | 切换 `bgm_grey_snow_parting` 孤寂风声与稀疏钢琴 |
| **S08** | 00:50–00:57 | 双人正反打中景 | 石化边界外，青年 `[随军司祭]` 瘫跪灰尘中发抖；青年 `[神权国圣座]` 却缓缓站直，伸手接住一片灰雪，眼底燃起比先师更偏执的冷火，拾起沾灰的白金圣徽拭去石粉。 | `[神权国圣座]`：「这不是诅咒……这是神明的净化。先师未竟之路，由我走完。」 | 钢琴单音坠落；风卷灰尘声 |
| **S09** | 00:57–01:02 | 背面远景 / 静止机位 | 青年 `[随军司祭]` 解开颈间搭扣，纯白教袍滑落灰地。他转身迈入漫天灰雪向西离去，两人背道而驰；狂风卷起灰雪迅速抹平脚印。 | `[随军司祭]`：「总得有人活下来，记住今夜真正发生过什么。」 | 教袍落地微响；风雪渐强 |
| **S10** | 01:02–01:05 | 淡黑转场 | 灰雪铺满镜头化作纯黑，淡出主标题《余烬与四卷》与字幕「二十年后」。 | 标题卡：「二十年后 · 第一章 银泪河的烽火」 | 远方低沉战鼓隐约响起 |

---

## 五、关键镜头 AI 生图 / 生视频 Prompt（节选）

> 使用时在每条前拼接 `README.md` 的 `STYLE_PREFIX`，负面词拼接 `NEGATIVE`。

- **S02（源脉撕裂）**：
  `Low-angle dramatic shot of an elderly fanatic high priest in ivory-white and gold-trimmed vestments raising a gilded staff on a massive white stone circular altar at night, four ancient glowing parchment scrolls orbiting above, a blinding cold cyan-white ley-line beam tearing open the dark storm clouds, swirling dust and cracking stone pillars, high-contrast anime cel-shading.`
- **S04A（移向四卷）**：
  `Track left from the praying hands of the hooded worshipper across the glowing floor and tilt up to the four hovering scrolls in C04_scrolls_clean.png, with an unobstructed view of the right side. Hold the exact composition.`
- **S04B（绳套窃卷）**：
  `Start on the identical four-scroll frame. A single braided rope flies in from screen right. Its loop slips over the front-right scroll and tightens around its middle. Track the scroll swiftly right into the worshipper’s left hand. The other three stay suspended. The rope goes slack but a glowing seal still binds the scroll to the altar. Wind lifts the hood rim, revealing silver hair, a pointed ear and a luminous forehead crystal as the elf draws his sword.`
- **S05（中箭断剑）**：
  `The elf chieftain starts a wind spell. A single arrow strikes his back below the left shoulder blade. The shaft quivers as he drops to one knee, bracing his sword in a crack in the ritual circle. Wind dies. Gasping, he forces the spell to flare again. His blade snaps as the whirlwind carries him away with the scroll and the arrow still lodged in his back. Hold half a second on the broken blade and drops of blood. Hard cut at 4.5 seconds to the living high priest reaching from his throne in disbelief. No petrification yet.`
- **S06（全坛石化）**：
  `Haunting wide shot of a ruined circular white altar frozen in time, hundreds of kneeling priests and the high priest instantaneously petrified into jagged pale gray stone statues, cracks spreading across stone faces, three glowing scrolls shooting like meteors across a lead-gray sky, ash snow beginning to fall.`
- **S09（分道扬镳）**：
  `Melancholic wide back-view shot in falling gray ash snow, two young priests in white-and-gold robes standing at the edge of a petrified statue field, one walking away into the western storm leaving his discarded white cloak covered in ash on the ground, the other standing still facing the ruins.`

---

## 六、游戏引擎接入说明

- **播放时机**：点击「开始新战役」后直接播放 `CV01`。
- **跳过行为**：玩家按住 `ESC` 跳过时，直接进入 `ch01_pre_battle`（若希望保留序章可交互阅读，可在设置中提供「序章以动画/对话模式播放」选项，默认直接播放 `CV01` 后淡入第一章）。
