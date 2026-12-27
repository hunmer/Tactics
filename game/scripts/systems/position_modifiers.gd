## 读取参与者本次出手的站位。AI 可传入移动后的单位副本，无需临时改动棋盘。
extends RefCounted

const StarRules := preload("res://scripts/systems/star_rules.gd")
const BOND_BONUS := {"C": 3, "B": 6, "A": 10}


static func between(grid: GridSystem, attacker: Dictionary, defender: Dictionary) -> Dictionary:
	if grid == null:
		return {}
	var a: Vector2i = attacker.position
	var d: Vector2i = defender.position
	var elevation := clampi(int(grid.tile_at(a.x, a.y).get("z", 0)) - int(grid.tile_at(d.x, d.y).get("z", 0)), -2, 2)
	var atk := StarRules.positional(grid, attacker, defender)
	var counter := StarRules.positional(grid, defender, attacker)
	if atk == 0 and counter == 0 and elevation == 0 and not attacker.has("supportRanks") and not defender.has("supportRanks"):
		return {}
	var attack := _side(grid, attacker, maxi(0, elevation))
	var defense := _side(grid, defender, maxi(0, -elevation))
	return {
		"atk_hit": attack.hit - defense.avoid, "def_hit": defense.hit - attack.avoid,
		"attacker": attack, "defender": defense, "atk_damage": atk, "def_damage": counter,
	}


static func _side(grid: GridSystem, unit: Dictionary, height: int) -> Dictionary:
	var bonuses := {"hit": height * 10, "avoid": height * 5, "height": height, "ranks": []}
	var ranks: Dictionary = unit.get("supportRanks", {})
	for id in ranks:
		var ally: Dictionary = grid.units.get(id, {})
		if ally.is_empty() or ally.get("isDead", false) or ally.faction != unit.faction \
				or GridSystem.distance(unit.position, ally.position) != 1:
			continue
		var rank: String = ranks[id]
		var value := int(BOND_BONUS.get(rank, 0))
		bonuses.hit += value
		bonuses.avoid += value
		bonuses.ranks.append(rank)
	return bonuses


static func describe(side: Dictionary) -> String:
	var parts: PackedStringArray = []
	var height := int(side.get("height", 0))
	if height > 0:
		parts.append("高地 命中+%d 回避+%d" % [height * 10, height * 5])
	for rank in side.get("ranks", []):
		parts.append("羁绊 %s 命中与回避+%d" % [rank, BOND_BONUS[rank]])
	return " · ".join(parts)
