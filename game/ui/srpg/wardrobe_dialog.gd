extends ConfirmationDialog

signal member_selected(unit_id: String)

const Riding = preload("res://scripts/characters/riding_frames.gd")
const PARTY_LIMIT := CampaignRoster.TOWN_PARTY_LIMIT
var members: Array = []
# 换装保存需要完整队列，仅隐藏整备中尚未到场的角色。
var hidden_members: Dictionary = {}
var studio_preview := false
var require_flight := false
var _ride_look: StringName
var _body := preload("res://ui/layouts/wardrobe.tscn").instantiate()
var roles := _body.get_node("%Roles") as OptionButton
var mounts := _body.get_node("%Mount") as OptionButton
var _previous_mount := _body.get_node("%PreviousMount") as Button
var _next_mount := _body.get_node("%NextMount") as Button
var _dismount := _body.get_node("%Dismount") as Button
var _ride_timer := _body.get_node("%RideTimer") as Timer
var _ride_frame := 0
var outfits := _body.get_node("%Outfits") as ItemList
var follow := _body.get_node("%Follow") as CheckButton
var leader := _body.get_node("%Leader") as CheckButton
var summary := _body.get_node("%Summary") as Label
var preview := _body.get_node("%Preview") as TextureRect
var _followers: Array = []
var _slots: Array[Button] = []


func _init() -> void:
	add_child(_body)


func open(roster: Array, selected_id: String, current_leader: String, apply: Callable) -> void:
	name = "Wardrobe"
	title = "换装、坐骑与队列"
	ok_button_text = "应用"
	cancel_button_text = "取消"
	if not _setup(roster, selected_id, current_leader):
		return
	confirmed.connect(func(): apply.call(members))
	visibility_changed.connect(func():
		if not visible:
			queue_free())
	popup_centered()


## 备战页复用同一套换装控件和队列规则，角色由左侧名册选择。
func open_inline(parent: Control, roster: Array, selected_id: String, current_leader: String, apply: Callable) -> void:
	name = "Wardrobe"
	_body.reparent(parent, false)
	roles.hide()
	if not _setup(roster, selected_id, current_leader):
		_body.queue_free()
		return
	var save := _body.get_node("%ApplyWardrobe") as Button
	save.show()
	save.pressed.connect(func(): apply.call(members))


func _setup(roster: Array, selected_id: String, current_leader: String) -> bool:
	members = roster.filter(func(u): return not u.get("isDead", false)).duplicate(true)
	if members.is_empty():
		queue_free()
		return false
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
	var column := _body.get_node("%Followers") as VBoxContainer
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
	_previous_mount.pressed.connect(_cycle_mount.bind(-1))
	for id in Riding.MOUNTS:
		mounts.add_item(Riding.LABELS[id])
	mounts.item_selected.connect(_select_mount)
	_next_mount.pressed.connect(_cycle_mount.bind(1))
	_dismount.pressed.connect(_select_mount.bind(0))
	_ride_timer.timeout.connect(_advance_ride)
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
	_select_role(roles.selected)
	return true


func _select_role(index: int) -> void:
	var unit: Dictionary = members[index]
	outfits.clear()
	outfits.add_item("原装")
	outfits.set_item_metadata(0, "")
	outfits.select(0)
	if FreeCharacterSheet.can_dress(unit):
		for job in FreeCharacterSheet.Outfits.JOBS:
			var label := String(ProfessionData.get_profession(job).name) if ProfessionData.has_profession(job) else String(job)
			var slot := outfits.add_item(label + ("（随职业）" if job == unit.classId else ""))
			outfits.set_item_metadata(slot, job)
			if unit.get("jobOutfit", false) and job == unit.get("outfitId", unit.classId):
				outfits.select(slot)
	outfits.ensure_current_is_visible()
	_refresh()


func _cycle_mount(step: int) -> void:
	# 徒步单独由卸下按钮处理，轮换时只浏览坐骑。
	var count := mounts.item_count - 1
	var current := mounts.selected
	if current == 0 and step < 0:
		current = 1
	for i in count:
		current = 1 + posmod(current - 1 + step, count)
		if not mounts.is_item_disabled(current):
			_select_mount(current)
			return


func _advance_ride() -> void:
	_ride_frame = (_ride_frame + 1) % 12
	var mount: String = Riding.MOUNTS[mounts.selected]
	preview.texture = Riding.frame(_ride_look, 0 if Riding.is_horse(mount) else 2, 1, _ride_frame, mount)


func _select_mount(index: int) -> void:
	if mounts.disabled or mounts.is_item_disabled(index):
		mounts.select(Riding.MOUNTS.find(members[roles.selected].get("mountId", "")))
		return
	if index == 0:
		members[roles.selected].erase("mountId")
	else:
		members[roles.selected].mountId = Riding.MOUNTS[index]
	_refresh()


func _dress(index: int) -> void:
	var unit: Dictionary = members[roles.selected]
	var job: String = outfits.get_item_metadata(index)
	unit.jobOutfit = not job.is_empty()
	unit.erase("outfitId")
	if unit.jobOutfit and job != unit.classId:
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
			captain = "—" if str(u.id) in hidden_members else u.name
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
	var visual := Riding.preview_unit(unit) if studio_preview else unit
	var mount := Riding.selected(visual)
	mounts.disabled = not studio_preview and not Riding.supports(unit)
	_previous_mount.disabled = mounts.disabled
	_next_mount.disabled = mounts.disabled
	var locked: bool = require_flight and unit.townLeader
	for i in mounts.item_count:
		mounts.set_item_disabled(i, locked and not Riding.is_flying_mount(Riding.MOUNTS[i]))
	if require_flight:
		leader.disabled = unit.townLeader or not Riding.is_flying_mount(mount)
		summary.text += "   空中队长须骑飞龙或天马，请先飞到空地再卸下"
	_dismount.disabled = locked or mount.is_empty()
	mounts.select(Riding.MOUNTS.find(mount))
	_ride_timer.stop()
	if mount != "":
		_ride_look = FreeCharacterSheet.look_for_unit(visual)
		_ride_frame = -1
		_advance_ride()
		_ride_timer.start(1.0 / Riding.FPS[0 if Riding.is_horse(mount) else 2])
		return
	preview.texture = FreeCharacterSheet.atlas_cell(FreeCharacterSheet.look_for_unit(unit), 10, 0)


func _show_order() -> void:
	for member in members:
		member.erase("townOrder")
	for i in _slots.size():
		var slot := _slots[i]
		slot.disabled = i >= _followers.size()
		slot.visible = slot.disabled or str(_followers[i].id) not in hidden_members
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
	if not roles.visible:
		member_selected.emit(_followers[i].id)
		return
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
