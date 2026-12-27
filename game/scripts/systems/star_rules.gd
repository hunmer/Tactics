## 仅战役名册通过 Stars.sync 激活固有天赋。临时连击、标记等不带回整备。
extends RefCounted

const Stars := preload("res://scripts/core/skill_stars.gd")


static func job(u: Dictionary) -> String:
	return str(u.get("classId", "")) if u.has("starBuilds") else ""


static func state(u: Dictionary) -> Dictionary:
	if not u.has("starCombat"):
		u.starCombat = {}
	return u.starCombat


static func labeled(u: Dictionary, label: String) -> bool:
	for buff in u.get("buffs", []):
		if buff.get("label") == label and buff.get("turns", 0) > 0:
			return true
	return false


static func displacement(u: Dictionary) -> Vector2i:
	return u.position - u.get("starCombat", {}).get("origin", u.position)


static func straight(u: Dictionary) -> int:
	var delta := displacement(u)
	return maxi(absi(delta.x), absi(delta.y)) if delta.x == 0 or delta.y == 0 else 0


static func layers(u: Dictionary) -> int:
	return int(u.get("starCombat", {}).get("layers", 0))


static func _gain(u: Dictionary) -> void:
	state(u).layers = mini(5 if u.level >= 20 else 3, layers(u)+1)


static func hit_bonus(u: Dictionary, target: Dictionary) -> int:
	var penalty := -20 if job(target) == "assassin" and Stars.depths(target)[2] >= 2 and labeled(target, "隐匿") else 0
	return penalty + _aim(u, target)


static func _aim(u: Dictionary, target: Dictionary) -> int:
	if job(u) == "sniper" and displacement(u) == Vector2i.ZERO:
		return 15
	if job(u) == "recruitKnight" and GridSystem.distance(displacement(u), Vector2i.ZERO) >= 3:
		return 15
	if job(u) == "swordsman":
		return int(u.get("starCombat", {}).get("streak", 0)) * (8 if u.level >= 20 else 5)
	if job(u) == "archer" and Stars.depths(u)[2] >= 2 and labeled(target, "猎人印记"):
		return 20
	return 0


static func damage_bonus(u: Dictionary, target: Dictionary, element := &"physical") -> int:
	var last: Dictionary = u.get("starCombat", {})
	match job(u):
		"berserker":
			var cap := maxi(1, EquipmentData.capacity_hp(u))
			return maxi(0, floori(5.0*(cap-u.hp)/cap)) * (3 if u.level >= 20 else 2)
		"lancer":
			return mini(straight(u), 7 if u.level >= 20 else 4)
		"recruitKnight", "sniper":
			return 4 if u.level >= 20 and _aim(u, target) > 0 else 0
		"archmage":
			return layers(u)*2 if element != &"physical" else 0
	var bonus := 0
	if job(u) == "archer":
		if last.get("prey", "") == target.id:
			bonus += 5 if u.level >= 20 else 3
		if Stars.depths(u)[2] == 3 and labeled(target, "猎人印记"):
			bonus += 7
	if job(u) == "mage" and element in [&"ice", &"fire", &"lightning"] and last.has("element") and last.element != element:
		bonus += 5 if u.level >= 20 else 3
	return bonus


static func record(u: Dictionary, target: Dictionary, hit: bool) -> void:
	if hit and job(u) == "swordmaster":
		_gain(u)
	elif hit and job(u) == "bishop" and target.hp > 0:
		BuffSystem.apply_buff(target, &"res", -4 if u.level >= 20 else -2, 4, "圣印")
	elif job(u) == "swordsman":
		var s := state(u)
		s.streak = mini(3, int(s.get("streak", 0))+1) if hit else 0
	elif job(u) == "archer" and hit:
		state(u).prey = target.id


static func counter_bonus(u: Dictionary) -> int:
	if job(u) == "swordsman" and Stars.depths(u)[1] == 3 and labeled(u, "架势") and not u.get("starCombat", {}).get("countered", false):
		return 8
	match job(u):
		"swordmaster":
			return 8 if Stars.depths(u)[1] == 3 and labeled(u, "瞬步") else 0
		"assassin":
			return 6 if Stars.depths(u)[2] == 3 and labeled(u, "隐匿") else 0
		"soldier":
			return 4 if Stars.depths(u)[2] >= 2 and labeled(u, "固守") else 0
	if job(u) == "knight" and Stars.depths(u)[2] >= 2:
		var missing := maxi(0, EquipmentData.capacity_hp(u) - int(u.hp))
		return 4 + (mini(10, floori(missing * 0.3)) if Stars.depths(u)[2] == 3 else 0)
	return 0


static func healing(u: Dictionary, target: Dictionary) -> int:
	if job(u) == "highPriest":
		return layers(u)*3
	if job(u) == "priest" and int(target.hp)*2 <= EquipmentData.capacity_hp(target):
		return 9 if u.level >= 20 else 5
	return 0


static func skill(u: Dictionary, sk: Dictionary) -> Dictionary:
	if sk.is_empty() or not Stars.ACTIONS.has(sk.id):
		return sk
	var d := Stars.depths(u)
	match sk.id:
		&"star_flurry":
			sk.strikes = 4 if d[0] == 3 else 2
			sk.ratio = 0.75 if d[0] >= 2 else 0.6
		&"star_stance":
			if d[1] >= 2:
				sk.buffValue += 3
		&"star_draw":
			if d[2] >= 2:
				sk.power += 4
			if d[2] == 3 and u.get("starCombat", {}).get("origin", u.position) == u.position:
				sk.crit = 60
		&"star_volley":
			sk.strikes = 2
			sk.ratio = 0.6
		&"star_trap":
			if d[1] >= 2:
				sk.condition = {kind="bleed", turns=2, amount=3}
		&"star_fire":
			if d[0] >= 2:
				sk.condition = {kind="burn", turns=2, amount=4}
		&"star_ice":
			if d[1] == 3:
				sk.condition = {kind="freeze", turns=1}
		&"star_heal":
			if d[0] >= 2:
				sk.power += 6
			if d[0] == 3:
				sk.condition = {kind="regen", turns=2, amount=5}
		&"star_wind":
			if d[2] >= 2:
				sk.buffTurns = 5
		&"star_crescent":
			sk.strikes = 5 if d[0] == 3 else 3
			sk.ratio = 0.55 if d[0] >= 2 else 0.45
		&"star_focus":
			sk.power += layers(u)*(5 if d[2] >= 2 else 3)
		&"star_leech":
			sk.onHit = {drainPercent=[0,35,60,100][d[0]]}
		&"star_sweep":
			if d[0] >= 2:
				sk.power += 4
		&"star_venom":
			if d[1] == 3:
				sk.condition = {kind="poison", turns=3, amount=6}
		&"star_hide":
			if d[2] == 3:
				sk.buffTurns = 4
		&"star_team":
			if d[1] == 3:
				sk.strikes = 2
				sk.ratio = 0.75
		&"star_ride", &"star_dive":
			var moved := GridSystem.distance(displacement(u), Vector2i.ZERO) >= 3
			if sk.id == &"star_ride":
				sk.power += (4 if moved else 0) + (4 if d[0] >= 2 else 0)
				if moved and d[0] == 3:
					sk.strikes = 2
					sk.ratio = 0.8
			else:
				sk.power += 5 if moved else 0
				if d[0] >= 2:
					sk.power += 3
					sk.hitBonus += 20
		&"star_charge":
			if d[0] >= 2:
				sk.power += 4
			if straight(u) >= 3:
				sk.power += 6
				if d[0] == 3:
					sk.condition = {kind="stun", turns=1}
		&"star_rush":
			if d[2] >= 2:
				sk.onHit = {knockback=2}
		&"star_watch":
			if d[2] >= 2:
				sk.power += 3
				sk.hitBonus += 20
		&"star_meteor":
			if d[0] >= 2:
				sk.power += 6
		&"star_blizzard":
			if d[1] == 3:
				sk.condition = {kind="freeze", turns=1}
		&"star_missile":
			if d[2] == 3:
				sk.strikes = 2
				sk.ratio = 0.85
		&"star_seal":
			if d[1] >= 2:
				sk.condition = {kind="silence", turns=1}
		&"star_drain":
			if d[2] >= 2:
				sk.onHit = {drainPercent=80}
		&"star_mass":
			if d[0] >= 2:
				sk.power += 6
		&"star_prayer":
			sk.condition = {kind="regen", turns=2, amount=9 if d[2] >= 2 else 5}
	return sk


static func adjacent(grid: GridSystem, unit: Dictionary) -> bool:
	if grid == null:
		return false
	for step in [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]:
		var cell: Vector2i = unit.position + step
		var ally := grid.unit_at(cell.x, cell.y)
		if not ally.is_empty() and ally.id != unit.id and ally.faction == unit.faction and not ally.isDead:
			return true
	return false


## 普攻和技能共用站位加减伤。只读棋盘，兼容 AI 传入的模拟落点。
static func positional(grid: GridSystem, u: Dictionary, t: Dictionary) -> int:
	if grid == null:
		return 0
	var bonus := 0
	if job(u) == "assassin" and not adjacent(grid, t):
		bonus = 7 if u.level >= 20 else 4
	if job(u) == "pegasusKnight":
		var delta := displacement(u)
		var length := maxi(absi(delta.x), absi(delta.y))
		for i in range(1, length):
			var p: Vector2i = u.position - Vector2i((Vector2(delta)*i/length).round())
			if not grid.can_stand(p.x, p.y) or grid.tile_at(p.x, p.y).move_cost.get(&"foot", 99) >= 99:
				bonus = 8 if u.level >= 20 else 5
				break
	if job(t) == "soldier" and adjacent(grid, t):
		bonus -= 4 if t.level >= 20 else 2
	var guard := 0
	for step in [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]:
		var cell: Vector2i = t.position + step
		var ally := grid.unit_at(cell.x, cell.y)
		if job(ally) == "paladin" and ally.id != t.id and ally.faction == t.faction and not ally.isDead:
			guard = maxi(guard, 4 if ally.level >= 20 else 2)
	return bonus - guard


static func attack_modifier(grid: GridSystem, u: Dictionary, t: Dictionary, sk: Dictionary, defense: int) -> int:
	var bonus := positional(grid, u, t)
	if not Stars.ACTIONS.has(sk.id):
		return bonus
	var d := Stars.depths(u)
	match sk.id:
		&"star_focus":
			if d[2] == 3 and layers(u) >= 3:
				bonus += defense
		&"star_break":
			if d[2] >= 2:
				bonus += defense if d[2] == 3 else floori(defense*0.5)
		&"star_stab":
			if FacingRules.is_backstab(u.position, t):
				bonus += 6
			if d[0] >= 2:
				bonus += floori(defense*0.5)
			if d[0] == 3 and t.hp*2 <= EquipmentData.capacity_hp(t):
				bonus += 12
		&"star_brace":
			if t.moveType == &"cavalry":
				bonus += 6
		&"star_team":
			if adjacent(grid, u):
				bonus += 5
			if d[1] >= 2 and grid != null:
				for other in grid.units.values():
					if other.id != u.id and not other.isDead and other.faction == u.faction and GridSystem.distance(other.position, t.position) == 1:
						bonus += 5
						break
		&"star_sunder", &"star_pierce":
			if sk.id == &"star_sunder" or d[1] >= 2:
				bonus += floori(defense*0.5)
		&"star_smite":
			if d[0] == 3 and t.buffs.any(func(b): return b.value < 0):
				bonus += 12
		&"star_gust":
			if d[2] >= 2 and t.moveType == &"flying":
				bonus += 10
		&"star_snipe":
			if d[0] == 3 and GridSystem.distance(u.position, t.position) >= 4:
				bonus += 12
		&"star_light":
			if d[0] >= 2 and labeled(t, "圣印"):
				bonus += 8
	return bonus


## 范围强化以点选单位为中心，雷击按格距逐跳，平距按格坐标稳定排序。
static func expand(u: Dictionary, targets: Array, id: StringName, grid: GridSystem) -> Array:
	if grid == null or targets.size() != 1 or not Stars.ACTIONS.has(id):
		return targets
	var d := Stars.depths(u)
	var center: Dictionary = targets[0]
	var radius := 0
	var line := 0
	match id:
		&"star_sweep", &"star_meteor", &"star_mass":
			radius = 2 if d[0] == 3 else 1
		&"star_blizzard":
			radius = 2 if d[1] >= 2 else 1
		&"star_roar", &"star_march":
			radius = 2 if d[2] == 3 else 1
		&"star_venom":
			radius = 1 if d[1] >= 2 else 0
		&"star_dive", &"star_light":
			radius = 1 if d[0] == 3 else 0
		&"star_quake", &"star_oath", &"star_seal", &"star_barrier":
			radius = 1 if d[1] == 3 else 0
		&"star_rush", &"star_gust", &"star_watch":
			radius = 1 if d[2] == 3 else 0
		&"star_brace":
			line = 2 if d[0] == 3 else 0
		&"star_pierce":
			line = 3 if d[1] == 3 else 1
		&"star_sunder":
			line = 3 if d[1] == 3 else 0
	if line or radius:
		var group := targets.duplicate()
		var aim: Vector2i = center.position - u.position
		var step := Vector2i(signi(aim.x), 0) if absi(aim.x) >= absi(aim.y) else Vector2i(0, signi(aim.y))
		for other in grid.units.values():
			if other.id == center.id or other.faction != center.faction or other.isDead or other.hp <= 0:
				continue
			if id == &"star_mass" and other.hp >= EquipmentData.capacity_hp(other):
				continue
			var delta: Vector2i = other.position - center.position
			var dist := absi(delta.x) + absi(delta.y)
			if dist <= radius or (dist <= line and delta == step*dist):
				group.append(other)
		return group
	var chain: bool = id == &"star_bolt" and d[2] >= 2
	var splash: bool = (id in [&"star_fire", &"star_volley", &"star_cover"] and d[0] == 3) or (id in [&"star_trap", &"star_cleanse"] and d[1] == 3)
	if not chain and not splash:
		return targets
	var out := targets.duplicate()
	for hop in (3 if chain and d[2] == 3 else 1):
		var count := out.size()
		for step in [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]:
			var pos: Vector2i = center.position + step
			var other := grid.unit_at(pos.x, pos.y)
			if other.is_empty() or other.isDead or other.faction != center.faction or other in out:
				continue
			out.append(other)
			if chain:
				center = other
				break
		if out.size() == count:
			break
	return out


static func after(u: Dictionary, sk: Dictionary, result: Dictionary, grid: GridSystem) -> void:
	if job(u) == "archmage" or (job(u) == "highPriest" and not result.healed.is_empty()):
		_gain(u)
	if sk.id == &"star_drain" and grid != null and Stars.depths(u)[2] == 3 and not result.hits.is_empty():
		for ally in grid.units.values():
			if ally.faction == u.faction and ally.hp > 0 and GridSystem.distance(u.position,ally.position) == 1:
				BuffSystem.apply_buff(ally, &"regen", 5, 2, "赎罪之光")
	if sk.id == &"star_smite" and Stars.depths(u)[0] >= 2:
		BuffSystem.cleanse_debuffs(u)
	if job(u) == "mage" and sk.element in [&"ice", &"fire", &"lightning"]:
		state(u).element = sk.element
	if not Stars.ACTIONS.has(sk.id):
		return
	var d := Stars.depths(u)
	for entry in result.hits + result.buffed:
		var target: Dictionary = entry.unit
		if target.hp <= 0:
			continue
		_additional(u, target, sk.id, d)
		match sk.id:
			&"star_wall":
				if d[1] == 3:
					BuffSystem.apply_buff(target, &"res", 6, 3, "不动要塞")
			&"star_cover":
				if d[0] >= 2:
					BuffSystem.apply_buff(target, &"res", 4, 2, "伤害分担")
			&"star_mark":
				state(u).prey = target.id
			&"star_trap", &"star_watch":
				BuffSystem.apply_buff(target, &"mov", -maxi(1, int(target.stats.mov)), 2, sk.name)
			&"star_ice":
				BuffSystem.apply_buff(target, &"spd", -3, 3, "冰锥术")
				if d[1] >= 2:
					BuffSystem.apply_buff(target, &"res", -4, 3, "寒气侵蚀")
			&"star_cleanse":
				BuffSystem.cleanse_debuffs(target)
				if d[1] >= 2:
					BuffSystem.apply_buff(target, &"res", 0, 2, "异常抵抗")
			&"star_wind":
				if d[2] == 3:
					for stat in [&"str", &"mag"]:
						BuffSystem.apply_buff(target, stat, 4, sk.buffTurns, "神圣祝福")


static func _additional(u: Dictionary, target: Dictionary, id: StringName, d: Array) -> void:
	match id:
		&"star_blink":
			if d[1] >= 2:
				BuffSystem.apply_buff(u, &"def", 4, 2, "残影")
		&"star_fury":
			BuffSystem.apply_buff(u, &"def", -3, 3, "狂化")
			if d[1] >= 2 and u.hp*2 <= EquipmentData.capacity_hp(u):
				BuffSystem.apply_buff(u, &"str", 5, 3, "负伤激怒")
			if d[1] == 3:
				_protect(u)
		&"star_break", &"star_quake", &"star_sunder":
			if id == &"star_break" or d[1] >= 2:
				BuffSystem.apply_buff(target, &"def", -5 if id == &"star_sunder" else -4, 3, "破甲")
		&"star_roar":
			if d[2] >= 2:
				BuffSystem.apply_buff(target, &"skl", 3, 3, "鼓舞士气")
			if d[2] == 3:
				BuffSystem.apply_buff(target, &"spd", 4, 3, "王者号令")
		&"star_brace":
			if d[0] >= 2:
				BuffSystem.apply_buff(target, &"spd", -4, 3, "长枪列阵")
		&"star_hold":
			if d[2] == 3:
				BuffSystem.apply_buff(u, &"res", 5, 3, "寸土不让")
		&"star_retreat":
			if d[1] >= 2:
				BuffSystem.apply_buff(u, &"def", 4, 3, "灵活骑术")
			if d[1] == 3:
				BuffSystem.cleanse_debuffs(u)
				BuffSystem.apply_buff(u, &"res", 0, 2, "异常抵抗")
		&"star_train":
			if d[2] >= 2:
				var kind := WeaponData.active_type(u)
				if not u.has("weaponMastery"):
					u.weaponMastery = {}
				u.weaponMastery[kind] = mini(WeaponData.MAX_MASTERY, WeaponData.mastery(u,kind) + (3 if d[2] == 3 else 1))
			if d[2] == 3:
				BuffSystem.apply_buff(u, &"str", 5, 3, "骑士觉醒")
		&"star_oath":
			if d[1] >= 2:
				BuffSystem.apply_buff(target, &"res", 6, 3, "神圣护甲")
		&"star_march":
			if d[2] >= 2 and target.moveType == &"cavalry":
				BuffSystem.apply_buff(target, &"str", 5, 3, "骑兵协同")
			if d[2] == 3:
				BuffSystem.apply_buff(target, &"def", 4, 3, "荣耀远征")
		&"star_rescue":
			if d[1] >= 2:
				BuffSystem.cleanse_debuffs(target)
			if d[1] == 3:
				_protect(target)
		&"star_barrier":
			if d[1] >= 2:
				BuffSystem.apply_buff(target, &"def", 6, 3, "结界强化")
		&"star_prayer":
			if d[2] == 3:
				_protect(target)


static func _protect(target: Dictionary) -> void:
	BuffSystem.apply_buff(target, &"res", 0, 3, "致死保护")


static func inspire(u: Dictionary, deaths: Array, grid: GridSystem) -> void:
	if grid == null or job(u) != "warlord" or u.hp <= 0 or not deaths.any(func(t): return t.faction != u.faction):
		return
	for other in grid.units.values():
		if other.id != u.id and other.faction == u.faction and other.hp > 0 and GridSystem.distance(u.position,other.position) <= (2 if u.level >= 20 else 1):
			BuffSystem.apply_buff(other, &"str", 3, 3, "战威")


## 原格和目标格都要保留给演出，移动只在生成事件后执行。
static func destination(u: Dictionary, t: Dictionary, id: StringName, grid: GridSystem) -> Vector2i:
	if grid == null:
		return t.position
	if id == &"star_retreat":
		var start: Vector2i = u.get("starCombat", {}).get("origin", u.position)
		if grid.can_stand(start.x,start.y) and grid.unit_at(start.x,start.y).is_empty():
			return start
	elif id == &"star_rescue" and GridSystem.distance(u.position,t.position) > 1:
		for step in [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]:
			var cell: Vector2i = u.position + step
			if grid.can_stand(cell.x,cell.y) and grid.unit_at(cell.x,cell.y).is_empty() and grid.tile_at(cell.x,cell.y).move_cost.get(t.moveType,99) < 99:
				return cell
	return t.position
