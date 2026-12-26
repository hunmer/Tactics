## 战斗只决定选曲。交叉淡化与上一首的播放位置由 Bgm 管理。
extends RefCounted


## 标记跟随首领本身进入战场快照，读档和回退均沿用单位的恢复路径。
static func engage(actor: Dictionary, targets: Array) -> bool:
	var changed := false
	for target: Dictionary in targets:
		if actor.faction == target.faction:
			continue
		var enemy: Dictionary = actor if actor.faction == &"enemy" else target
		if enemy.get("is_boss", false) and not enemy.get("boss_engaged", false):
			enemy.boss_engaged = true
			changed = true
	return changed


static func track(chapter: Dictionary, chapter_id: String, phase: StringName, result: StringName = &"") -> String:
	var custom := String(chapter.get("bgm", ""))
	if not custom.is_empty():
		return custom
	if result == &"win":
		return "bgm_result_victory"
	if result == &"lose":
		return "bgm_result_defeat"
	for enemy: Dictionary in chapter.enemyUnits:
		if enemy.get("is_boss", false) and enemy.get("boss_engaged", false) and not enemy.isDead:
			return "bgm_battle_boss"
	# 样章敌方行动短，沿用我方战况曲，避免频繁切换。
	if phase == &"enemy" and chapter_id.trim_prefix("ch").left(2).to_int() > 5:
		return "bgm_battle_enemy"
	var alive := 0
	for unit: Dictionary in chapter.playerUnits:
		if unit.isDead:
			continue
		alive += 1
		if unit.hp * 4 < EquipmentData.capacity_hp(unit):
			return "bgm_battle_player_dis"
	if alive * 5 < chapter.playerUnits.size() * 2:
		return "bgm_battle_player_dis"
	return "bgm_battle_player_adv"
