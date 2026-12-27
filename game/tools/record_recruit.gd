## 用独立战场和内存剧情选择录制招降。参数为 ch06、ch07、ch09、ch11 或 ch12b。
extends "res://tools/record_showcase.gd"

const Bindings := preload("res://scripts/story/story_bindings.gd")
const Talk := preload("res://scripts/battle/battle_talk.gd")
const PRISON := "1f6a0c52-7b0e-4d0a-9c1e-5a3d00c0a106"
var folder := ArchivePaths.data_root().path_join("projects/" + ArchivePaths.BUILTIN_PROJECT_ID)
var battle
var actor: Dictionary
var target: Dictionary
var dest: Vector2i
var source: Source
var code: String
var previous_draw := -1


# 有声录制时，macOS 会在窗口被遮挡时暂停绘制，影片时钟仍然继续。
func _keep_rendering() -> void:
	if Engine.get_frames_drawn() == previous_draw:
		RenderingServer.force_draw(false, 1.0 / fps)
	previous_draw = Engine.get_frames_drawn()

class Source:
	extends Node
	var doc: Dictionary
	var prison := {}

	func campaign_opening() -> Dictionary:
		var stages := {}
		for cut in prison.get("cutscenes", []):
			stages[cut.captions.scene] = {level = prison.id, cutscene = cut.id}
		return {chapters = [doc], stages = stages}

	func load_scene_map(id: String) -> Dictionary:
		return {ok = true, chapter = prison} if prison.get("id") == id else {}

	func story_choices(id: String) -> Array:
		return {"ch10": ["allow_convoy"], "ch11": ["route_b_crush_theocracy"]}.get(id, [])


func _read(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(folder.path_join(path)))


func _map_doc(id: String) -> Dictionary:
	var doc: Dictionary = _read("maps/" + id + "/info.json").document
	doc.merge(_read("maps/" + id + "/blocks.json"), true)
	for key in doc.get("user_assets", {}):
		if characters.has(key):
			doc.user_assets[key] = characters[key]
	return doc


func _prepare() -> bool:
	var sources := {}
	var library := ArchivePaths.data_root().path_join("assets/%s/library.json" % ArchivePaths.BUILTIN_PROJECT_ID)
	var assets: Array = JSON.parse_string(FileAccess.get_file_as_string(library)).assets
	_index_sources(assets, sources)
	for asset in assets:
		if asset.get("kind") == "character":
			characters[asset.id] = asset
	var index := FileAccess.open(preview.path_join("sources.json"), FileAccess.WRITE)
	index.store_string(JSON.stringify(sources))
	index.close()
	var group: Dictionary = _read("story.json").document.flows.filter(func(f): return f.id == code).front()
	var map_id: String = group.nodes.filter(func(n): return n.kind == "map").front().refId
	var loaded := Loader.load_battlefield_inline(_map_doc(map_id))
	if not loaded.ok:
		push_error(loaded.error)
		return false
	var party := CampaignRoster.build_initial_from_chapter(loaded.chapter)
	var deployment := CampaignRoster.deploy(loaded.chapter, party.roster, party.inventory, party.templates)
	if not deployment.ok:
		push_error(deployment.error)
		return false
	var scene: Dictionary = deployment.chapter
	scene.studio_asset_root = preview
	source = Source.new()
	root.add_child(source)
	source.doc = _read("story/captions/" + Bindings.load_bindings().bindings[code].captions_file)
	if code == "ch06":
		var prison := Loader.load_battlefield_inline(_map_doc(PRISON))
		if not prison.ok:
			return false
		source.prison = prison.chapter
		source.prison.studio_asset_root = preview
	var talk := Talk.new()
	talk.setup(scene, code, source.story_choices("ch10") + source.story_choices("ch11"))
	for unit in scene.playerUnits:
		var options := talk.options(unit, scene.enemyUnits, 2)
		if not options.is_empty():
			actor = unit
			target = options[0].target
			break
	if actor.is_empty():
		return false
	var grid := GridSystem.new(scene.width, scene.height, scene.map, scene.get("block_layout", {}))
	grid.apply_buildings(scene.get("buildings", []), scene.get("user_assets", {}))
	for unit in scene.playerUnits + scene.enemyUnits:
		grid.place_unit(unit, unit.position.x, unit.position.y)
	# 第七章开场四邻全是守军，录制从主将前出后开始。
	if code == "ch07":
		for y in [19, 18, 17, 16, 15, 14]:
			if not grid.can_stand(14, y) or not grid.unit_at(14, y).is_empty():
				continue
			if not grid.can_stand(15, y) or not grid.can_stand(16, y):
				continue
			grid.place_unit(target, 14, y)
			break
	var reach := ProfessionData.unit_attack_range(actor)
	for direction in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		dest = target.position + direction * int(reach[0])
		var start: Vector2i = dest + direction
		if not grid.can_stand(start.x, start.y) or not grid.can_stand(dest.x, dest.y):
			continue
		if not grid.unit_at(start.x, start.y).is_empty() or not grid.unit_at(dest.x, dest.y).is_empty():
			continue
		if grid._move_cost(start.x, start.y, actor.moveType, actor.faction) > 9 or grid._move_cost(dest.x, dest.y, actor.moveType, actor.faction) > actor.stats.mov:
			continue
		grid.place_unit(actor, start.x, start.y)
		print("RECORD SETUP ", actor.name, start, " -> ", dest, " / ", target.name, target.position)
		root.get_node("SceneArgs").battle_args = {chapter = scene, return_to = "", hosting = false, save_identity = ""}
		return true
	return false


func _record(args: PackedStringArray) -> void:
	code = args[0]
	process_frame.connect(_keep_rendering)
	seed(1227)
	root.get_node("Settings").dialogue_auto = false
	root.add_child(overlay)
	overlay.get_node("Title").hide()
	overlay.get_node("Pointer").texture = root.get_node("GameCursor").ARROW_STYLES.white
	for name in ["Music", "Effects", "System"]:
		var bus := AudioServer.get_bus_index(name)
		if bus >= 0:
			AudioServer.set_bus_mute(bus, false)
			AudioServer.set_bus_volume_db(bus, -3.0 if name != "Music" else 0.0)
	if not _prepare():
		_fail("无法准备关卡 " + code)
		return
	battle = load("res://scenes/Battle.tscn").instantiate()
	battle.battle_ready.connect(func(): ready_for_input = true, CONNECT_ONE_SHOT)
	root.add_child(battle)
	for i in range(fps * 40):
		if is_instance_valid(battle.battle_ui) and battle.battle_ui.is_showing_objectives():
			battle.battle_ui.result_presentation.confirm_opening()
		if ready_for_input:
			break
		await process_frame
	if not ready_for_input:
		_fail("战场未就绪")
		return
	var flow = battle._story_flow
	flow._session_override = source
	flow.setup_captions(battle.chapter, "record")
	battle.turn.turn_number = 2 if code == "ch06" else 1
	battle._refresh_map_markers()
	battle._handoff.cancel()
	var sprite = battle._unit_sprites[actor.id]
	var other = battle._unit_sprites[target.id]
	var center: Vector3 = sprite.global_position.lerp(other.global_position, 0.5)
	battle.board.camera.focus_position = center
	battle.board.zoom_limits.y = 3.0
	battle.board.camera.target_yaw_radians = deg_to_rad(16 if dest.x != target.position.x else 74)
	battle.board._target_zoom = 2.45
	for i in fps:
		await process_frame
	if not other._hp_bar.has_node("RecruitMark") or not other._hp_bar.get_node("RecruitMark").visible:
		_fail("未出现可招降标记")
		return
	print("RECORD BEGIN ", Engine.get_frames_drawn(), " ", Engine.get_process_frames())
	clips.append([Engine.get_frames_drawn(), 0])
	await _wait_seconds(0.85)
	await _glide(_unit_point(battle, actor))
	_click()
	print("RECORD SELECT ", _now())
	battle._hud_select_unit(actor.id)
	battle._handoff.stop_focus()
	if not battle.current_move_range.has("%d,%d" % [dest.x, dest.y]):
		_fail("无法走入射程")
		return
	await _wait_seconds(0.46)
	print("RECORD DEST ", _now())
	await _glide(battle._b2_cell_to_screen(dest.x, dest.y))
	battle.cursor_pos = dest
	battle._update_hover_path(dest)
	battle._update_attack_preview_targets(dest)
	battle.range_overlay.update_cursor_particles(dest.x, dest.y, true)
	await _wait_seconds(0.45)
	_click()
	print("RECORD MOVE ", _now())
	battle._on_tile_click(dest.x, dest.y)
	for i in fps * 4:
		if battle.battle_ui.has_open_menu():
			break
		if not await _step():
			return
	await _wait_seconds(0.44)
	var button = battle.battle_ui.menu_container.find_child("BattleActionTalk", true, false)
	print("RECORD MENU ", _now(), " ", button)
	if not await _press(button, 1.15):
		_fail("招降菜单不可用")
		return
	overlay.get_node("Pointer").hide()
	var options: Array = flow.talk.data.recruit.filter(func(r): return "ch" + r.chapters == code)
	for line in options[0].lines:
		var view = flow.retreat_view
		if view == null or view._text.text != line.text:
			_fail("招降对白错序 " + line.clip)
			return
		var voice = battle._sfx._reaction_voice
		if not voice.playing:
			_fail("招降语音缺失 " + line.clip)
			return
		print("RECORD LINE ", _now(), " ", line.clip)
		await _wait_seconds(maxf(1.85, voice.stream.get_length() + 0.36))
		view._advance.pressed.emit()
		if not await _step():
			return
	var last := ""
	var since := 0
	var choice := false
	var staged := false
	while frame < fps * 255:
		var act = flow._active_act
		if is_instance_valid(act) and is_instance_valid(act._view) and act._view.visible and not act._view.model.is_empty():
			var key := str(act._scene.id) + "/" + str(act._index)
			if last != key:
				print("RECORD STORY ", _now(), " ", key)
				last = key
				since = frame
			staged = staged or act.staged
			var seconds := (frame - since) / float(fps)
			var duration := maxf(2.05, str(act._view.model.get("text", "")).length() / 9.0 + 0.4)
			if not act._view._typing and seconds >= duration and (act._voice_player == null or not act._voice_player.playing):
				if act._view.model.get("choices", []).size() == 2 and act._scene.id == "ch07_choice_captive":
					choice = true
					break
				act._view._request("dialogue.advance")
				since = frame
		elif code != "ch07" and actor.hasActed and not flow.dialogue_active():
			break
		if not await _step():
			return
	var ok: bool = actor.hasActed and not other._hp_bar.get_node("RecruitMark").visible
	if code == "ch07":
		ok = ok and choice and staged and target.get("surrendered", false) and not battle.grid.units.has(target.id)
	else:
		ok = ok and target.faction == &"player" and target in battle.chapter.playerUnits and target.hasActed and not flow.dialogue_active()
		if code == "ch06":
			ok = ok and staged and last == "ch06_mid_thief_defects/12"
	if not ok:
		_fail("招降结局未通过 " + last)
		return
	print("RECORD OUTCOME ", _now(), " ", code)
	if not choice:
		battle._handoff.cancel()
		await _shot(battle, 0.6, 2.65, other.global_position)
	await _wait_seconds(2.3)
	await _fade_out()
	print("RECORD END ", Engine.get_frames_drawn(), " ", Engine.get_process_frames())
	_end_clip()
	var cuts := FileAccess.open(preview.path_join("clips.json"), FileAccess.WRITE)
	cuts.store_string(JSON.stringify(clips))
	cuts.close()
	finish_recording()


func _step() -> bool:
	if not playing or frame >= fps * 260:
		_fail("录制超时")
		return false
	_caption()
	playing = await capture_frame()
	return playing
