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
