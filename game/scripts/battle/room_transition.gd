## 门只按地图和出入口 ID 跳转。保留原场景及其回合状态，目标使用独立 World3D。
extends CanvasLayer

signal returned
const Loader = preload("res://scripts/core/battlefield_loader.gd")
const HALF_SECONDS := 0.23
var host: Node
var current: Node
var busy := false
var _traveller: Dictionary
var _container: SubViewportContainer
var _viewport: SubViewport
var _mask := ShaderMaterial.new()
var _cover: ColorRect
var _rng := RandomNumberGenerator.new()
var _style := -1
var _previous_mode: ProcessMode
var _home_door := ""


func setup(source: Node) -> void:
	host = source
	current = source
	process_mode = PROCESS_MODE_ALWAYS
	layer = 100
	_container = SubViewportContainer.new()
	_container.stretch = true
	_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_container.hide()
	if host.get("studio_preview") == false:
		# 冒险菜单和任务对话框属于外层 Control，保持在房间视口之上。
		_container.process_mode = PROCESS_MODE_ALWAYS
		host.add_child(_container)
		host.visibility_changed.connect(_sync_visibility)
	else:
		add_child(_container)
	_cover = ColorRect.new()
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mask.shader = preload("res://shaders/room_transition.gdshader")
	_cover.material = _mask
	_cover.hide()
	add_child(_cover)


func _sync_visibility() -> void:
	if current == host:
		return
	if host.is_visible_in_tree():
		host.process_mode = PROCESS_MODE_DISABLED
		_container.process_mode = PROCESS_MODE_ALWAYS
	else:
		_container.process_mode = PROCESS_MODE_DISABLED


func at(cell: Vector2i) -> Dictionary:
	for door: Dictionary in current.chapter.get("doors", []):
		if Vector2i(door.x, door.y) == cell and door.has("targetMapId"):
			return door
	return {}


func _destination(door: Dictionary) -> Dictionary:
	var id: String = door.targetMapId
	var home: bool = id == host.chapter.mapKey
	var doc: Variant = host.chapter if home else host.chapter.doorMaps.get(id)
	if not doc is Dictionary or not doc.get("doors") is Array:
		return {"error": "找不到目标地图 " + id}
	for entry in doc.doors:
		if not entry is Dictionary or entry.get("id") != door.targetDoorId:
			continue
		if not home:
			# 目标地图不要求另放玩家。只将当前行动角色带到指定入口。
			var draft: Dictionary = doc.duplicate()
			draft.mapKey = id
			draft.mapType = "scene"
			draft.playerUnits = [{"class": "swordsman", "x": entry.get("arrivalX"), "y": entry.get("arrivalY")}]
			draft.user_assets = doc.get("user_assets", {}).duplicate()
			draft.user_assets.merge(host.chapter.get("user_assets", {}), true)
			var loaded := Loader.load_battlefield_inline(draft, id)
			if not loaded.ok:
				return {"error": loaded.error}
			var chapter: Dictionary = loaded.chapter
			var guest := _traveller.duplicate(true)
			guest.position = chapter.playerUnits[0].position
			chapter.playerUnits = [guest]
			for key in ["studio_asset_root", "studio_blob_root"]:
				if host.chapter.has(key):
					chapter[key] = host.chapter[key]
			return {"chapter": chapter}
		var pos := Vector2i(entry.arrivalX, entry.arrivalY)
		var occupant: Dictionary = host.grid.unit_at(pos.x, pos.y)
		if not occupant.is_empty() and occupant.id != _traveller.id:
			return {"error": "返回落点被占用"}
		return {"position": pos}
	return {"error": "找不到目标出入口 " + str(door.targetDoorId)}


func travel(door: Dictionary, unit: Dictionary) -> void:
	if busy or door.is_empty():
		return
	if current == host:
		_traveller = unit
		_home_door = door.id
	var dest := _destination(door)
	if dest.has("error"):
		push_warning(dest.error)
		if current.get("_hint") != null:
			current._hint.text = dest.error
		elif host.battle_ui != null:
			host.battle_ui.show_toast(dest.error)
		return
	busy = true
	if current == host:
		_previous_mode = host.process_mode
		host.process_mode = PROCESS_MODE_DISABLED
	else:
		current.process_mode = PROCESS_MODE_DISABLED
	_style = _rng.randi_range(0, 2) if _style < 0 else (_style + _rng.randi_range(1, 2)) % 3
	_mask.set_shader_parameter("style", _style)
	_cover.show()
	await _wipe(false)
	if _viewport != null:
		_container.remove_child(_viewport)
		_viewport.queue_free()
		_viewport = null
	if dest.has("position"):
		_container.hide()
		current = host
		var pos: Vector2i = dest.position
		host.grid.place_unit(_traveller, pos.x, pos.y)
		var sprite: UnitSprite3D = host._unit_sprites[_traveller.id]
		sprite.global_position = sprite._b2_cell_world(pos)
		host.board.camera.focus_position = sprite.global_position
		sprite.update_state()
		if host.has_method("_update_hint"):
			host._update_hint()
	else:
		_viewport = SubViewport.new()
		_viewport.own_world_3d = true
		_container.add_child(_viewport)
		if _container.get_parent() == host:
			_container.move_to_front()
		_container.show()
		current = load("res://scripts/scenes/campaign_town.gd").new()
		current.chapter = dest.chapter
		current._room_transition = self
		current.studio_preview = host.turn_director != null or host.get("studio_preview") == true
		if not current.studio_preview:
			current.party_roster = host.party_roster.duplicate(true)
			current.dialogue_mount = host.dialogue_mount
			current.input_blocked = host.input_blocked
			current.facility_requested.connect(host.facility_requested.emit)
		_viewport.add_child(current)
		await get_tree().process_frame
	await _wipe(true)
	_cover.hide()
	busy = false
	if current == host:
		host.process_mode = _previous_mode
		returned.emit()


func _wipe(opening: bool) -> void:
	_mask.set_shader_parameter("opening", opening)
	var tween := create_tween().set_trans(Tween.TRANS_SINE)
	tween.tween_method(func(amount: float): _mask.set_shader_parameter("cover", amount),
		1.0 if opening else 0.0, 0.0 if opening else 1.0, HALF_SECONDS)
	await tween.finished


func go_back() -> void:
	if current != host and not busy:
		travel({"targetMapId": host.chapter.mapKey, "targetDoorId": _home_door}, _traveller)
