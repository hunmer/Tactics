## campaign_equipment.gd — 只修改会话提供的整备副本，失败时由调用方丢弃整个副本。
extends RefCounted

const Roster := preload("res://scripts/campaign/campaign_roster.gd")
const EquipmentDataScript := preload("res://scripts/core/equipment.gd")
const Riding := preload("res://scripts/characters/riding_frames.gd")


static func smart_equip(unit: Dictionary, owners: Dictionary, records := {}) -> int:
	var current := EquipmentDataScript.equipment_of(unit)
	var best := {}
	for item in Roster.gear_catalog(unit.classId, unit, records):
		if owners.has(item.id) and owners[item.id].id != unit.id:
			continue
		if not EquipmentDataScript.can_equip(unit, item.id).ok:
			continue
		var wid := StringName(EquipmentDataScript.get_entry(item.id).get("weapon_id", ""))
		if wid != &"":
			var stock := WeaponData.stock(unit, wid)
			if stock.copies.is_empty() or stock.depleted:
				continue
		var score := 0
		for value in item.stats.values():
			score += int(value)
		var previous: int = best.get(item.slot, {}).get("score", -1)
		if score > previous or (score == previous and current.get(item.slot) == item.id):
			best[item.slot] = {id = item.id, score = score}
	var changed := 0
	for slot in best:
		var entry_id: String = best[slot].id
		if current.get(slot) != entry_id and EquipmentDataScript.equip(unit, entry_id).changed:
			changed += 1
	return changed


static func equip(unit: Dictionary, gold: int, entry_id: String, replace_broken: bool) -> Dictionary:
	var outcome: Dictionary
	if replace_broken:
		# 补领只替换背包实例。部分职业能用初始武器，但无权装备同名加成装备。
		var wid := StringName(entry_id)
		var stock := WeaponData.stock(unit, wid)
		if not WeaponData.emergency_replacement(unit, wid, gold):
			return {"ok": false, "error": "可在商店维修武器"}
		stock.copies[0].uses = WeaponData.WEAPONS[wid].uses
		outcome = {ok = true, slot = "staff" if WeaponData.WEAPONS[wid].type == &"staff" else "weapon"}
	else:
		var wid := StringName(EquipmentDataScript.get_entry(StringName(entry_id)).get(&"weapon_id", &""))
		if wid != &"":
			var stock := WeaponData.stock(unit, wid)
			if stock.copies.is_empty() or stock.depleted:
				return {ok = false, error = "请先在商店购买或维修武器"}
		outcome = EquipmentDataScript.equip(unit, StringName(entry_id))
	if not bool(outcome.get("ok", false)):
		return {"ok": false, "error": str(outcome.get("reason", "装备失败"))}
	return {
		"ok": true, "error": "",
		"slot": String(outcome.get("slot", "")),
		"prev": String(outcome.get("prev", "")),
		"entry": entry_id,
	}


## 卸下时由装备规则钳制超出新容量的 HP 和 MP。
static func unequip(unit: Dictionary, slot: String) -> Dictionary:
	var outcome: Dictionary = EquipmentDataScript.unequip(unit, StringName(slot))
	if not bool(outcome.get("ok", false)):
		return {"ok": false, "error": str(outcome.get("reason", "卸下失败"))}
	return {
		"ok": true, "error": "",
		"slot": slot,
		"prev": String(outcome.get("prev", "")),
		"hp_clamped": bool(outcome.get("hp_clamped", false)),
		"mp_clamped": bool(outcome.get("mp_clamped", false)),
	}


## 整备时转职或换装。转职保留当前外观模式，职业皮自动跟随新职业。
static func change_appearance(staged: Dictionary, roster_id: String, job: StringName, job_outfit: bool) -> Dictionary:
	var unit := Roster.find_unit(staged, roster_id)
	if unit.is_empty() or unit.get("isDead", false) or not ProfessionData.has_profession(job):
		return {ok = false, error = "角色或职业不可用"}
	if not job_outfit:
		unit.erase("outfitId")
	if job_outfit and (not FreeCharacterSheet.can_dress(unit) or not FreeCharacterSheet.Outfits.JOBS.has(unit.get("outfitId", job))):
		return {ok = false, error = "暂无该职业服装"}
	if job != unit.classId:
		var reason := Roster.reclass_unit(unit, job, staged.inventory)
		if not reason.is_empty():
			return {ok = false, error = reason}
	unit.jobOutfit = job_outfit
	return {ok = true, error = ""}


static func configure_party(staged: Dictionary, members: Array) -> Dictionary:
	var leaders := 0
	var count := 0
	var seen := {}
	for member in members:
		var unit := Roster.find_unit(staged, member.id)
		if unit.is_empty() or unit.get("isDead", false) or seen.has(member.id):
			return {ok = false, error = "队员不可用"}
		seen[member.id] = true
		unit.townLeader = member.townLeader
		unit.townFollow = member.townFollow
		unit.erase("townOrder")
		if unit.townFollow and not unit.townLeader and member.has("townOrder"):
			unit.townOrder = int(member.townOrder)
		if unit.townLeader and not unit.townFollow:
			return {ok = false, error = "队长必须参与跟随"}
		leaders += int(unit.townLeader)
		count += int(unit.townFollow)
		var mount := String(member.get("mountId", ""))
		if mount.is_empty():
			unit.erase("mountId")
		else:
			if mount not in Riding.MOUNTS or not Riding.supports(unit):
				return {ok = false, error = "坐骑不可用"}
			unit.mountId = mount
		# 更换坐骑可能使上一形态的装备失效，武器仍保留在背包。
		var gear := EquipmentDataScript.equipment_of(unit)
		for slot in [&"weapon", &"staff"]:
			if gear.has(slot) and not EquipmentDataScript.can_equip(unit, gear[slot]).ok:
				EquipmentDataScript.unequip(unit, slot)
		unit.jobOutfit = member.get("jobOutfit", false)
		unit.erase("outfitId")
		if unit.jobOutfit:
			var suit: String = member.get("outfitId", unit.classId)
			if not FreeCharacterSheet.can_dress(unit) or not FreeCharacterSheet.Outfits.JOBS.has(suit):
				return {ok = false, error = "服装不可用"}
			if member.has("outfitId"):
				unit.outfitId = suit
	var living: Array = staged.roster.filter(func(u): return not u.get("isDead", false))
	if leaders != 1 or count > Roster.TOWN_PARTY_LIMIT or living.size() != seen.size():
		return {ok = false, error = "队列配置无效"}
	return {ok = true, error = ""}
