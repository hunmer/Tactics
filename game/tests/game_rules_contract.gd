## 新单位的职业配置、技能与物品装配。独立注入表，避免依赖工作台当前启用的数值体系。
extends SceneTree

var failures := 0
var checks := 0


func _expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + message)


func _initialize() -> void:
	var professions: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/professions.json"))
	var skills: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/skills.json"))
	_expect(ProfessionData.set_context(professions).ok, "内置职业表可注入")
	_expect(SkillData.set_context(skills).ok, "内置技能表可注入")
	if failures == 0:
		_check_professions(professions.professions)
		_check_stars()
		_check_tactics()
		_check_items()
		_check_forced_action()
		_check_grants(skills.skills)
		_check_aim()
	SkillData.clear_context()
	ProfessionData.clear_context()
	print("GAME_RULES checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _unit(prof: Dictionary) -> Dictionary:
	return UnitFactory.create_random_unit(&"test", "测试", &"player", 1, Vector2i.ZERO, prof)


func _check_professions(entries: Array) -> void:
	for raw: Dictionary in entries:
		_expect(Stars.BOARDS.has(raw.id), raw.name + " 有独立星盘")
		var unit := _unit(ProfessionData.get_profession(raw.id))
		if raw.has("mp"):
			_expect(unit.mp == raw.mp and unit.stats.mp == raw.mp, raw.id + " 使用职业 MP")
		# 直接与 JSON 比较，避免归一化吞掉声明后两边一起回退。
		for key in ["defaultSkills", "defaultItems"]:
			if not raw.has(key):
				continue
			var values: Variant = raw[key]
			_expect(values is Array, "%s.%s 必须是数组" % [raw.id, key])
			if values is Array and not values.is_empty():
				if key == "defaultSkills":
					_expect(unit.skills.map(func(id): return String(id)) == values, raw.id + ".defaultSkills 缺失或重复")
				else:
					_expect(unit.items.size() == values.size(), raw.id + ".defaultItems 数量错误")
					for i in mini(unit.items.size(), values.size()):
						var actual: Dictionary = unit.items[i]
						_expect(values[i] is Dictionary and actual.id == values[i].get("id") and actual.uses == values[i].get("uses", 1),
							"%s.defaultItems[%d] 装配错误" % [raw.id, i])
	var fallback := {"anima": 30, "dark": 30, "staff": 24, "sword": 12}
	for weapon in fallback:
		_expect(UnitFactory.default_max_mp_for({weaponType = StringName(weapon)}) == fallback[weapon], weapon + " MP 回退")


func _check_items() -> void:
	var prof := ProfessionData.get_profession(&"mage").duplicate(true)
	prof.erase("defaultItems")
	var baseline := _unit(prof)
	_expect(baseline.items == ItemData.DEFAULT_ITEMS, "缺省背包按通用配置装配")
	prof.defaultItems = [{id = &"hpPotion", uses = 2}, {id = &"armorRing", uses = 1}]
	var unit := _unit(prof)
	var potion: Dictionary = unit.items[0]
	var ring: Dictionary = unit.items[1]
	unit.hp -= 1
	var first := ItemSystem.execute(unit, [unit], potion)
	_expect(not first.entry_consumed and potion.uses == 1 and unit.hp == unit.stats.hp, "治疗封顶并消耗一次")
	unit.hp -= 1
	_expect(ItemSystem.execute(unit, [unit], potion).entry_consumed and unit.items == [ring], "耗尽只移除对应背包格")
	_expect(prof.defaultItems[0].uses == 2, "背包不能共享职业配置引用")
	var before: int = unit.stats.def
	_expect(not ItemSystem.can_use(unit, ring), "装备不走消耗品路径")
	_expect(ItemSystem.equip(unit, ring).equipped and unit.items.is_empty(), "装备后移出背包")
	unit.items.append(ring.duplicate())
	_expect(not ItemSystem.equip(unit, unit.items[0]).equipped and unit.items.size() == 1, "重复装备拒绝并保留物品")
	_expect(unit.stats.def == before + ItemData.get_item(ring.id).equipValue and unit.buffs.is_empty(), "装备只增加一次基础值")


func _check_forced_action() -> void:
	var actor := _unit(ProfessionData.get_profession(&"swordsman"))
	actor.stats.skl = 100
	var ally := actor.duplicate(true)
	ally.id = &"ally"
	ally.position = Vector2i.RIGHT
	var uses := WeaponData.remaining(actor)
	var strikes := []
	var turn := TurnManager.new([actor, ally])
	turn.forced_strike.connect(func(_unit_data, target, kind, _hit): strikes.append([target.id, kind]))
	BuffSystem.apply_buff(actor, &"confuse", -1, 2)
	BuffSystem.apply_buff(actor, &"charm", -1, 2)
	BuffSystem.apply_buff(actor, &"stun", -1, 1)
	turn.start_player_phase()
	_expect(actor.hasActed and strikes.is_empty() and WeaponData.remaining(actor) == uses, "眩晕优先，禁止强制出手")
	turn.end_turn()
	turn.end_turn()
	_expect(strikes == [[&"ally", "charm"]] and actor.hasActed, "眩晕结束后魅惑优先于混乱，只出手一次")
	_expect(WeaponData.remaining(actor) == uses - 1 and ally.hp < ally.stats.hp and actor.hp == actor.stats.hp, "命中只消耗一次耐久且不被反击")
	turn.free()


func _check_grants(entries: Array) -> void:
	var prof := ProfessionData.get_profession(&"mage").duplicate(true)
	prof.defaultSkills = []
	var spell: Dictionary = entries.filter(func(s): return s.id == "fireball")[0]
	spell.erase("professionIds")
	_expect(SkillData.set_context({skills = [spell]}).ok, "注入单技能快照")
	var prior := _unit(prof)
	_expect(prior.skills == [&"fireball"], "缺省职业归属沿用武器推荐，快照外技能不混入")
	spell.professionIds = []
	_expect(SkillData.set_context({skills = [spell]}).ok and _unit(prof).skills.is_empty(), "显式空归属取消授予")
	prof.defaultSkills = ["fireball", "fireball", "unknown"]
	_expect(_unit(prof).skills == [&"fireball"], "显式职业技能优先并去重、过滤未知技能")
	_expect(SkillData.set_context({defaultSkill = "", skills = []}).ok and _unit(prof).skills.is_empty(), "清空后的快照不回退")
	_expect(prior.skills == [&"fireball"], "快照变更不改已有单位")


func _check_aim() -> void:
	var line := {areaShape = "line", areaRadius = 2}
	var center := Vector2i(2, 2)
	_expect(SkillSystem.area_contains(line, center, center, center + Vector2i.UP), "原地向上")
	_expect(SkillSystem.area_contains(line, Vector2i.ZERO, center, center + Vector2i.RIGHT), "斜线优先横向")
	_expect(not SkillSystem.area_contains(line, Vector2i.ZERO, center, center + Vector2i.DOWN), "斜线不同时向纵轴延伸")


const Stars := preload("res://scripts/core/skill_stars.gd")
const Rules := preload("res://scripts/systems/star_rules.gd")


func _check_stars() -> void:
	var u := _unit(ProfessionData.get_profession(&"swordsman"))
	for level in [1, 3, 4, 7, 8, 11, 12, 15, 16, 20]:
		u.level = level
		_expect(Stars.budget(u) == mini(5, 1 + floori(level / 4.0)), "星点等级 %d" % level)
	_expect(not Stars.edit(u, "star_flurry_2", false).ok, "不能跳过前置")
	for id in ["star_flurry_1", "star_flurry_2", "star_flurry_3", "star_draw_1", "star_draw_2"]:
		_expect(Stars.edit(u, id, false).ok, "点亮 " + id)
	_expect(not Stars.edit(u, "star_draw_3", false).ok, "五点上限")
	u.weaponMastery = {sword=30, bow=30}
	_expect(CampaignRoster.reclass_unit(u, &"archer", [{id = ItemData.RECLASS_SEAL, uses = 1}]) == "" and Stars.points(u) == 5 and not u.skills.has(&"star_flurry"), "转职切换")
	_expect(Stars.edit(u, "star_trap_1", false).ok, "新职业独立点亮")
	_expect(CampaignRoster.reclass_unit(u, &"swordsman") != "" and u.classId == &"archer" and u.starBuilds.swordsman == [3,0,2], "禁止回退并保留旧职业星盘")
	var saved := CampaignProfileCodec.capture({id="stars", name="测试", gold=0, roster=[u], inventory=[], carry_templates=[[]], completed_levels=[]})
	_expect(saved.ok, "保存星盘 " + str(saved.get("error", "")))
	if saved.ok:
		var restored := CampaignProfileCodec.restore(JSON.parse_string(JSON.stringify(saved.record)))
		_expect(restored.ok and restored.state.roster[0].starBuilds == u.starBuilds and not ProfessionData.promotion_error(restored.state.roster[0], &"swordsman").is_empty(), "星盘磁盘往返")
	_expect(Stars.edit(u, "", true).ok and Stars.points(u) == 5 and u.starBuilds.swordsman == [3,0,2], "重置仅影响当前职业")
	_expect(not Stars.valid({starBuilds={mage=[3,3,0]}, level=20}), "拒绝超额加点")
	var icons := {}
	for job in Stars.BOARDS:
		var b: Dictionary = Stars.BOARDS[job]
		for i in 10:
			var icon := Stars.icon(b, i) as AtlasTexture
			_expect(icon.atlas != null and not icons.has(icon.region), "图标 " + b.nodes[i][0])
			var pixels := icon.get_image()
			_expect(pixels != null and pixels.get_size() == Vector2i(128,128) and pixels.get_pixel(0,0).a == 0.0 and pixels.get_used_rect().get_area() > 1000, "透明切片 " + b.nodes[i][0])
			icons[icon.region] = true
		for branch in 3:
			_check_star_action(job, b, branch)
	_expect(icons.size() == 180 and Stars.ACTIONS.size() == 54, "18 套完整星盘")


func _check_star_action(job: String, b: Dictionary, branch: int) -> void:
	var u := _unit(ProfessionData.get_profession(job))
	u.level = 20
	u.stats.skl = 100
	var id := StringName(b.active[branch])
	for tier in range(1,4):
		_expect(Stars.edit(u, Stars.node_id(b, branch, tier), false).ok, "学习 " + b.nodes[branch*3+tier][0])
	for base in Stars.UPGRADES:
		if Stars.UPGRADES[base] == id and u.skills.has(StringName(base)):
			_expect(not SkillSystem.can_use(u, base) and not SkillData.owned_skills(u).any(func(s): return s.id == base), "同名技能不重复 " + id)
	var sk := SkillData.for_unit(u,id)
	_expect(SkillSystem.can_use(u, id) and SkillData.owned_skills(u).any(func(s): return s.id == id), "可用 " + id)
	var grid := GridSystem.new(5, 1, [[&"plain", &"plain", &"plain", &"plain", &"plain"]])
	grid.place_unit(u, 0, 0)
	var t := _unit(ProfessionData.get_profession(&"swordsman"))
	t.id = &"victim"
	t.faction = &"player" if sk.targetType == &"ally" else &"enemy"
	t.stats.hp = 300
	t.hp = 100
	var neighbor := t.duplicate(true)
	neighbor.id = &"other"
	var x := maxi(1, sk.range[0])
	if id == &"star_rescue":
		x = 3
	if id in [&"star_charge", &"star_ride", &"star_retreat", &"star_dive"]:
		Rules.state(u).origin = Vector2i(4,0)
	if id in [&"star_focus", &"star_missile", &"star_mass"]:
		Rules.state(u).layers = 3
	if id in [&"star_leech", &"star_drain", &"star_fury"]:
		u.hp = 2
	if id in [&"star_seal", &"star_light", &"star_smite"]:
		BuffSystem.apply_buff(t, &"res", -2, 3, "圣印")
	if id == &"star_smite":
		BuffSystem.apply_buff(u, &"def", -1, 3, "削弱")
	if id == &"star_gust":
		t.moveType = &"flying"
	if sk.targetType == &"self":
		neighbor.faction = u.faction
	grid.place_unit(t, x, 0)
	grid.place_unit(neighbor, x+1, 0)
	if sk.targetType == &"self":
		t = u
	if id == &"star_cleanse":
		BuffSystem.apply_buff(t, &"poison", -3, 2, "中毒")
	_expect(t in SkillSystem.targets_for(u, id, grid), "可选目标 " + id)
	var before := int(t.hp)
	var mp := int(u.mp)
	var preview := SkillSystem.preview(u, t, id, grid)
	var r: Dictionary = BattleActionResolver.resolve_skill(u, [t], id, {}, grid).skill
	_expect(u.mp == mp-sk.mpCost and r.attack_event.impacts.size() > 0, "执行 " + id)
	if id != &"star_draw":
		_expect(t.hp-before == preview.get("hp_delta", 0), "预估生命变化 " + id)
	match id:
		&"star_flurry": _expect(r.attack_event.impacts.size() == 4 and Rules.hit_bonus(u,t) == 8, "四段与剑心")
		&"star_stance": _expect(Rules.counter_bonus(u) == 8 and t.buffs[0].value == 7, "架势反击")
		&"star_draw": _expect(preview.desc.contains("60%") and before > t.hp, "原地拔刀")
		&"star_wall": _expect(Rules.labeled(u, "不动要塞") and BuffSystem.effective_stat(u, &"def") == u.stats.def+13, "堡垒")
		&"star_cover": _expect(r.buffed.size() == 3 and Rules.labeled(neighbor, "伤害分担"), "全体守护")
		&"star_bash": _expect(Rules.counter_bonus(u) == 4 and t.hp < before, "盾击与反击")
		&"star_volley": _expect(r.hits.size() == 2 and u.skillCooldowns[id] == 1, "箭雨")
		&"star_trap": _expect(BuffSystem.has_condition(t, "bleed") and grid.compute_move_range(x,0,t.moveType,5,t.faction).size() == 1 and Rules.labeled(neighbor, "捕兽夹"), "范围陷阱")
		&"star_mark": _expect(Rules.damage_bonus(u,t) == 12 and Rules.hit_bonus(u,t) == 20, "追猎")
		&"star_fire": _expect(r.hits.size() == 2 and BuffSystem.has_condition(neighbor, "burn") and Rules.damage_bonus(u,t,&"ice") == 5, "烈焰与共鸣")
		&"star_ice": _expect(BuffSystem.has_condition(t, "freeze") and Rules.labeled(t, "寒气侵蚀"), "冰牢")
		&"star_bolt": _expect(r.hits.size() == 2, "连锁")
		&"star_heal": _expect(BuffSystem.has_condition(t, "regen") and t.hp-before >= 31, "生命之泉")
		&"star_cleanse": _expect(not BuffSystem.has_condition(t, "poison") and Rules.labeled(neighbor, "异常抵抗"), "净化")
		&"star_wind": _expect(t.buffs.size() == 3 and t.buffs[0].turns == 5, "神圣祝福")
		&"star_crescent": _expect(r.attack_event.impacts.size() == 5 and Rules.layers(u) == 1, "五段剑技")
		&"star_blink": _expect(Rules.counter_bonus(u) == 8 and Rules.labeled(u, "残影"), "无影反击")
		&"star_focus": _expect(Rules.layers(u) == 1 and before-t.hp >= 22, "剑意释放")
		&"star_leech": _expect(u.hp > 2 and r.hits[0].onHit.drain > 0, "狂战吸血")
		&"star_fury":
			_expect(Rules.labeled(u, "负伤激怒"), "残血狂化")
			BuffSystem.deal_direct_damage(u, 999)
			_expect(u.hp == 1, "抵挡致死伤害")
			BuffSystem.deal_direct_damage(u, 999)
			_expect(u.hp == 0, "只保护一次")
		&"star_break": _expect(Rules.labeled(t, "破甲"), "碎甲")
		&"star_sweep": _expect(r.hits.size() == 2, "横扫")
		&"star_quake": _expect(Rules.labeled(neighbor, "破甲") and neighbor.position.x == 3, "震击")
		&"star_roar": _expect(Rules.labeled(neighbor, "王者号令"), "远程战吼")
		&"star_stab": _expect(before-t.hp >= 18, "收割")
		&"star_venom": _expect(BuffSystem.has_condition(neighbor, "poison") and neighbor.buffs[0].value == -6, "毒素蔓延")
		&"star_hide": _expect(Rules.hit_bonus(neighbor,u) == -20 and Rules.counter_bonus(u) == 6, "影遁")
		&"star_brace": _expect(Rules.labeled(neighbor, "长枪列阵"), "枪林")
		&"star_team": _expect(r.attack_event.impacts.size() == 2, "合击")
		&"star_hold": _expect(Rules.labeled(u, "寸土不让") and Rules.counter_bonus(u) == 4, "固守")
		&"star_ride": _expect(r.attack_event.impacts.size() == 2 and Rules.hit_bonus(u,t) == 15, "骑乘连斩")
		&"star_retreat": _expect(u.position == Vector2i(4,0) and Rules.labeled(u, "异常抵抗"), "撤回起点")
		&"star_train": _expect(WeaponData.mastery(u) == 4 and Rules.labeled(u, "骑士觉醒"), "武器研习")
		&"star_charge": _expect(BuffSystem.has_condition(t, "stun") and Rules.damage_bonus(u,t) == 4, "雷霆冲锋")
		&"star_pierce": _expect(r.hits.size() == 2, "直线贯穿")
		&"star_rush": _expect(neighbor.position.x == 4, "范围击退")
		&"star_smite": _expect(not Rules.labeled(u,"削弱") and before-t.hp >= 20, "裁决净化")
		&"star_oath": _expect(Rules.labeled(neighbor, "神圣护甲"), "圣盾领域")
		&"star_march": _expect(Rules.labeled(neighbor,"荣耀远征") and Rules.labeled(u, "骑兵协同"), "骑兵协同")
		&"star_dive": _expect(r.hits.size() == 2, "流星坠击")
		&"star_rescue": _expect(t.position == Vector2i(1,0) and Rules.labeled(t,"致死保护"), "救援拉回")
		&"star_gust": _expect(r.hits.size() == 2 and before-t.hp >= 16, "制空")
		&"star_snipe": _expect(sk.range[1] == 5 and Rules.hit_bonus(u,t) == 15, "狙击射程")
		&"star_sunder": _expect(Rules.labeled(neighbor,"破甲"), "贯星箭")
		&"star_watch": _expect(BuffSystem.trapped(neighbor), "封锁")
		&"star_meteor": _expect(r.hits.size() == 2 and Rules.layers(u) == 1, "陨星火雨")
		&"star_blizzard": _expect(BuffSystem.has_condition(neighbor, "freeze"), "永冻")
		&"star_missile": _expect(mp-u.mp == 4 and r.attack_event.impacts.size() == 2, "双重施法")
		&"star_light": _expect(Rules.labeled(neighbor, "圣印") and before-t.hp > 100-neighbor.hp, "圣印")
		&"star_seal": _expect(BuffSystem.has_condition(neighbor, "silence"), "沉默领域")
		&"star_drain": _expect(u.hp > 2 and r.hits[0].onHit.drain > 0, "光辉汲取")
		&"star_mass": _expect(r.healed.size() == 2 and Rules.layers(u) == 4 and t.hp >= 127, "祷告与群疗")
		&"star_barrier": _expect(Rules.labeled(neighbor, "结界强化"), "庇护所")
		&"star_prayer": _expect(Rules.labeled(t,"致死保护") and BuffSystem.has_condition(t,"regen"), "最后的祈愿")
		_: _expect(false, "未覆盖的星盘技能 " + id)
	_expect(Stars.edit(u, "", true).ok and not SkillSystem.can_use(u,id), "洗点移除 " + id)
	for base in Stars.UPGRADES:
		if Stars.UPGRADES[base] == id and u.skills.has(StringName(base)):
			_expect(SkillData.owned_skills(u).any(func(s): return s.id == base), "还原原技能 " + base)


func _check_tactics() -> void:
	var grid := GridSystem.new(5, 1, [[&"plain",&"water",&"plain",&"plain",&"plain"]])
	var hero := _unit(ProfessionData.get_profession(&"assassin"))
	var foe := _unit(ProfessionData.get_profession(&"soldier"))
	var ally := _unit(ProfessionData.get_profession(&"paladin"))
	foe.id = &"foe"
	ally.id = &"ally"
	foe.faction = &"enemy"
	ally.faction = &"enemy"
	for u in [hero, foe, ally]:
		Stars.sync(u)
	grid.place_unit(hero, 2, 0)
	grid.place_unit(foe, 3, 0)
	_expect(Rules.positional(grid, hero, foe) == 4, "孤立目标")
	grid.place_unit(ally, 4, 0)
	_expect(Rules.positional(grid, hero, foe) == -4, "列阵和誓约")
	hero.classId = &"pegasusKnight"
	Rules.state(hero).origin = Vector2i.ZERO
	_expect(Rules.positional(grid, hero, foe) == 1, "跨水俯冲")
	foe.classId = &"warlord"
	Rules.inspire(foe, [hero], grid)
	_expect(Rules.labeled(ally, "战威"), "击杀激励")
