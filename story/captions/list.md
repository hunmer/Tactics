---

## 一、固定风格提示词（所有场景共用前缀 / 后缀）

**中文版**
> 日漫二次元动画背景，2D赛璐璐画风，清晰细线稿（暗调色线，非纯黑），平涂色块与硬边阴影，远中近三层空气透视，越远越偏冷压暗；中世纪黑暗奇幻史诗基调，低饱和压抑色板（铁灰、夜墨、羊皮、血锈、暗金），「暖底冷锋」光照对比（火把/篝火为暖光，唯有源脉魔法呈冷冽蓝紫自发光且克制稀有）；16:9横版对话背景，纯空镜无人无角色无UI无文字，中下区域留出干净空间用于摆放角色半身像与对话框。  
> **负面**：人物、角色、动物、文字、UI、对话框、水印、照片写实、厚涂油画、3D写实渲染、像素风、过饱和霓虹、柔光空气刷糊面。

**English Prompt（生图直接拼接）**
```text
Japanese anime background art, 2D cel-shaded style, clean crisp colored lineart (no pure black outlines),
flat base colors with hard-edged 2-tone shadows, 3-plane atmospheric perspective (distant layers cooler and darker),
dark fantasy medieval epic tone, desaturated grim palette (iron gray, night ink, parchment, blood rust, dark gold),
warm-fire vs cold-magic lighting contrast (torches and campfires warm, rare leyline magic glowing icy blue-violet),
16:9 wide visual novel dialogue background, empty scenery, clean open lower-center framing for character busts and dialogue box.
NEGATIVE: characters, people, silhouettes, text, UI, watermark, photorealistic, oil painting, impasto,
3D render, pixel art, chibi, moe, oversaturated neon, soft airbrush blur.
```

---

## 二、全章节场景列表（共 53 个去重场景 / 覆盖全部 83 幕）

> 用法：将上面的「固定风格提示词」与下表对应场景的「描述词」直接拼接即可。

### 序章 `ch00` · 二十年前的灰雪
| # | 场景 ID | 覆盖幕次 | 场景描述词（中文） | English Scene Descriptor |
|---|---|---|---|---|
| 1 | `ch00_pure_white_altar` | `ch00_prologue_ritual`, `ch00_prologue_fracture` | 东南高原与荒漠交界处的纯白石砌祭坛，深夜；巨大刻纹法阵中央升起撕裂夜空的刺眼冷蓝白源脉光柱，周围石柱林立，空气震荡 | grand pure white stone altar on a highland desert border at midnight, towering icy blue-white leyline light pillar piercing the night sky from a carved magic circle, surrounding marble pillars |
| 2 | `ch00_ash_sea_edge` | `ch00_prologue_parting` | 烬海废墟边缘，深夜；崩毁祭坛外围布满惊恐姿态的灰白石化人像，低矮灰雾贴地蔓延，漫天飘落细碎灰白色石粉雪 | edge of petrified wasteland ruins at midnight, gray-white ash snow falling, scattered petrified stone statues frozen mid-flight, creeping low ash fog over cracked ground |

### 第一章 `ch01` · 银泪河的烽火
| # | 场景 ID | 覆盖幕次 | 场景描述词（中文） | English Scene Descriptor |
|---|---|---|---|---|
| 3 | `ch01_border_watchtower` | `ch01_pre_battle` | 中立国边境封地木石望楼，黎明前冷雾；远处河对岸火光冲天，雾中隐现黑红底色战旗剪影 | medieval border wooden-stone watchtower at pre-dawn mist, distant burning riverbank horizon with faint dark-red war banners emerging through cold fog |
| 4 | `ch01_silver_tear_ford` | `ch01_mid_rally`, `ch01_mid_old_friend` | 银泪河渡口与石桥木栈道，晨雾战火；宽阔冷灰河水，岸边拒马与零星烽烟，远方重骑军阵压境 | misty river crossing ford with stone bridge and wooden gangway at dawn, cold gray water, barricades and thin battle smoke, dark cavalry line silhouette across the river |
| 5 | `ch01_river_bank_ember` | `ch01_post_battle` | 银泪河东岸高坡，战后清晨；桥面承重索断裂、木栈道坠入河中，河岸散落余烬与残破旗帜 | eastern high grassy riverbank after battle, snapped suspension ropes and collapsed wooden bridge span into the river, smoldering embers and torn banners |

### 第二章 `ch02` · 商会的算盘与雇佣兵的枪
| # | 场景 ID | 覆盖幕次 | 场景描述词（中文） | English Scene Descriptor |
|---|---|---|---|---|
| 6 | `ch02_greystone_hall` | `ch02_pre_brothers_rift` | 灰石关驿站石砌议事厅，室内；长桌羊皮卷与黄铜烛台，阴冷石墙与窄高拱窗透入灰白冷光 | dim medieval stone fortress council hall interior, long wooden table with parchment maps and brass candlesticks, cold gray light from narrow gothic windows |
| 7 | `ch02_refugee_stables` | `ch02_pre_hire_allies` | 灰石关外简陋难民马厩，寒风阴天；厚重关闭的灰石关门高墙作背景，泥泞地面与破旧木棚、草料堆 | shabby wooden refugee stables outside a closed gray stone fortress gate, overcast windy sky, muddy ground, hay bales and worn supply carts |
| 8 | `ch02_trade_road_pass` | `ch02_mid_shield_veteran` | 通商古道中段山间隘口，阴昼；两侧陡峭褐岩，狭窄石板路上有战车辙印、烟尘与简易拒马 | narrow medieval mountain trade road pass flanked by steep brown cliffs, rutted stone road, battle dust and overturned wooden carts |
| 9 | `ch02_trade_road_clearing` | `ch02_post_battle` | 商道南侧林间草坡空地，午后微阴；稀疏松柏环绕，几辆避险的篷车停在草坪边缘 | quiet forest clearing beside a southern trade road, overcast afternoon, mossy grass surrounded by sparse pines, weathered covered wagons parked at edge |

### 第三章 `ch03` · 东境来的白色援军
| # | 场景 ID | 覆盖幕次 | 场景描述词（中文） | English Scene Descriptor |
|---|---|---|---|---|
| 10 | `ch03_cangji_foothill` | `ch03_pre_pegasus_join` | 苍脊山麓北侧高坡，清冷白天；远方连绵山脉间隐约可见白金配色军旗与长长行军烟尘 | northern grassy foothill slope beneath rugged mountains, cool daylight, distant white-and-gold army banners and dust trail winding through mountain pass |
| 11 | `ch03_pinewind_square` | `ch03_mid_search_village` | 东境松风村石板广场，白天混乱；低矮木石民居与水井，翻倒的木箱、散落羊皮纸与被撞开的门扉 | chaotic medieval village square with stone well and timber houses, overturned crates, scattered parchment sheets, ajar wooden doors, tense overcast daylight |
| 12 | `ch03_pinewind_gate` | `ch03_mid_young_paladin`, `ch03_post_battle` | 松风村村口官道，黄昏微冷；木栅村牌坊、松林道路延伸向远方山影 | medieval village entrance dirt road lined with wooden palisade and pine trees, cool late afternoon light, mountain silhouette in distance |

### 第四章 `ch04` · 铁笼里的微光
| # | 场景 ID | 覆盖幕次 | 场景描述词（中文） | English Scene Descriptor |
|---|---|---|---|---|
| 13 | `ch04_elf_camp_altar` | `ch04_pre_blood_altar` | 东境幽暗密林深处的精灵奴隶营与「净世祭」血台，深夜；参天古木阴影下燃着暗红火把，石台上矗立青铜罗盘般的诡异定位法器 | dark dense forest clearing slave camp at night, ominous blood-stained stone sacrificial altar topped with a bronze astrolabe arcane device glowing faint cold cyan, flickering torches |
| 14 | `ch04_elf_camp_cages` | `ch04_mid_open_cage` | 奴隶营西侧铁笼区，深夜；排排锈蚀铁笼与粗铁链，泥地反射远处营地暗橙火光 | row of rusted iron prison cages and heavy chains in a dark forest camp at night, muddy ground reflecting distant warm torchlight |
| 15 | `ch04_forest_brook_night` | `ch04_post_unmask` | 东境密林边缘溪畔林地，清冷月夜；银白月光穿透枝叶洒在静谧溪水与苔石上 | serene forest edge beside a shallow brook under cold bright moonlight, silver light filtering through dark leaves onto mossy boulders and rippling water |

### 第五章 `ch05` · 夹缝中的喘息
| # | 场景 ID | 覆盖幕次 | 场景描述词（中文） | English Scene Descriptor |
|---|---|---|---|---|
| 16 | `ch05_eroded_valley_sunset` | `ch05_pre_battle`, `ch05_mid_wolves_clash` | 东境风蚀荒谷与北侧高地，残阳如炭；赤褐岩层与干裂黄土，东西两面地平线同时卷起遮天尘烟 | wind-eroded arid canyon valley under a burning dark-red sunset, layered rust-brown rock cliffs, massive war dust plumes rising from both east and west horizons |
| 17 | `ch05_ruined_post_lantern` | `ch05_mid_blue_lantern` | 荒谷南缘残破驿站，暮色硝烟；半塌石墙与焦黑木梁间，静静悬着一盏散发冷冽淡蓝光晕的魔导提灯 | ruined stone wayside station amid battle smoke at dusk, broken walls and wooden beams, a single delicate pale-blue glowing magical lantern hanging quietly in the foreground |
| 18 | `ch05_riverbank_woods_night` | `ch05_post_battle` | 荒谷外河岸隐蔽林地，深夜；低垂树枝遮掩平静暗河，远方山脊透出隐约微弱的夜空余光 | secluded wooded riverbank at night, overhanging branches framing dark calm water, very faint distant horizon glow |

### 第六章 `ch06` · 河谷要塞与第一片拼图
| # | 场景 ID | 覆盖幕次 | 场景描述词（中文） | English Scene Descriptor |
|---|---|---|---|---|
| 19 | `ch06_fortress_ext_night` | `ch06_pre_battle` | 碎月河谷黑市灰石要塞外，深夜浓雾；灯火通明的厚重堡垒剪影，两侧山梁上点点火把宛如鬼火逼近 | dark foggy valley surrounding a fortified gray-stone fortress at midnight, warm torch windows on the keep, distant lines of enemy torches creeping down flanking ridges |
| 20 | `ch06_fortress_courtyard` | `ch06_mid_thief_defects` | 河谷要塞外城石砌广场，夜；高耸垛墙、火盆与散落商箱，零星交战余烟 | stone-paved outer fortress courtyard at night, crenellated battlements, iron braziers casting warm amber pools, wooden cargo crates and thin smoke |
| 21 | `ch06_fortress_vault` | `ch06_mid_vault_breach` | 河谷要塞内堡密室，阴暗；厚重石拱穹顶、铁栅栏与中央石台，敞开的青铜长匣散发微弱冷蓝源脉微光 | shadowy subterranean fortress stone vault, heavy arched ceiling and iron bars, central pedestal holding an open antique bronze coffer emitting faint cold blue leyline glow |
| 22 | `ch06_fortress_hall` | `ch06_post_battle` | 河谷要塞内堡石砌大厅，夜；粗糙石柱、挂毯与燃着炉火的壁炉，气氛沉重肃穆 | austere medieval fortress interior great hall at night, thick stone pillars, tattered banners, glowing stone hearth casting hard warm-to-cool shadows |

### 第七章 `ch07` · 降将之颈
| # | 场景 ID | 覆盖幕次 | 场景描述词（中文） | English Scene Descriptor |
|---|---|---|---|---|
| 23 | `ch07_fortress_wall_rain` | `ch07_pre_battle` | 碎月河谷要塞城墙，阴雨黎明；冷雨斜织，城外雾中隐现包铁攻城冲车与黑铁狼牙战旗 | wet stone fortress battlements in cold rainy dawn, iron-clad siege ram and dark war banners looming through rain mist below |
| 24 | `ch07_fortress_gate_mud` | `ch07_mid_capture` | 河谷要塞前门碎石坡，阴雨；倾覆燃烧的攻城冲车残骸，泥泞路面与雨雾交织 | muddy gravel slope before a fortress gate in steady rain, overturned smoldering siege ram wreckage, dark puddles and gray mist |
| 25 | `ch07_inner_steps_rain` | `ch07_choice_captive`, `ch07_branch_execute`, `ch07_branch_spare` | 河谷要塞内庭石阶，冷雨积水；潮湿深灰石阶、高耸围墙与暗沉天色，气氛极度压抑 | wet dark-gray stone inner courtyard steps during heavy cold rain, rainwater puddles reflecting bleak overcast sky, looming fortress walls |

### 第八章 `ch08` · 碎月营火
| # | 场景 ID | 覆盖幕次 | 场景描述词（中文） | English Scene Descriptor |
|---|---|---|---|---|
| 26 | `ch08_shattered_moon_camp` | `ch08_campfire_healing` | 碎月湾外围高地营地，月夜；温暖的篝火堆与行军帐篷，云隙间悬着一轮残缺银白碎月 | hillside military camp overlooking a misty bay at night, warm glowing campfire beside canvas tents, a shattered pale crescent moon shining through clouds |
| 27 | `ch08_ruined_wall_moon` | `ch08_moonlight_talk` | 营地东南边缘残破石墙，月夜；断墙外是沉寂原野，东南方天际泛着诡异铅灰薄雾 | crumbling low stone wall at the edge of a hilltop camp under moonlight, quiet plains beyond, distant southeastern horizon shrouded in pale lead-gray ash mist |
| 28 | `ch08_camp_rocky_slope` | `ch08_hilltop_promise` | 营地北侧碎石高坡，月夜；几块巨大棱角岩石剪影矗立于冷月之下，俯瞰山谷微光 | rocky gravel hilltop ridge north of camp under cool moonlight, large angular boulders silhouetted against a starry dark-blue night sky |
| 29 | `ch08_medical_tent_night` | `ch08_priest_recognition` | 伤兵帐篷外夜色暗处，深夜；帆布帐篷透出微弱暖灯，清冷月光斜切阴影地面 | outside a dim canvas medical tent deep at night, faint warm lantern glow through cloth contrasting with sharp cold silver moonlight cutting across dark grass |

### 第九章 `ch09` · 烬海石碑上的名字
| # | 场景 ID | 覆盖幕次 | 场景描述词（中文） | English Scene Descriptor |
|---|---|---|---|---|
| 30 | `ch09_petrified_village` | `ch09_pre_battle` | 东南烬海边缘石化废村，白天灰雾；死寂枯树与灰白石化房屋，铅灰色石粉如雪般飘落 | desolate petrified ruined village at the edge of the ash sea, heavy lead-gray fog, dead stone trees and ash-snow drifting down |
| 31 | `ch09_altar_ruins_stele` | `ch09_mid_truth`, `ch09_post_battle` | 二十年前纯白祭坛遗址中央，灰雪阴天；厚重灰壳崩落露出古老铭文石碑与壁画，周围散布石化祭司遗骸与阵眼石化断剑 | ruined ancient white altar site partially cracked open from gray petrification crust, revealing weathered carved inscription stele, faint murals, petrified priest statues, and a petrified sword hilt embedded in the stone circle |

### 第十章 `ch10` · 暗夜车队
| # | 场景 ID | 覆盖幕次 | 场景描述词（中文） | English Scene Descriptor |
|---|---|---|---|---|
| 32 | `ch10_blackpine_camp` | `ch10_pre_choice` | 苍脊南麓黑松峡谷林营，深夜；高耸暗色松林环绕狭窄山谷，隐蔽营火微亮 | dark pine gorge forest camp at midnight, towering black-green pine silhouettes enclosing a narrow canyon, tiny shielded campfire glow |
| 33 | `ch10_gorge_distant_fire` | `ch10_branch_allow` | 黑松峡谷南侧密林边缘，深夜；界石矗立林口，极远方西南天际升起刺目橘红火光与浓烟 | edge of dark pine forest canyon at night with a weathered stone boundary marker, harsh orange-red glow of a distant burning town lighting the far horizon |
| 34 | `ch10_gorge_road_fire` | `ch10_branch_intercept` | 黑松峡谷中段官道，深夜火海；翻倒燃烧的货车与木箱堵死峡谷石路，火星四溅 | narrow canyon stone road engulfed in burning wooden cargo crates and overturned supply wagons at night, fierce orange flames against cold dark rock cliffs |
| 35 | `ch10_gorge_north_charred` | `ch10_branch_intercept_post` | 黑松峡谷北口焦黑官道，战后深夜；余烬未灭、焦黑木架与弥漫浓烟，寒风卷起灰烬 | charred northern canyon exit road after battle at night, blackened debris, glowing dying embers, drifting ash and cold smoke |

### 第十一章 `ch11` · 吞噬彼此的巨兽
| # | 场景 ID | 覆盖幕次 | 场景描述词（中文） | English Scene Descriptor |
|---|---|---|---|---|
| 36 | `ch11_cangji_main_pass` | `ch11_pre_battle` | 苍脊山脉主隘口高地，阴云血战；两侧陡峭雪岩夹峙开阔山隘，远方黑红与白金两色战旗如潮水对撞、硝烟蔽空 | vast high mountain pass battlefield under heavy storm clouds, jagged rock ridges, smoke plumes and clashing distant banners of black-red and white-gold armies |
| 37 | `ch11_west_ridge_white_beam` | `ch11_branch_route_a_clash`, `ch11_branch_route_a_end` | 苍脊山脉西侧山脊与东崖（A线）；半边山隘被东侧升起的刺目白金光幕吞没，气氛肃杀压抑 | rugged mountain ridge and cliff overlooking a scarred pass, blinding cold white-gold light curtain engulfing the entire eastern horizon |
| 38 | `ch11_east_rift_blood_sunset` | `ch11_branch_route_b_clash`, `ch11_branch_route_b_end` | 苍脊山脉东侧裂谷与西崖（B线）；血色残阳低垂，西侧黑铁尘烟翻涌、圣殿前线残垣燃烧 | deep jagged mountain rift canyon and western cliff under a blood-red sunset, towering dark dust clouds from advancing iron legions, burning ruined white temple pillars below |

### 第十二章 A `ch12a` · 圣裁蔽日
| # | 场景 ID | 覆盖幕次 | 场景描述词（中文） | English Scene Descriptor |
|---|---|---|---|---|
| 39 | `ch12a_east_camp_beam` | `ch12a_pre_battle`, `ch12a_mid_assault` | 东境高地临时营寨与石阶，白昼阴冷；极东天际升起一道刺目银白光柱，化作无数银色光丝垂落北方山麓 | highland temporary military camp with stone terrace steps under bleak overcast sky, a towering brilliant silver-white light pillar rising on the far eastern horizon raining fine silver light threads |
| 40 | `ch12a_east_camp_dusk` | `ch12a_post_battle` | 东境高地营地，黄昏初雪；铅灰天幕压低，寒风挟着初雪拂过破损营帐与旗杆 | windswept highland camp at grim dusk, heavy lead-gray sky, first light snow drifting across tattered tents and banners |
| 41 | `ch12a_cliff_first_snow` | `ch12a_farewell_night` | 营地边缘孤崖，初雪深夜；嶙峋崖石面向幽深暗夜山谷，雪花无声飘落，身后极远处透出微弱营火 | solitary rocky cliff edge beside a camp during a quiet midnight first snowfall, abyssal dark valley below, tiny warm distant camp lights behind |

### 第十二章 B `ch12b` · 铁蹄东向
| # | 场景 ID | 覆盖幕次 | 场景描述词（中文） | English Scene Descriptor |
|---|---|---|---|---|
| 42 | `ch12b_outpost_dust` | `ch12b_pre_battle`, `ch12b_mid_brother` | 东线前哨营地与右翼山道，阴沉白昼；木栅营墙、界碑与蜿蜒山道，远方压来黑压压的骑兵尘烟 | wooden palisade frontline outpost and flanking mountain road under bleak sky, stone boundary marker, ominous dark dust wall of cavalry approaching from distance |
| 43 | `ch12b_command_tent` | `ch12b_post_battle`, `ch13b_pre_battle` | 东线前哨主帐室内，冷雨/清晨；帆布顶棚、木制沙盘桌与地图卷轴，昏暗油灯微明 | dim military command tent interior, rough wooden map table with rolled scrolls and strategy markers, flickering oil lamp, muted light filtering through canvas |
| 44 | `ch12b_rocky_slope_ash_night` | `ch12b_farewell_night` | 营地后方石坡，寒夜灰雪；几乎熄灭的炭火堆散发微弱暗红余光，细密灰白石粉雪无声飘落 | quiet rocky slope behind a camp on a freezing night, dying campfire embers glowing faint dull red, pale ash-snow drifting gently in darkness |

### 第十三章 A `ch13a` · 二十年前的旧账
| # | 场景 ID | 覆盖幕次 | 场景描述词（中文） | English Scene Descriptor |
|---|---|---|---|---|
| 45 | `ch13a_north_camp_dawn` | `ch13a_pre_battle`, `ch13a_mid_trial` | 苍脊北坡行军营地与阵前雪地隘口，黎明；覆盖薄雪的山地坡道，军帐与对峙旗帜在冷冽晨光中分外分明 | snow-dusted northern mountain slope marching camp and narrow pass battlefield at cold dawn, stark light over canvas tents and distant opposing banners |
| 46 | `ch13a_ancient_stele_blizzard` | `ch13a_find_hero` | 苍脊西麓第一纪元古碑废墟，漫天风雪；残破古老石柱与半埋雪中的铭文石碑，风雪呼啸能见度极低 | ancient ruined stone pillars and snow-buried engraved stele during a fierce howling blizzard, near-white wind-driven snow streaks |
| 47 | `ch13a_grove_outer_camp` | `ch13a_post_battle` | 隐匿圣林外围雪坡营地，风雪阴天；幽暗针叶巨木林缘作背景，雪地上支起简陋伤兵帐篷与营火 | snow-covered slope camp bordering a dense dark ancient conifer forest, wounded tents and modest campfire amidst falling snow |

### 第十三章 B `ch13b` · 二十年前的旧账
| # | 场景 ID | 覆盖幕次 | 场景描述词（中文） | English Scene Descriptor |
|---|---|---|---|---|
| 48 | `ch13b_valley_leaflets` | `ch13b_mid_propaganda` | 东线前哨山谷，阴天；阵地木栅与泥地间漫天飘落无数灰白印刷传单，宛如一场诡异的纸雪 | frontline dirt valley trench and palisade under gray sky, thousands of pale printed paper leaflets fluttering down through the air like eerie snow |
| 49 | `ch13b_academy_ruins_ash` | `ch13b_find_hero` | 东南烬海边缘古学院废墟，灰暗白昼；坍塌穹顶、破碎书架石基与刻满源脉符号的残缺石碑，地面覆满灰土 | ruined ancient arcane academy on the edge of petrified wasteland, collapsed stone arches, shattered carved leyline steles buried in gray ash dust |
| 50 | `ch13b_outpost_dusk` | `ch13b_post_battle` | 东线前哨营地，暮色灰雪；沉重铅紫暮云压境，营火微光在飘落的灰雪中摇曳 | battered frontline wooden outpost at grim violet-gray dusk, small campfires flickering through drifting ash-snow |

### 第十四章 A `ch14a` · 圣林挽歌
| # | 场景 ID | 覆盖幕次 | 场景描述词（中文） | English Scene Descriptor |
|---|---|---|---|---|
| 51 | `ch14a_sacred_grove_stele` | `ch14a_pre_battle`, `ch14a_mid_coercion`, `ch14a_mid_sacrifice` | 苍脊北麓精灵隐匿圣林与古树石碑，大雪；遮天古树环绕高台上的苍白巨型石碑，冷蓝/银白源脉微光隐现，坡外隐约可见破碎的水晶定位阵 | hidden ancient elven sacred grove in heavy snowfall, colossal twisted ancient trees framing a pale towering monolith stele on a stone dais, faint cold silver leyline glow |
| 52 | `ch14a_sacred_grove_dust` | `ch14a_post_battle` | 圣林雪地，银尘飘落；定位阵碎裂成片，漫天飘浮如星屑般的银白色水晶尘埃，静谧哀伤 | quiet snow-blanketed sacred grove after battle, shattered crystal array fragments on ground, luminous silver crystal dust drifting softly through cold air |

### 第十四章 B `ch14b` · 黑铁壁垒
| # | 场景 ID | 覆盖幕次 | 场景描述词（中文） | English Scene Descriptor |
|---|---|---|---|---|
| 53 | `ch14b_blackiron_highland` | `ch14b_pre_battle` | 黑铁要塞外围高地，阴云；远方矗立压迫感极强的双层黑铁哥特巨墙、断剑城垛与暗红旌旗 | barren highland overlooking a colossal gothic black-iron fortress, double basalt walls embedded with broken swords, blood-red banners and dark storm clouds |
| 54 | `ch14b_blackiron_gate` | `ch14b_mid_breach`, `ch14b_mid_gate` | 黑铁要塞外城广场与内城门洞，战火；高耸黑铁拱门、半垂的千斤铁闸与烽烟弥漫的石板路 | imposing black-iron fortress inner courtyard and massive iron portcullis archway partially dropped, heavy smoke, sparks and scorched stone pavement |
| 55 | `ch14b_blackiron_north_wall` | `ch14b_post_battle` | 黑铁要塞北门城头，战后；北方整片天幕被灰潮铅云彻底吞没，细密灰白石化尘雪飘落 | top of a black-iron fortress northern battlement looking north, entire horizon swallowed by apocalyptic lead-gray ash clouds, dense ash-snow drifting down |

### 第十五章 A `ch15a` · 白色余烬
| # | 场景 ID | 覆盖幕次 | 场景描述词（中文） | English Scene Descriptor |
|---|---|---|---|---|
| 56 | `ch15a_elsath_ruins` | `ch15a_pre_battle` | 圣城艾尔萨外城废墟，铅白灰雪；残破的象牙白圣殿穹顶与拱门立于灰雪之中 | ruined outer district of an ivory-white gilded cathedral city under lead-white ash sky, broken marble arches and falling white petrification snow |
| 57 | `ch15a_elsath_stairs` | `ch15a_mid_brother_duel` | 圣城艾尔萨汉白玉长阶，灰雪；笔直宏伟的洁白石阶通向圣金大殿正门，石阶上溅有醒目暗红血痕 | grand monumental white marble staircase leading up to gilded cathedral doors, pale ash-snow drifting over stark dark-red bloodstains on white stone steps |
| 58 | `ch15a_elsath_hall_altar` | `ch15a_mid_hierarch`, `ch15a_post_battle_choice` | 圣城艾尔萨白色大殿祭坛，冷光；高耸哥特彩绘玻璃大厅与碎裂的白金祭坛，半空汇聚四道苍白冷蓝的源脉共鸣光晕 | vast ivory-and-gold gothic cathedral great hall interior, shattered high altar beneath stained glass windows, cold pale-blue resonant leyline light converging above the ruins |

### 第十五章 B `ch15b` · 铁都灰雪
| # | 场景 ID | 覆盖幕次 | 场景描述词（中文） | English Scene Descriptor |
|---|---|---|---|---|
| 59 | `ch15b_iron_ash_road` | `ch15b_pre_battle`, `ch15b_mid_emperor`, `ch15b_mid_elf_sacrifice` | 铁都北郊通往世界大树的灰雪古道，白昼灰暗；宽阔荒凉石板古道两旁枯木零落，漫天石化灰雪与远方黑铁城楼剪影 | desolate ancient stone highway north of an iron capital city, dead trees lining the road, thick falling gray-white ash snow, distant dark gothic skyline silhouette |
| 60 | `ch15b_world_tree_roots` | `ch15b_post_battle` | 北方群山之巅 · 世界大树根下；一侧枯朽石化、一侧仍存微弱生机的参天巨树，盘根错节间直冲云霄的冷蓝源脉光柱撕裂铅云 | colossal ancient World Tree summit rooted atop snowy northern peaks, half petrified gray wood and half faintly alive, a brilliant cold blue-white leyline beam shooting straight through storm clouds |

### 尾声 `ch16` · 活下来的人（四结局）
| # | 场景 ID | 覆盖幕次 | 场景描述词（中文） | English Scene Descriptor |
|---|---|---|---|---|
| 61 | `ch16_end1_ash_wasteland` | `ending_1_broken_vein` | 东南烬海边缘灰白废土，寂静黄昏；灰潮停滞后永久石化的龟裂大地，冷暖交界的微弱夕阳 | vast silent petrified gray wasteland at desolate dusk, motionless cracked ash earth, faint amber horizon under lingering cool gray clouds |
| 62 | `ch16_end2_snow_hill_stele` | `ending_2_glimmer_price` | 北方雪地高坡与无名石碑，初春放晴；灰雾尽散，清澈微光洒在积雪山坡上一座孤独石碑上 | serene snowy hillside crest in early spring clearing, pale sunlight breaking through fading clouds onto a solitary nameless weathered stone grave marker |
| 63 | `ch16_end3_river_ford_calm` | `ending_3_fractured_pact` | 银泪河东渡口，战后阴晴不定；河水奔流不息，薄雾笼罩静寂空荡的对岸，和平脆如薄冰 | quiet misty medieval river crossing ford after war, flowing cold gray water, empty far riverbank under thin uncertain daylight clouds |
| 64 | `ch16_end4_new_throne_hall` | `ending_4_lonely_king` | 新王城石砌王座厅，宏伟冰冷；高耸冷灰石柱与空旷石阶尽头的王座，光洁如镜的深色大理石地面映出冷光 | monumental cold stone throne hall interior, towering gray pillars and elevated lonely throne, mirror-like polished dark marble floor reflecting stark pale window light |

---