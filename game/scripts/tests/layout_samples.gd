## 单个布局缺少宿主时，提供与界面匹配的展示数据。
extends RefCounted

const Ui := preload("res://ui/srpg/srpg_ui.gd")
const Assets := preload("res://ui/srpg/srpg_assets.gd")
const PARTY := ["洛伊德　剑士　Lv. 5", "莉娅　司祭　Lv. 4", "杰克　弓手　Lv. 3"]
const ITEMS := ["生命药剂　× 3", "铁剑　耐久 32 / 40", "解毒草　× 2"]
var _sheet := BattleUiUnitDetail.new()


func _rows(host: Node, entries: Array, buttons := false) -> void:
	for entry: String in entries:
		var row: Control = Ui.button(entry) if buttons else Ui.label(entry)
		host.add_child(row)


func populate(id: String, layout: Node) -> void:
	match id:
		"action_slot":
			layout.set_skill(SkillIcons.get_texture(&"11"), 6, 2)
		"battle_actions":
			_rows(layout.get_node("%BattleMenuList"), ["攻击", "战技", "物品", "待机"], true)
		"battle_menu":
			_rows(layout.get_node("%BattleMenuList"), ["结束回合", "查看战况", "战斗设置", "返回战场"], true)
		"battle_picker":
			_rows(layout.get_node("%BattleMenuList"), ["帝国枪兵　HP 18 / 24", "帝国斧兵　HP 22 / 28"], true)
		"battle_objectives":
			layout.get_node("%VictoryCondition").text = "占领北侧关隘"
			layout.get_node("%DefeatCondition").text = "洛伊德阵亡或超过 12 回合"
		"battle_preferences":
			_rows(layout.get_node("Body/Scroll/List"), ["优先保护队长", "允许使用药剂", "保留最后一次武器耐久"], true)
		"battle_preview":
			_rows(layout.get_node("%BattlePreviewCard").get_content_slot(), ["洛伊德　对　帝国枪兵", "伤害  9　　命中  92%　　必杀  12%", "预计生命　22 → 13"])
		"battle_intel", "battle_sidebar":
			layout.get_node("%BattleHudObjective").text = "占领北侧关隘"
			layout.get_node("%BattleInfoText").text = "洛伊德　剑士 Lv. 5\n林地　防御 +1　回避 +15"
			if id == "battle_intel":
				layout.get_node("%BattleIntelPanel").show()
				layout.get_node("%IntelMenu").hide()
		"battle_skill":
			layout.get_node("%SkillDescription").text = "火球术　　消耗 6 MP\n\n对 1 至 2 格内的一名敌人造成火焰伤害。\n冷却 2 回合。"
		"battle_story_stage":
			var stage := preload("res://ui/layouts/story_background.tscn").instantiate()
			layout.get_node("World").add_child(stage)
			populate("story_background", stage)
			var actor := preload("res://ui/layouts/critical_portrait.tscn").instantiate()
			layout.get_node("World").add_child(actor)
			populate("critical_portrait", actor)
		"battle_toast":
			layout.text = "第 3 回合 · 北门出现援军"
		"battle_trade":
			for person: String in ["洛伊德", "莉娅"]:
				var column := Ui.vbox(8)
				column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				layout.get_node("%Columns").add_child(column)
				column.add_child(Ui.label(person))
				_rows(column, ITEMS if person == "洛伊德" else ["法力药剂　× 2", "治疗杖　耐久 12 / 20"], true)
		"boss_card":
			layout.get_node("%Title").text = "灰石关守将"
			layout.get_node("%Name").text = "铁壁 · 赫尔曼"
			layout.get_node("%Health").text = "HP  86 / 120"
		"campaign_equipment":
			layout.get_node("%EquipSummary").text = "洛伊德　剑士 Lv. 5"
			_rows(layout.get_node("%EquipContent"), ["武器　铁剑", "防具　皮甲", "饰品　琥珀护符"], true)
		"campaign_hub":
			layout.get_node("%ProfileTitle").text = "北境远征"
			layout.get_node("%GoldLabel").text = "难度 普通 · 金币 1250"
			layout.get_node("%GoldValue").text = "1,250 G"
			layout.get_node("%ProgressLabel").text = "已通关 2 / 6"
			layout.get_node("%ProgressFill").value = 33
			_rows(layout.get_node("%RosterList"), PARTY, true)
			_rows(layout.get_node("%InventoryList"), ITEMS)
		"campaign_levels":
			_rows(layout.get_node("%LevelGrid"), ["01　松溪行营 · 已通关", "02　灰石关 · 可出征", "03　黑松峡谷 · 未解锁"], true)
		"campaign_save_select":
			_rows(layout.get_node("%SaveList"), ["北境远征　灰石关　普通", "河谷巡逻　松溪行营　困难"], true)
		"campaign_shop":
			layout.get_node("%GoldLabel").text = "金币 1250"
			_rows(layout.get_node("%ShopList"), ["生命药剂　50 G", "法力药剂　80 G", "铁剑　240 G"], true)
		"command_tag":
			layout.caption = "确认编队"
		"critical_portrait":
			layout.get_node("Card/Fit/Bust").texture = Assets.portrait("elwin", true)
			layout.show()
			layout._place(1.0)
		"forecast":
			layout.get_node("%ForecastPortraitLeft").texture = Assets.portrait("elwin", true)
			layout.get_node("%ForecastPortraitRight").texture = Assets.portrait("enemy_lancer", true)
			layout.get_node("%LeftEmblem").texture = Assets.nation_emblem("neutral")
			layout.get_node("%RightEmblem").texture = Assets.nation_emblem("empire")
			layout.get_node("%Weapon_attacker").text = "铁剑"
			layout.get_node("%Weapon_defender").text = "铁枪"
			layout.get_node("%ForecastHpLeft").set_values(24, 21, 30, "left", Color.SKY_BLUE)
			layout.get_node("%ForecastHpRight").set_values(22, 13, 24, "right", Color.INDIAN_RED)
		"fps":
			layout.text = "60 FPS"
		"frame", "pixel_panel":
			if id == "pixel_panel":
				layout.title = "行军补给"
				layout.icon = Assets.ui_texture("icon_potion.png")
			_rows(layout.get_content_slot(), ITEMS)
		"game_ui_sample":
			layout.setup("任务目标", "icon_flags.png", Ui.objective("占领据点", 1, 3), Vector2(320, 120))
		"immersive_hud":
			layout.show()
			layout.get_node("SkillBanner").show()
			layout.get_node("%WeaponIcon").texture = SkillIcons.get_texture(&"11")
			layout.get_node("%SkillName").text = "火球术"
			layout._slide_card(1.0)
		"level_up":
			BattleLevelUpPresentation.bind_layout(layout, {
				name = "莉娅", classId = &"priest", stats = {hp = 20, mp = 12, str = 4, mag = 10,
					skl = 6, spd = 8, luk = 5, def = 4, res = 9}},
				[{level = 4, gains = {hp = {from = 19, to = 20}, mag = {from = 9, to = 10}, luk = {from = 4, to = 5}}}])
			layout.get_node("%LevelPortrait").texture = Assets.portrait("liya", true)
		"lily_meter":
			layout.value = 72
		"ornament_meter":
			layout.get_node("Bar").value = 72
		"lily_meter_sample", "ornament_meter_sample":
			layout.get_node("HP/Bar").value = 72
			layout.get_node("MP/Bar").value = 40
		"modal":
			layout.get_node("%ModalTitle").text = "◆   购买确认"
			layout.get_node("%ModalMessage").text = "是否消耗 50 金币购买生命药剂？"
			layout.get_node("%ModalInput").hide()
			for caption in ["确认", "取消"]:
				var action := preload("res://ui/components/modal_action.tscn").instantiate() as Button
				action.text = caption
				layout.get_node("%ModalActions").add_child(action)
		"pixel_modal":
			layout.get_node("%ModalMessage").text = "是否消耗 50 金币购买生命药剂？"
			layout.get_node("%ModalInput").hide()
			_rows(layout.get_node("%ModalActions"), ["确认", "取消"], true)
		"prep_promotion":
			_rows(layout.get_node("%Source"), ["洛伊德", "剑士　Lv. 10"])
			_rows(layout.get_node("%PromotionBranches"), ["剑圣", "骑士"], true)
			_rows(layout.get_node("%Detail"), ["剑圣", "力量 +3　速度 +2", "习得战技 · 连斩"])
		"prep_weapon_rank":
			layout.get_node("Row/Icon").texture = Assets.ui_texture("icon_swords.png")
			layout.get_node("Row/Values/Level").text = "剑　Lv. 3"
			layout.get_node("Row/Values/Mastery").value = 65
		"reload_prompt":
			layout.get_node("%BattleHotReloadSummary").text = "灰石关 · 地形与敌军配置已更新"
			layout.get_node("%BattleHotReloadBody").text = "北门新增两名枪兵。应用更新会重新部署本关。"
		"skilltree_attribute":
			layout.get_node("Type").text = "力量"
			layout.get_node("Value").text = "12 → 15"
		"story_background":
			layout.get_node("Background").texture = preload("res://assets/ui/skill_stars.png")
		"studio":
			layout.get_node("%Address").text = "https://studio.example.invalid"
			layout.get_node("%Status").text = "示例目录 · 2 个项目"
			_rows(layout.get_node("%Local"), ["北境远征　工作区草稿"])
			_rows(layout.get_node("%Installed"), ["北境远征　v1.2　已安装"])
			_rows(layout.get_node("%Catalog"), ["北境远征　v1.3　可更新", "河谷巡逻　v1.0　可下载"], true)
		"town_journal":
			_rows(layout.get_node("%QuestList"), ["补一盏河灯", "失踪的信使", "山谷巡逻"], true)
		"turn_card":
			layout.set_unit({"id": "elwin", "name": "洛伊德", "nation": "neutral", "class_id": "swordsman", "hp": 24, "max_hp": 30}, true)
		"tutorial":
			layout.get_node("%TutorialBody").text = "选择我方单位后，蓝色格子表示本回合可以抵达的位置。\n\n选择落脚点，再从行动菜单中选择攻击、使用物品或待机。"
		"unit_detail":
			_sheet.bind_sheet(layout, _archer(), TerrainData.get_tile(&"forest"))
		"unit_detail_entry":
			layout.get_node("Row/Icon").texture = SkillIcons.get_texture(&"11")
			layout.get_node("Row/Text/Name").text = "火球术"
			layout.get_node("Row/Text/Meta").text = "6 MP　射程 1–2"
			layout.get_node("Row/Text/Description").text = "对单个敌人造成火焰伤害。"
		"wardrobe":
			for role: String in PARTY:
				layout.get_node("%Roles").add_item(role)
			for outfit: String in ["旅行装", "骑士礼服", "冬季斗篷"]:
				layout.get_node("%Outfits").add_item(outfit)
			layout.get_node("%Outfits").select(0)
			layout.get_node("%Preview").texture = Assets.portrait("elwin", true)
			layout.get_node("%Mount").add_item("白马")
			_rows(layout.get_node("%Followers"), PARTY.slice(1))
			layout.get_node("%Summary").text = "洛伊德　队长 · 旅行装"


func _archer() -> Dictionary:
	return {
		name = "帝国西岸弓手", faction = &"enemy", classId = &"archer", assetId = "unit_crossbowman",
		level = 2, hp = 11, mp = 8, exp = 48, attackRange = [2, 3],
		stats = {hp = 18, mp = 12, str = 6, mag = 0, skl = 8, spd = 7, def = 3, res = 1, luk = 5, mov = 5},
		weapon = WeaponData.WEAPONS[&"ironBow"], weaponBag = [{id = &"ironBow", uses = 41}],
		skills = [&"piercing_arrow", &"venom_arrow"],
		items = [{id = &"hpPotion", uses = 2}, {id = &"shuriken", uses = 4}],
		buffs = [{label = "防御", value = 2, turns = 3}],
	}
