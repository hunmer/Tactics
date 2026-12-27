## 存档只记录各职业三条分支的深度。技能名与图标按左、中、右顺序排列。
extends RefCounted

const LEVELS := [1, 4, 8, 12, 16]
const BOARDS := {
	"swordsman": {
		title = "剑心星盘", tint = "88d6ff", row = 0, branches = ["连击", "反击", "拔刀"],
		active = ["star_flurry", "star_stance", "star_draw"],
		nodes = [
			["剑心", "每次命中使后续命中 +5，最多 3 层，失手清零。20 级每层 +8。"],
			["二连斩", "对相邻敌人连斩两次，每段造成 60% 伤害。"],
			["连击精通", "二连斩每段威力提高至 75%。"],
			["无双乱舞", "二连斩变为四段，共用一次命中判定。"],
			["架势", "自身防御 +4，持续 2 阶段。"],
			["完美格挡", "架势期间额外获得 3 点防御。"],
			["镜花水月", "架势期间每回合首次反击伤害 +8。"],
			["拔刀斩", "对相邻敌人造成高额物理伤害。"],
			["拔刀精通", "拔刀斩威力 +4。"],
			["一闪绝命", "原地拔刀时有 60% 概率造成双倍伤害。"],
		]},
	"knight": {
		title = "堡垒星盘", tint = "659eff", row = 1, branches = ["守护", "铁壁", "反伤"],
		active = ["star_cover", "star_wall", "star_bash"],
		nodes = [
			["重甲", "物理防御 +2。20 级提升至 +4。"],
			["援护", "相邻友军防御 +5，持续 2 阶段。"],
			["伤害分担", "援护同时提高目标 4 点魔防。"],
			["绝对守护", "援护同步保护自己与目标周围 1 格友军。"],
			["铁壁", "自身防御 +7，持续 3 阶段。"],
			["重甲精通", "常驻防御 +2。"],
			["不动要塞", "铁壁期间魔防 +6 并免受击退。"],
			["盾击", "盾击造成物理伤害并击退 1 格。"],
			["荆棘铠甲", "受近战攻击时，反击附加 4 点伤害。"],
			["钢铁复仇", "反击再附加自身已损生命的 30%，最多 10 点。"],
		]},
	"archer": {
		title = "狩猎星盘", tint = "67d69b", row = 2, branches = ["连射", "陷阱", "追猎"],
		active = ["star_volley", "star_trap", "star_mark"],
		nodes = [
			["猎物标记", "连续攻击上次命中的目标时伤害 +3。20 级提升至 +5。"],
			["二连射", "射出两箭，每箭造成 60% 伤害。"],
			["快速搭箭", "二连射冷却减少 1 回合。"],
			["箭雨", "二连射同时攻击目标周围 1 格的敌人。"],
			["捕兽夹", "对敌人施放捕兽夹，造成伤害并令其下次行动无法移动。"],
			["陷阱精通", "捕兽夹额外造成 2 回合流血，每回合 3 点。"],
			["狩猎场", "捕兽夹同时困住周围 1 格敌人。"],
			["猎人印记", "目标防御 −4，持续 4 阶段，并立即设为猎物。"],
			["弱点追踪", "攻击带有印记的目标时命中 +20。"],
			["致命追猎", "攻击带有印记的目标时伤害 +7。"],
		]},
	"mage": {
		title = "元素星盘", tint = "b49aff", row = 3, branches = ["火焰", "冰霜", "雷电"],
		active = ["star_fire", "star_ice", "star_bolt"],
		nodes = [
			["元素共鸣", "切换火、冰、雷元素施法时伤害 +3。20 级提升至 +5。"],
			["火球术", "施放强化火球，造成火焰伤害。"],
			["灼烧", "火球附加 2 回合灼烧，每回合 4 点。"],
			["烈焰爆破", "火球同时波及目标周围 1 格敌人。"],
			["冰锥术", "冰锥命中后使目标速度 −3，持续 3 阶段。"],
			["寒气侵蚀", "冰锥额外降低目标 4 点魔防，持续 3 阶段。"],
			["极寒冰牢", "冰锥冻结目标 1 回合。"],
			["雷击术", "落雷打击单个敌人。"],
			["电弧传导", "雷击传至相邻 1 名敌人。"],
			["连锁闪电", "雷击可连续跳跃 3 次，不重复命中。"],
		]},
	"priest": {
		title = "祈愿星盘", tint = "9df6d6", row = 4, branches = ["治疗", "净化", "祝福"],
		active = ["star_heal", "star_cleanse", "star_wind"],
		nodes = [
			["慈悲", "治疗半血及以下友军时额外回复 5 点。20 级提升至 9 点。"],
			["治疗术", "为单个友军恢复生命，射程 3 格。"],
			["治疗精通", "治疗术额外恢复 6 点生命。"],
			["生命之泉", "治疗术附加 2 回合再生，每回合回复 5 点。"],
			["净化术", "清除友军负面状态，魔防 +2，持续 2 阶段。"],
			["异常抵抗", "净化后的 2 阶段内免疫新施加的异常状态。"],
			["纯净圣光", "净化同时作用于目标周围 1 格友军。"],
			["疾风", "友军速度 +5，持续 3 阶段。"],
			["祝福延长", "疾风延长至 5 阶段。"],
			["神圣祝福", "疾风同时提升 4 点力量与魔力。"],
		]},
	"swordmaster": {
		title = "剑极星盘", tint = "ffdf98", row = 5, branches = ["流水", "无影", "归一"],
		active = ["star_crescent", "star_blink", "star_focus"],
		nodes = [
			["剑意", "每次攻击命中积蓄 1 层剑意，最多 3 层。20 级上限 5 层。"],
			["三日月斩", "三段攻击，每段造成 45% 伤害。"],
			["剑意奔流", "三日月斩每段提升至 55%。"],
			["千刃归流", "三日月斩增加至五段。"],
			["瞬步", "自身速度 +5，持续 2 阶段。"],
			["残影", "瞬步期间防御 +4。"],
			["无影剑域", "瞬步期间反击伤害 +8。"],
			["凝神斩", "消耗全部剑意，每层额外增加 3 威力。"],
			["蓄势", "凝神斩每层剑意改为增加 5 威力。"],
			["万剑归一", "消耗至少 3 层时无视防御。"],
		]},
	"berserker": {
		title = "狂怒星盘", tint = "ff635b", row = 6, branches = ["嗜血", "狂暴", "破甲"],
		active = ["star_leech", "star_fury", "star_break"],
		nodes = [
			["狂血", "每损失 20% 生命，伤害 +2。20 级每档 +3。"],
			["嗜血斩", "恢复实际伤害的 35%。"],
			["鲜血渴望", "嗜血斩吸血提升至 60%。"],
			["浴血重生", "嗜血斩吸血提升至 100%。"],
			["狂化", "自身力量 +6、防御 −3，持续 3 阶段。"],
			["负伤激怒", "半血及以下狂化额外获得 5 点力量。"],
			["不灭狂怒", "狂化期间获得一次致死保护，保留 1 HP。"],
			["碎甲击", "命中后降低目标 4 点防御，持续 3 阶段。"],
			["重斧精通", "碎甲击无视一半防御。"],
			["粉碎一击", "碎甲击无视全部防御。"],
		]},
	"warlord": {
		title = "战神星盘", tint = "ff954c", row = 7, branches = ["横扫", "破阵", "统领"],
		active = ["star_sweep", "star_quake", "star_roar"],
		nodes = [
			["战威", "击杀敌人时激励相邻友军，力量 +3，持续 3 阶段。20 级扩大到 2 格。"],
			["旋风斩", "横扫目标及其相邻敌人。"],
			["重斧回旋", "旋风斩威力 +4。"],
			["战斧风暴", "旋风斩范围扩大至目标周围 2 格。"],
			["裂地击", "重击敌人并击退 1 格。"],
			["阵线瓦解", "裂地击额外降低 4 点防御，持续 3 阶段。"],
			["大地崩裂", "裂地击同时波及相邻敌人。"],
			["战吼", "自身与相邻友军力量 +4，持续 3 阶段。"],
			["鼓舞士气", "战吼额外提高 3 点技巧。"],
			["王者号令", "战吼范围扩至 2 格，并额外提高 4 点速度。"],
		]},
	"assassin": {
		title = "暗影星盘", tint = "c38afa", row = 8, branches = ["背刺", "毒刃", "潜行"],
		active = ["star_stab", "star_venom", "star_hide"],
		nodes = [
			["暗杀", "目标没有相邻同伴时，伤害 +4。20 级提升至 +7。"],
			["背刺", "从背后出手时威力 +6。"],
			["弱点洞察", "背刺无视一半防御。"],
			["死神收割", "背刺对半血及以下目标威力 +12。"],
			["淬毒", "附加 2 回合中毒，每回合 3 点。"],
			["毒素蔓延", "淬毒同时波及相邻敌人。"],
			["致命剧毒", "毒伤增至每回合 6 点，持续 3 回合。"],
			["隐匿", "自身速度 +8，持续 2 阶段。"],
			["无声步伐", "隐匿期间受到攻击的命中率额外降低 20 点。"],
			["影遁", "隐匿持续 4 阶段，期间反击伤害 +6。"],
		]},
	"soldier": {
		title = "军阵星盘", tint = "accbe3", row = 9, branches = ["枪阵", "协同", "坚守"],
		active = ["star_brace", "star_team", "star_hold"],
		nodes = [
			["列阵", "与友军相邻时受到的攻击伤害 −2。20 级减伤 4 点。"],
			["拒马枪", "对骑兵威力 +6。"],
			["长枪列阵", "拒马枪命中后降低 4 点速度，持续 3 阶段。"],
			["钢铁枪林", "拒马枪额外攻击目标正后方两格内的敌人。"],
			["协同突刺", "与友军相邻时威力 +5。"],
			["夹击训练", "目标相邻另有我方单位时威力再 +5。"],
			["合击战阵", "协同突刺改为两段，每段造成 75% 伤害。"],
			["固守", "防御 +5，持续 3 阶段。"],
			["阵地防御", "固守期间反击伤害 +4。"],
			["寸土不让", "固守期间免疫击退且魔防 +5。"],
		]},
	"recruitKnight": {
		title = "骑术星盘", tint = "62e4bc", row = 10, branches = ["突击", "游击", "成长"],
		active = ["star_ride", "star_retreat", "star_train"],
		nodes = [
			["骑术", "本回合离开起点至少 3 格时命中 +15。20 级额外增加 4 点伤害。"],
			["骑乘斩", "移动至少 3 格时威力 +4。"],
			["冲击强化", "骑乘斩威力 +4。"],
			["疾驰突袭", "移动至少 3 格时骑乘斩再追加一段，两段各 80%。"],
			["快速撤退", "返回本回合起点的空格，速度 +4，持续 3 阶段。"],
			["灵活骑术", "撤退后防御 +4。"],
			["来去如风", "撤退后获得 2 阶段的异常抵抗，并清除负面状态。"],
			["集中训练", "技巧 +4，持续 3 阶段。"],
			["武器研习", "集中训练额外获得 1 点当前武器熟练度。"],
			["骑士觉醒", "集中训练额外获得 3 点熟练度与 5 点力量。"],
		]},
	"lancer": {
		title = "贯穿星盘", tint = "6bc8ff", row = 11, branches = ["冲锋", "贯穿", "突围"],
		active = ["star_charge", "star_pierce", "star_rush"],
		nodes = [
			["冲势", "与回合起点同排或同列，每离开 1 格伤害 +1，最多 +4。20 级上限 +7。"],
			["冲锋", "直线位移至少 3 格时威力 +6。"],
			["蓄力冲刺", "冲锋威力 +4。"],
			["雷霆冲锋", "直线位移至少 3 格时命中附加 1 回合眩晕。"],
			["穿刺枪", "贯穿目标并命中其正后方 1 格敌人。"],
			["贯甲", "穿刺枪无视一半防御。"],
			["一线贯穿", "穿刺枪延伸至目标正后方 3 格。"],
			["突进", "击退目标 1 格。"],
			["马术精通", "突进击退距离提升至 2 格。"],
			["千军突围", "突进同时击退目标相邻的敌人。"],
		]},
	"paladin": {
		title = "圣盾星盘", tint = "ffe5a3", row = 12, branches = ["圣击", "庇护", "远征"],
		active = ["star_smite", "star_oath", "star_march"],
		nodes = [
			["骑士誓约", "相邻友军受到的攻击伤害 −2。20 级减伤 4 点，同类取最高。"],
			["圣光突刺", "长枪突刺，造成物理伤害。"],
			["净化之刃", "圣光突刺后清除自身负面状态。"],
			["裁决之枪", "圣光突刺对带负面状态的敌人威力 +12。"],
			["守护誓言", "友军防御 +6，持续 3 阶段。"],
			["神圣护甲", "守护誓言额外提高 6 点魔防。"],
			["圣盾领域", "守护誓言同时覆盖目标相邻友军。"],
			["号令前进", "自身及相邻友军速度 +4，持续 3 阶段。"],
			["骑兵协同", "受号令的骑兵力量 +5。"],
			["荣耀远征", "号令扩至 2 格，全员防御 +4。"],
		]},
	"pegasusKnight": {
		title = "苍穹星盘", tint = "9ce8ff", row = 13, branches = ["俯冲", "救援", "制空"],
		active = ["star_dive", "star_rescue", "star_gust"],
		nodes = [
			["俯冲", "起点与落点连线跨越水域或障碍时伤害 +5。20 级提升至 +8。"],
			["高空突刺", "移动至少 3 格时威力 +5。"],
			["俯冲加速", "高空突刺命中 +20，威力 +3。"],
			["流星坠击", "高空突刺同时波及相邻敌人。"],
			["空中救援", "将友军拉至身边可站立的空格，防御 +4，持续 3 阶段。"],
			["紧急转移", "救援同时净化目标。"],
			["天翼庇护", "救援目标获得一次致死保护，持续 3 阶段。"],
			["风压", "攻击 1 至 2 格敌人并击退 1 格。"],
			["空战精通", "风压对飞行单位威力 +10。"],
			["苍穹霸主", "风压同时波及相邻敌人。"],
		]},
	"sniper": {
		title = "鹰眼星盘", tint = "ffba55", row = 14, branches = ["狙击", "穿透", "警戒"],
		active = ["star_snipe", "star_sunder", "star_watch"],
		nodes = [
			["精准瞄准", "未移动时命中 +15。20 级原地攻击额外增加 4 点伤害。"],
			["精准射击", "狙击 2 至 4 格的敌人。"],
			["超远瞄准", "精准射击射程上限 +1。"],
			["天际狙杀", "精准射击对 4 格及以上目标威力 +12。"],
			["穿甲箭", "无视一半防御。"],
			["破甲箭头", "穿甲箭命中后降低目标 5 点防御，持续 3 阶段。"],
			["贯星箭", "穿甲箭贯穿目标后方直线 3 格，斜射沿主轴延伸。"],
			["警戒射击", "射伤敌人，封锁目标下次行动的移动。"],
			["先发制人", "警戒射击命中 +20，威力 +3。"],
			["绝对封锁", "警戒射击同时封锁目标相邻敌人。"],
		]},
	"archmage": {
		title = "奥术星盘", tint = "b58aff", row = 15, branches = ["毁灭", "领域", "奥术"],
		active = ["star_meteor", "star_blizzard", "star_missile"],
		nodes = [
			["魔力编织", "每次施法叠加一层魔力，每层使后续法术伤害 +2，最多 3 层。20 级上限 5 层。"],
			["陨火术", "火焰轰击目标及相邻敌人。"],
			["魔力过载", "陨火术威力 +6。"],
			["陨星火雨", "陨火术范围扩至 2 格。"],
			["暴风雪", "冰雪覆盖目标及相邻敌人。"],
			["领域扩张", "暴风雪范围扩至 2 格。"],
			["永冻领域", "暴风雪附加 1 回合冻结。"],
			["奥术飞弹", "对敌人造成魔法伤害。"],
			["魔力节约", "奥术飞弹消耗减少 3 MP。"],
			["双重施法", "奥术飞弹攻击两次，每段 85% 伤害。"],
		]},
	"bishop": {
		title = "圣裁星盘", tint = "e5b46e", row = 16, branches = ["审判", "封印", "赎罪"],
		active = ["star_light", "star_seal", "star_drain"],
		nodes = [
			["圣印", "攻击命中附加圣印，降低 2 点魔防，持续 4 阶段。20 级降低 4 点。"],
			["圣光弹", "发射圣光，对单体造成魔法伤害。"],
			["圣印引爆", "圣光弹命中带圣印的目标时威力 +8。"],
			["神圣裁决", "圣光弹覆盖目标及相邻敌人。"],
			["虚弱术", "目标防御 −5，持续 4 阶段。"],
			["魔力封锁", "虚弱术附加 1 回合沉默。"],
			["沉默领域", "虚弱术覆盖目标及相邻敌人。"],
			["光辉汲取", "恢复实际伤害的 40%。"],
			["生命回馈", "光辉汲取吸血提升至 80%。"],
			["赎罪之光", "光辉汲取同时使施法者相邻友军再生 2 回合，每回合 5 点。"],
		]},
	"highPriest": {
		title = "圣典星盘", tint = "fff2b6", row = 17, branches = ["群疗", "结界", "救赎"],
		active = ["star_mass", "star_barrier", "star_prayer"],
		nodes = [
			["祷告", "每次治疗积累一层祷告，后续治疗每层多回复 3 点，最多 3 层。20 级上限 5 层。"],
			["群体治疗", "治疗目标和相邻受伤友军。"],
			["治愈回响", "群体治疗额外恢复 6 点。"],
			["圣光降临", "群体治疗范围扩大至 2 格。"],
			["圣光屏障", "使目标魔防 +6，持续 3 阶段。"],
			["结界强化", "屏障同时提高 6 点防御。"],
			["神圣庇护所", "屏障同时覆盖目标相邻友军。"],
			["生命祷告", "目标防御 +3，持续 3 阶段，并再生 2 回合，每回合 5 点。"],
			["濒死守护", "生命祷告的再生提升至每回合 9 点。"],
			["最后的祈愿", "生命祷告附加一次致死保护，持续 3 阶段，不复活阵亡者。"],
		]},
}

# 与档案技能分开登记，避免自动授予。已学同名基础技能在星盘生效期间由强化版代替。
const UPGRADES := {"guard":"star_wall", "shield_bash":"star_bash", "fireball":"star_fire", "heal":"star_heal", "haste":"star_wind",
	"blood_cleave":"star_leech", "whirlwind_slash":"star_sweep", "piercing_arrow":"star_sunder",
	"blizzard":"star_blizzard", "weaken":"star_seal", "mass_heal":"star_mass"}
const ACTIONS := {
	"star_flurry": {power=3, effectId="fx_star_flurry"},
	"star_stance": {type="buff", targetType="self", range=[0,0], stat="def", buffValue=4, buffTurns=2, effectId="fx_star_stance"},
	"star_draw": {power=9, cooldown=2, effectId="fx_star_draw"},
	"star_cover": {type="buff", targetType="ally", stat="def", buffValue=5, buffTurns=2, effectId="fx_star_cover"},
	"star_wall": {type="buff", targetType="self", range=[0,0], stat="def", buffValue=7, buffTurns=3, cooldown=3, effectId="fx_star_wall"},
	"star_bash": {power=7, effectId="fx_star_bash", onHit={knockback=1}},
	"star_volley": {range=[2,3], power=4, cooldown=2, effectId="fx_star_volley"},
	"star_trap": {range=[2,3], power=3, cooldown=2, effectId="fx_star_trap"},
	"star_mark": {type="debuff", range=[2,4], stat="def", buffValue=-4, buffTurns=4, mpCost=2, effectId="fx_star_mark"},
	"star_fire": {element="fire", range=[1,3], power=13, mpCost=6, effectId="fx_star_fire"},
	"star_ice": {element="ice", range=[1,3], power=7, mpCost=6, effectId="fx_star_ice"},
	"star_bolt": {element="lightning", range=[1,3], power=9, mpCost=8, effectId="fx_star_bolt"},
	"star_heal": {type="heal", targetType="ally", element="holy", range=[1,3], power=16, mpCost=5, cooldown=0, effectId="fx_star_heal"},
	"star_cleanse": {type="buff", targetType="ally", element="holy", range=[1,3], stat="res", buffValue=2, buffTurns=2, effectId="fx_star_cleanse"},
	"star_wind": {type="buff", targetType="ally", element="wind", range=[1,3], stat="spd", buffValue=5, buffTurns=3, effectId="fx_star_wind"},
	"star_crescent": {power=2, effectId="fx_star_crescent", range=[1,1], mpCost=4, cooldown=2, element="physical"},
	"star_blink": {type="buff", targetType="self", range=[0,0], stat="spd", buffValue=5, buffTurns=2, mpCost=4, cooldown=3, effectId="fx_star_blink"},
	"star_focus": {power=7, effectId="fx_star_focus", range=[1,1], mpCost=4, cooldown=2, element="physical"},
	"star_leech": {power=6, effectId="fx_star_leech", range=[1,1], mpCost=4, cooldown=2, element="physical", onHit={drainPercent=35}},
	"star_fury": {type="buff", targetType="self", range=[0,0], stat="str", buffValue=6, buffTurns=3, mpCost=4, cooldown=3, effectId="fx_star_fury"},
	"star_break": {power=7, effectId="fx_star_break", range=[1,1], mpCost=4, cooldown=2, element="physical"},
	"star_sweep": {power=5, effectId="fx_star_sweep", range=[1,1], mpCost=4, cooldown=2, element="physical"},
	"star_quake": {power=8, effectId="fx_star_quake", range=[1,1], mpCost=4, cooldown=2, element="physical", onHit={knockback=1}},
	"star_roar": {type="buff", targetType="self", range=[0,0], stat="str", buffValue=4, buffTurns=3, mpCost=4, cooldown=3, effectId="fx_star_roar"},
	"star_stab": {power=6, effectId="fx_star_stab", range=[1,1], mpCost=4, cooldown=2, element="physical"},
	"star_venom": {power=4, effectId="fx_star_venom", range=[1,1], mpCost=4, cooldown=2, element="physical", condition={kind="poison", turns=2, amount=3}},
	"star_hide": {type="buff", targetType="self", range=[0,0], stat="spd", buffValue=8, buffTurns=2, mpCost=4, cooldown=3, effectId="fx_star_hide"},
	"star_brace": {power=6, effectId="fx_star_brace", range=[1,2], mpCost=4, cooldown=2, element="physical"},
	"star_team": {power=6, effectId="fx_star_team", range=[1,1], mpCost=4, cooldown=2, element="physical"},
	"star_hold": {type="buff", targetType="self", range=[0,0], stat="def", buffValue=5, buffTurns=3, mpCost=4, cooldown=3, effectId="fx_star_hold"},
	"star_ride": {power=6, effectId="fx_star_ride", range=[1,1], mpCost=4, cooldown=2, element="physical"},
	"star_retreat": {type="buff", targetType="self", range=[0,0], stat="spd", buffValue=4, buffTurns=3, mpCost=4, cooldown=3, effectId="fx_star_retreat"},
	"star_train": {type="buff", targetType="self", range=[0,0], stat="skl", buffValue=4, buffTurns=3, mpCost=4, cooldown=3, effectId="fx_star_train"},
	"star_charge": {power=6, effectId="fx_star_charge", range=[1,1], mpCost=4, cooldown=2, element="physical"},
	"star_pierce": {power=6, effectId="fx_star_pierce", range=[1,1], mpCost=4, cooldown=2, element="physical"},
	"star_rush": {power=7, effectId="fx_star_rush", range=[1,1], mpCost=4, cooldown=2, element="physical", onHit={knockback=1}},
	"star_smite": {power=8, effectId="fx_star_smite", range=[1,2], mpCost=4, cooldown=2, element="physical"},
	"star_oath": {type="buff", targetType="ally", range=[1,2], stat="def", buffValue=6, buffTurns=3, mpCost=4, cooldown=3, effectId="fx_star_oath"},
	"star_march": {type="buff", targetType="self", range=[0,0], stat="spd", buffValue=4, buffTurns=3, mpCost=4, cooldown=3, effectId="fx_star_march"},
	"star_dive": {power=7, effectId="fx_star_dive", range=[1,1], mpCost=4, cooldown=2, element="physical"},
	"star_rescue": {type="buff", targetType="ally", range=[1,4], stat="def", buffValue=4, buffTurns=3, mpCost=4, cooldown=3, effectId="fx_star_rescue"},
	"star_gust": {power=6, effectId="fx_star_gust", range=[1,2], mpCost=4, cooldown=2, element="physical", onHit={knockback=1}},
	"star_snipe": {power=8, effectId="fx_star_snipe", range=[2,4], mpCost=4, cooldown=2, element="physical"},
	"star_sunder": {power=6, effectId="fx_star_sunder", range=[2,3], mpCost=4, cooldown=2, element="physical"},
	"star_watch": {power=5, effectId="fx_star_watch", range=[2,4], mpCost=4, cooldown=2, element="physical"},
	"star_meteor": {power=11, effectId="fx_star_meteor", range=[1,3], mpCost=12, cooldown=2, element="fire"},
	"star_blizzard": {power=8, effectId="fx_star_blizzard", range=[1,3], mpCost=10, cooldown=2, element="ice"},
	"star_missile": {power=9, effectId="fx_star_missile", range=[1,3], mpCost=7, cooldown=1, element="dark"},
	"star_light": {power=9, effectId="fx_star_light", range=[1,3], mpCost=6, cooldown=2, element="holy"},
	"star_seal": {type="debuff", stat="def", buffValue=-5, buffTurns=4, element="dark", range=[1,3], cooldown=2, effectId="fx_star_seal"},
	"star_drain": {power=7, effectId="fx_star_drain", range=[1,3], mpCost=6, cooldown=2, element="holy", onHit={drainPercent=40}},
	"star_mass": {type="heal", targetType="ally", element="holy", power=12, range=[1,3], mpCost=9, cooldown=2, effectId="fx_star_mass"},
	"star_barrier": {type="buff", targetType="ally", range=[1,3], stat="res", buffValue=6, buffTurns=3, mpCost=4, cooldown=3, element="holy", effectId="fx_star_barrier"},
	"star_prayer": {type="buff", targetType="ally", range=[1,3], stat="def", buffValue=3, buffTurns=3, mpCost=4, cooldown=3, element="holy", effectId="fx_star_prayer"},
}

static func board(unit: Dictionary) -> Dictionary:
	return BOARDS.get(unit.get("classId", ""), {})


static func budget(unit: Dictionary) -> int:
	var count := 0
	for level in LEVELS:
		if int(unit.get("level", 1)) >= level:
			count += 1
	return count


static func depths(unit: Dictionary) -> Array:
	return unit.get("starBuilds", {}).get(unit.get("classId", ""), [0,0,0])


static func points(unit: Dictionary) -> int:
	var d := depths(unit)
	return budget(unit) - int(d[0]) - int(d[1]) - int(d[2])


static func valid(unit: Dictionary) -> bool:
	var builds: Variant = unit.get("starBuilds", {})
	if builds is not Dictionary:
		return false
	for job in builds:
		var d: Variant = builds[job]
		if not BOARDS.has(job) or d is not Array or d.size() != 3:
			return false
		var used := 0
		for n in d:
			if n is not int or n < 0 or n > 3:
				return false
			used += n
		if used > budget(unit):
			return false
	return true


static func node_id(b: Dictionary, branch: int, tier: int) -> String:
	return "%s_%d" % [b.active[branch], tier]


static func edit(unit: Dictionary, node: String, reset: bool) -> Dictionary:
	var b := board(unit)
	if b.is_empty() or not valid(unit):
		return {ok=false, error="该职业暂未开放星盘"}
	var d := [0,0,0]
	if not reset:
		d = depths(unit).duplicate()
		var found := false
		for i in 3:
			if d[i] < 3 and node == node_id(b, i, d[i]+1):
				d[i] += 1
				found = true
				break
		if not found or points(unit) <= 0:
			return {ok=false, error="请先点亮前置节点，并确认星点充足"}
	if not unit.has("starBuilds"):
		unit.starBuilds = {}
	unit.starBuilds[String(unit.classId)] = d
	sync(unit)
	return {ok=true}


static func sync(unit: Dictionary) -> void:
	var b := board(unit)
	if not b.is_empty() and not unit.has("starBuilds"):
		unit.starBuilds = {}
	if not unit.has("starBuilds"):
		return
	var skills: Array = unit.get("skills", []).filter(func(id): return not ACTIONS.has(id))
	if not b.is_empty():
		for i in 3:
			if depths(unit)[i] > 0:
				skills.append(StringName(b.active[i]))
	unit.skills = skills


static func action(id: StringName) -> Dictionary:
	for b: Dictionary in BOARDS.values():
		var i: int = b.active.find(String(id))
		if i >= 0:
			var node: Array = b.nodes[1+i*3]
			var data := {id=id, name=node[0], desc=node[1], type="damage", element="physical",
				range=[1,1], targetType="enemy", mpCost=4, cooldown=1, power=0}
			data.merge(ACTIONS[id], true)
			return data
	return {}


static func learned(unit: Dictionary, id: StringName) -> bool:
	var b := board(unit)
	if b.is_empty():
		return false
	var branch: int = b.active.find(String(id))
	return branch >= 0 and depths(unit)[branch] > 0


static func replaced(unit: Dictionary, id: StringName) -> bool:
	return UPGRADES.has(id) and learned(unit, UPGRADES[id])


static func icon(b: Dictionary, index: int) -> Texture2D:
	var texture := AtlasTexture.new()
	texture.atlas = load("res://assets/ui/skill_stars.png")
	texture.filter_clip = true
	texture.region = Rect2(index*128, int(b.row)*128, 128, 128)
	return texture
