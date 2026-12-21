extends ConfirmationDialog

const Riding = preload("res://scripts/characters/riding_frames.gd")
const PARTY_LIMIT := CampaignRoster.TOWN_PARTY_LIMIT
var members: Array = []
var roles := OptionButton.new()
var mounts := OptionButton.new()
var outfits := ItemList.new()
var follow := CheckButton.new()
var leader := CheckButton.new()
var summary := Label.new()
var preview := TextureRect.new()
var _followers: Array = []
var _slots: Array[Button] = []


func open(roster: Array, selected_id: String, current_leader: String, apply: Callable) -> void:
	name = "Wardrobe"
	title = "换装与队列"
	ok_button_text = "应用"
	cancel_button_text = "取消"
	members = roster.filter(func(u): return not u.get("isDead", false)).duplicate(true)
	if members.is_empty():
		queue_free()
		return
	var head := members.find_custom(func(u): return u.get("townLeader", false))
	if head < 0:
		head = maxi(0, members.find_custom(func(u): return String(u.id) == current_leader))
	var defaults := not members.any(func(u): return u.has("townFollow"))
	var slots := PARTY_LIMIT - 1
	for i in members.size():
		var unit: Dictionary = members[i]
		unit.townLeader = i == head
		unit.townFollow = i == head or (slots > 0 and unit.get("townFollow", defaults))
		if i != head and unit.townFollow:
			slots -= 1
		roles.add_item(unit.name)
		if String(unit.id) == selected_id:
			roles.select(i)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	box.add_child(roles)
	var row := HBoxContainer.new()
	box.add_child(row)
	preview.custom_minimum_size = Vector2(160, 160)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	row.add_child(preview)
	outfits.custom_minimum_size = Vector2(260, 240)
	outfits.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(outfits)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 196
	row.add_child(column)
	var hint := Label.new()
	hint.text = "拖动队员调整顺序"
	column.add_child(hint)
	for i in PARTY_LIMIT - 1:
		var slot := Button.new()
		slot.name = "Follower%d" % (i + 1)
		slot.alignment = HORIZONTAL_ALIGNMENT_LEFT
		slot.clip_text = true
		slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
		slot.pressed.connect(_pick_follower.bind(i))
		slot.set_drag_forwarding(_start_drag.bind(i), _can_drop.bind(i), _drop.bind(i))
		column.add_child(slot)
		_slots.append(slot)
	follow.text = "参与跟随"
	leader.text = "设为队长"
	mounts.name = "Mount"
	for label in ["徒步", "战马", "飞龙"]:
		mounts.add_item(label)
	mounts.tooltip_text = "骑乘时显示角色原装，战斗动作沿用徒步姿势"
	mounts.item_selected.connect(_select_mount)
	box.add_child(mounts)
	box.add_child(follow)
	box.add_child(leader)
	box.add_child(summary)
	roles.item_selected.connect(_select_role)
	outfits.item_selected.connect(_dress)
	follow.toggled.connect(func(on: bool):
		members[roles.selected].townFollow = on
		_refresh())
	leader.toggled.connect(func(_on: bool):
		var full := members.filter(func(u): return u.townFollow).size() >= PARTY_LIMIT
		for unit in members:
			if unit.townLeader and full and not members[roles.selected].townFollow:
				unit.townFollow = false
			unit.townLeader = false
		members[roles.selected].townLeader = true
		members[roles.selected].townFollow = true
		_refresh())
	confirmed.connect(func(): apply.call(members))
	visibility_changed.connect(func():
		if not visible:
			queue_free())
	_select_role(roles.selected)
	popup_centered()


func _select_role(index: int) -> void:
	var unit: Dictionary = members[index]
	outfits.clear()
	outfits.add_item("原装")
	outfits.set_item_metadata(0, "")
	outfits.select(0)
	if FreeCharacterSheet.can_dress(unit):
		for job in FreeCharacterSheet.Outfits.JOBS:
			var label := String(ProfessionData.get_profession(job).name) if ProfessionData.has_profession(job) else String(job)
			var slot := outfits.add_item(label + ("（随职业）" if job == ProfessionData.base_job(unit.classId) else ""))
			outfits.set_item_metadata(slot, job)
			if unit.get("jobOutfit", false) and job == unit.get("outfitId", ProfessionData.base_job(unit.classId)):
				outfits.select(slot)
	outfits.ensure_current_is_visible()
	_refresh()


func _select_mount(index: int) -> void:
	members[roles.selected].mountId = Riding.MOUNTS[index]
	_refresh()


func _dress(index: int) -> void:
	var unit: Dictionary = members[roles.selected]
	var job: String = outfits.get_item_metadata(index)
	unit.jobOutfit = not job.is_empty()
	unit.erase("outfitId")
	if unit.jobOutfit and job != ProfessionData.base_job(unit.classId):
		unit.outfitId = job
	_refresh()


func _refresh() -> void:
	var unit: Dictionary = members[roles.selected]
	var count := 0
	var captain := ""
	for i in members.size():
		var u: Dictionary = members[i]
		if u.townFollow:
			count += 1
		if u.townLeader:
			captain = u.name
		roles.set_item_text(i, u.name + (" · 队长" if u.townLeader else (" · 跟随" if u.townFollow else "")))
	_followers = CampaignRoster.town_followers(members)
	_show_order()
	leader.set_pressed_no_signal(unit.townLeader)
	leader.disabled = unit.townLeader
	follow.set_pressed_no_signal(unit.townFollow)
	follow.disabled = unit.townLeader or (not unit.townFollow and count >= PARTY_LIMIT)
	summary.text = "队长 %s   ·   队列 %d/%d" % [captain, count, PARTY_LIMIT]
	if not unit.townFollow and count >= PARTY_LIMIT:
		summary.text += "   请先取消一名队员跟随"
	var mount := Riding.selected(unit)
	mounts.disabled = not Riding.supports(unit)
	mounts.select(Riding.MOUNTS.find(mount))
	if mount != "":
		preview.texture = Riding.frame(FreeCharacterSheet.character_for_unit(unit), 0 if mount == "horse" else 2, 1, 0)
		return
	preview.texture = FreeCharacterSheet.atlas_cell(FreeCharacterSheet.look_for_unit(unit), 10, 0)


func _show_order() -> void:
	for member in members:
		member.erase("townOrder")
	for i in _slots.size():
		var slot := _slots[i]
		slot.disabled = i >= _followers.size()
		if slot.disabled:
			slot.text = "   %d   空位" % (i + 1)
			slot.tooltip_text = ""
			slot.mouse_default_cursor_shape = Control.CURSOR_ARROW
			continue
		var member: Dictionary = _followers[i]
		member.townOrder = i
		slot.text = "☰   %d   %s" % [i + 1, member.name]
		slot.tooltip_text = "%s · 点击换装，拖动排序" % member.name
		slot.mouse_default_cursor_shape = Control.CURSOR_DRAG


func _pick_follower(i: int) -> void:
	var index := members.find(_followers[i])
	roles.select(index)
	_select_role(index)


func _start_drag(_position: Vector2, i: int) -> Variant:
	if i >= _followers.size():
		return null
	var ghost := Label.new()
	ghost.text = _slots[i].text
	_slots[i].set_drag_preview(ghost)
	return _slots[i]


func _can_drop(_position: Vector2, data: Variant, target: int) -> bool:
	return data is Button and data in _slots and target < _followers.size() and data != _slots[target]


func _drop(position: Vector2, data: Variant, target: int) -> void:
	if not _can_drop(position, data, target):
		return
	var member: Dictionary = _followers.pop_at(_slots.find(data))
	_followers.insert(target, member)
	_show_order()
