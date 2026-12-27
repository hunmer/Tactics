## 原速游玩实录。根目录 python3 "tools/record_game.py" ".tmp/showcase.mp4"
## --driver "res://tools/record_showcase.gd" --resolution 1920x1080 --fps 60 --audio
extends "res://tools/record_cutscene.gd"

const Backdrops := preload("res://scripts/battle/battle_backdrop.gd")
const Iso := preload("res://scripts/iso/iso_projection_3d.gd")
const AMBER := "86e0e023-6cde-4f50-81d9-b1de90179a4a"
const VILLAGE := "206f0f10-98e8-48dd-abdf-ebf6a63e54b4"
var notice_at := -10.0
var clip_at := 0.0
var fade_at := INF
var menu_at := INF
var title_at := INF
var current_menu: Control
var clicks := 0
var hits := []
var enemy_attack := false
var clips := []
var overlay := preload("res://tools/ShowcaseOverlay.tscn").instantiate()
var characters := {}
var ready_for_input := false
var effects := 0
var completed := 0
var finished := 0
var playing := true
var walking_town
var last_movie_draw := -1


# macOS 遮挡窗口时电影仍在写入。沿用招降实录的补绘方式，防止画面停住。
func _ensure_movie_draw() -> void:
	if Engine.get_frames_drawn() == last_movie_draw:
		RenderingServer.force_draw(false, 1.0 / fps)
	last_movie_draw = Engine.get_frames_drawn()


func _record(_args: PackedStringArray) -> void:
	if OS.has_feature("movie"):
		if OS.get_name() == "macOS":
			process_frame.connect(_ensure_movie_draw)
		# 仅调整独立影片进程。背景曲播放器默认 -24 dB，给脚步和战斗音效留余量。
		for bus in ["Music", "Effects", "System"]:
			var index_bus := AudioServer.get_bus_index(bus)
			AudioServer.set_bus_mute(index_bus, false)
			AudioServer.set_bus_volume_db(index_bus, 12.0 if bus == "Music" else -2.0)
	seed(1127)
	# 只改独立录制进程的内存值，避免用户的自动推进设置缩短对白。
	root.get_node("Settings").dialogue_auto = false
	root.add_child(overlay)
	overlay.get_node("Title").modulate.a = 0
	overlay.get_node("Pointer").texture = root.get_node("GameCursor").ARROW_STYLES.white
	var sources := {}
	var library := ArchivePaths.data_root().path_join("assets/%s/library.json" % ArchivePaths.BUILTIN_PROJECT_ID)
	var assets: Array = JSON.parse_string(FileAccess.get_file_as_string(library)).assets
	_index_sources(assets, sources)
	for asset in assets:
		if asset.get("kind") == "character":
			characters[asset.id] = asset
	var index := FileAccess.open(preview.path_join("sources.json"), FileAccess.WRITE)
	if sources.is_empty() or not index:
		_fail("无法建立内置素材索引")
		return
	index.store_string(JSON.stringify(sources))
	index.close()
	var part := "all" if _args.is_empty() else _args[0]
	if part not in ["all", "town", "field", "parley", "combat"] and not BATTLES.has(part):
		_fail("未知片段 " + part)
		return
	if (part in ["all", "town"] and not await _town()) \
			or (part in ["all", "field"] and not await _field()) or (part not in ["town", "field"] and not await _battle(part)):
		_fail("演示未完成")
		return
	print("光标点击 ", clicks)
	if playing and clicks == {"all": 15, "combat": 15, "fireball": 6, "sword": 5, "bow": 2, "rider": 2}.get(part, 0) and frame <= fps * 90:
		if OS.has_feature("movie"):
			print("SHOWCASE_CLIPS ", JSON.stringify(clips))
			var cuts := FileAccess.open(preview.path_join("clips.json"), FileAccess.WRITE)
			if not cuts:
				_fail("写入镜头时间失败")
				return
			cuts.store_string(JSON.stringify(clips))
			cuts.close()
		finish_recording()
	else:
		_fail("点击次数或时长错误")


func _fail(message: String) -> void:
	playing = false
	push_error("Showcase @%d: %s" % [frame, message])
	quit(1)


func _chapter(id: String, with_story := false) -> Dictionary:
	var folder := ArchivePaths.data_root().path_join("projects/%s/maps/%s" % [ArchivePaths.BUILTIN_PROJECT_ID, id])
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("info.json"))).document
	doc.merge(JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("blocks.json"))), true)
	if id == AMBER:
		# 仅在实录副本中让街卫和同伴作为漫步居民参加原地图剧情。
		doc.mapType = "scene"
		doc.npcUnits = doc.enemyUnits
		doc.npcUnits[0].x = 8
		doc.npcUnits[0].y = 11
		for i in [1, 2]:
			var member: Dictionary = doc.playerUnits[i]
			member.x = 5
			member.y = 7 - i
			doc.npcUnits.append(member)
		doc.playerUnits.resize(1)
	if not with_story:
		doc.erase("cutscenes")
	# 地图快照可能还指向旧版角色图集，尺寸、动作和文件必须来自同一版。
	for key in doc.user_assets:
		if characters.has(key):
			doc.user_assets[key] = characters[key]
	var loaded := Loader.load_battlefield_inline(doc)
	if not loaded.ok:
		push_error(loaded.error)
		return {}
	loaded.chapter.studio_asset_root = preview
	return loaded.chapter


# Movie Maker 连加载帧也会写入。同一组帧区间用于裁剪画面和引擎混音。
func _begin_clip(track: String) -> bool:
	clip_at = _now()
	fade_at = INF
	if not OS.has_feature("movie"):
		return true
	var bgm := root.get_node("Bgm")
	if not track.is_empty() and not bgm.switch_track(track):
		push_error("无法播放 " + track)
		return false
	if not bgm.playing:
		return false
	if not track.is_empty():
		bgm.seek(0.0)
	clips.append([Engine.get_process_frames(), frame])
	print("镜头 ", track, " @", frame / float(fps))
	return true


func _end_clip() -> void:
	if OS.has_feature("movie"):
		clips.back()[1] = frame - clips.back()[1]
		if Engine.get_process_frames() - clips.back()[0] != clips.back()[1]:
			_fail("片段帧时钟不一致")


# 仅在录制进程投影光标，不移动桌面鼠标。系统按钮沿用原生确认声。
func _glide(to: Vector2, seconds := 0.36, button: BaseButton = null) -> void:
	var p: Control = overlay.get_node("Pointer")
	var start := p.position + p.pivot_offset
	if not p.visible:
		start = root.get_visible_rect().size * Vector2(0.58, 0.62)
		p.show()
	p.modulate.a = 1.0
	var frames := maxi(2, roundi(seconds * fps))
	for i in frames:
		var k := smoothstep(0, 1, float(i + 1) / frames)
		if button:
			to = button.get_global_transform_with_canvas() * (button.size * Vector2(0.64, 0.52))
		p.position = start.lerp(to, k) - p.pivot_offset + Vector2.UP * (sin(k * PI) * 15.0)
		if not await _step():
			return


func _click(button: BaseButton = null) -> void:
	var ring: Control = overlay.get_node("Click")
	var p: Control = overlay.get_node("Pointer")
	ring.position = p.position + p.pivot_offset - ring.pivot_offset
	ring.modulate.a = 1
	ring.scale = Vector2.ONE * 0.28
	ring.show()
	var pulse := create_tween().set_parallel()
	pulse.tween_property(ring, "scale", Vector2.ONE, 0.26)
	pulse.tween_property(ring, "modulate:a", 0.0, 0.26)
	p.scale = Vector2.ONE * 0.78
	pulse.tween_property(p, "scale", Vector2.ONE, 0.14)
	clicks += 1
	if button:
		button.pressed.emit()
	elif not root.get_node("Sfx").play(&"ui_press"):
		_fail("光标点击音效缺失")


func _press(button: BaseButton, hold := 0.12) -> bool:
	if not button or not button.is_visible_in_tree() or button.disabled:
		push_error("演示按钮不可用 " + str(button))
		return false
	await _glide(Vector2.ZERO, 0.34, button)
	button.grab_focus()
	await _wait_seconds(hold)
	_click(button)
	return playing


func _unit_point(scene, unit: Dictionary) -> Vector2:
	var pos: Vector3 = scene._unit_sprites[unit.id].global_position
	return scene.board.camera.unproject_position(pos) + Vector2(0, -25)


func _formation(chapter: Dictionary) -> Array:
	var mage: Dictionary = chapter.playerUnits[0]
	var bow: Dictionary = chapter.playerUnits[1]
	var sword := UnitFactory.create_random_unit(&"u_p_2", "主角", &"player", 5, Vector2i(14, 11), ProfessionData.get_profession(&"swordsman"))
	var rider := UnitFactory.create_random_unit(&"u_p_3", "天马斥候", &"player", 5, Vector2i(13, 5), ProfessionData.get_profession(&"pegasusKnight"))
	rider.mountId = "pegasus"
	mage.position = Vector2i(11, 12)
	bow.position = Vector2i(12, 8)
	chapter.playerUnits = [mage, sword, bow, rider]
	var boss: Dictionary = chapter.enemyUnits[0]
	var north: Dictionary = chapter.enemyUnits[1]
	var south: Dictionary = chapter.enemyUnits[2]
	boss.position = Vector2i(19, 8)
	boss.ai = "hunt"
	boss.skills = []
	boss.stats.mov = 6
	boss.stats.skl = 38
	boss.stats.str = 12
	boss.stats.hp = 64
	boss.hp = 64
	north.position = Vector2i(17, 7)
	south.position = Vector2i(17, 10)
	for guard in [north, south]:
		guard.stats.hp = 44
		guard.hp = 44
		guard.stats.def = 4
		guard.stats.res = 4
	var plans := [
		[mage, Vector2i(15, 10), south, &"fireball", &"fire", "flame", "pine_wind_village"],
		[sword, Vector2i(16, 10), south, &"cross_slash", &"ironSword", "swords", "black_iron_bastion"],
		[bow, Vector2i(14, 7), north, &"piercing_arrow", &"ironBow", "bow", "ash_snow_road"],
		[rider, Vector2i(16, 7), north, &"diving_strike", &"ironLance", "lance", "cangji_rift"],
	]
	for plan in plans:
		var u: Dictionary = plan[0]
		if u.id != mage.id:
			u.position = plan[1]
		u.stats.mov = 8
		u.stats.skl = 42
		u.stats.str = 22
		u.stats.mag = 20
		u.stats.hp = 38
		u.hp = 38
		u.skills = [plan[3]]
		u.weapon = WeaponData.WEAPONS[plan[4]].duplicate()
		u.weaponBag = []
		WeaponData.add_weapon(u, plan[4])
		u.mp = EquipmentData.capacity_mp(u)
	return plans


func _open_battle(chapter: Dictionary):
	ready_for_input = false
	chapter.hours_per_turn = 0.0
	root.get_node("SceneArgs").battle_args = {
		"chapter": chapter, "return_to": "", "hosting": false, "save_identity": ""}
	var battle = load("res://scenes/Battle.tscn").instantiate()
	battle.battle_ready.connect(func(): ready_for_input = true, CONNECT_ONE_SHOT)
	root.add_child(battle)
	for i in range(fps * 45):
		if is_instance_valid(battle.battle_ui) and battle.battle_ui.is_showing_objectives():
			battle.battle_ui.result_presentation.confirm_opening()
		if ready_for_input:
			battle._handoff.cancel()
			battle._handoff.stop_focus()
			battle.board.zoom_limits.y = 4.0
			return battle
		await process_frame
	return null


func _town() -> bool:
	var chapter := _chapter(AMBER, true)
	if chapter.get("id") != "amber_steps_town":
		return false
	var town = load("res://scripts/scenes/campaign_town.gd").new()
	town.chapter = chapter
	town.studio_preview = true
	town.cutscene_auto_advance = 1.65
	# 片头保留街卫盘查与旅人回应，省去医师的旁白。
	for scene in chapter.cutscenes:
		if scene.id == "amber_steps_arrival":
			scene.steps = scene.steps.filter(func(step): return step.get("actor") != "healer")
	root.add_child(town)
	town._set_cinematic(true)
	town._letterbox.hide()
	town.set_lighting_cycle_progress(10.0 / 24.0)
	for npc in chapter.npcUnits:
		town._waits[npc.id] = 60.0
	var camera = town.board.camera
	town.board.zoom_limits.y = 4.0
	town.board._target_zoom = 2.45
	walking_town = town
	await create_timer(0.8).timeout
	if not _begin_clip("bgm_story_bond"):
		return false
	_notice("flags", "暖石阶镇")
	await _shot(town, 0.85, 3.1)
	# 漫步上街，按实际落格验证转向。切换到 V 街景时保留跟随焦点。
	var previous := Vector2i.ZERO
	var turns := 0
	for goal in [Vector2i(7, 14), Vector2i(7, 10), Vector2i(5, 10), Vector2i(5, 8)]:
		if goal == Vector2i(7, 10):
			var focus: Vector3 = camera.focus_position
			town._toggle_map_projection()
			camera.focus_position = focus
			if not camera.street_view or camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
				return false
			town.board._target_zoom = 2.5
			_notice("vortex", "V · 透视视角")
			print("V 透视 ", AMBER, " @", _now())
		var route: Array = town._walking_path(goal)
		print("漫步 ", route, " @", _now())
		if route.is_empty() or route.size() > 6:
			return false
		for cell in route.slice(1):
			var direction: Vector2i = cell - town.hero.position
			if not town._start_step(direction):
				return false
			for i in fps:
				if not town.moving:
					break
				if not await _step():
					return false
			var facing: Vector3 = town.actor.get_facing_world()
			if town.moving or town.hero.position != cell or facing.dot(Vector3(direction.x, 0, direction.y)) < 0.99:
				return false
			if previous != Vector2i.ZERO and direction != previous:
				turns += 1
			previous = direction
	print("漫步转向 ", turns, " @", _now())
	if turns < 2 or town.battle_ui != null:
		return false
	await _wait_seconds(0.35)
	await _fade_out()
	_end_clip()
	town._toggle_map_projection()
	town.board._target_zoom = 3.85
	await create_timer(0.65).timeout
	if not _begin_clip(""):
		return false
	_notice("scroll", "街卫盘查")
	town.play_cutscene("amber_steps_arrival")
	var lines := {}
	for i in range(fps * 20):
		if not town.is_staging():
			break
		var player = town._cutscene_player
		if player._bubble_open and not lines.has(player.steps_done):
			var bubble = town.get_node("CutsceneBubble")
			if not bubble.is_visible_in_tree():
				return false
			bubble.pivot_offset = bubble.size * Vector2(0.5, 1.0)
			bubble.scale = Vector2.ONE * 1.55
			lines[player.steps_done] = true
			print("对白 ", bubble.bubble_text(), " @", _now())
		if not await _step():
			return false
	if town.is_staging() or lines.size() != 3:
		return false
	await _fade_out()
	_end_clip()
	walking_town = null
	town.queue_free()
	await process_frame
	return playing


func _field() -> bool:
	var chapter := _chapter(VILLAGE)
	if chapter.is_empty():
		return false
	chapter.time_of_day = 10.0
	chapter.playerUnits[0].position = Vector2i(14, 9)
	chapter.playerUnits[1].position = Vector2i(14, 7)
	chapter.enemyUnits[1].position = Vector2i(17, 7)
	chapter.enemyUnits[2].position = Vector2i(17, 10)
	var battle = await _open_battle(chapter)
	if not battle:
		return false
	var hud: bool = battle._story_flow.begin_dialogue()
	var camera = battle.board.camera
	var center := Iso.grid_to_world(Vector2i(11, 11), battle.renderer.unit_level(11, 11))
	camera.focus_position = center
	battle.board._target_zoom = 4.0
	battle._rotate_camera(1)
	camera.target_elevation_radians = deg_to_rad(48)
	await create_timer(0.9).timeout
	var reserved := {}
	var animals := []
	var starts := []
	for entry in [["fawn", 11, 11], ["rabbit", 11, 10], ["fox", 12, 11]]:
		var animal := preload("res://scripts/iso/map_animal.gd").new()
		var origin := Vector2i(entry[1], entry[2])
		for offset in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.UP, Vector2i.LEFT, Vector2i.DOWN, Vector2i(1, -1), Vector2i(2, 0), Vector2i(0, -2)]:
			if animal.setup(entry[0], origin + offset, battle.renderer, reserved):
				break
		if animal.texture == null:
			push_error("小动物无法落地 " + entry[0])
			animal.free()
			return false
		animal._rng.seed = 110 + animals.size()
		animal._wait = 0.5 + animals.size() * 0.38
		battle.board.add_child(animal)
		animals.append(animal)
		starts.append(animal.cell)
	print("动物站位 ", starts)
	if not _begin_clip("bgm_prep_camp"):
		return false
	_notice("heart", "林间小客")
	camera.zoom = 4.0
	camera.size = 5.6
	var close := create_tween().set_trans(Tween.TRANS_SINE)
	close.tween_property(camera, "size", 3.75, 2.8)
	for i in roundi(3.1 * fps):
		var focus := Vector3.UP * 0.22
		for animal in animals:
			focus += animal.global_position / animals.size()
		camera.focus_position = camera.focus_position.lerp(focus, 1.0 - exp(-4.0 / fps))
		if not await _step():
			return false
	if animals.map(func(a): return a.cell) == starts:
		return false
	await _fade_out()
	_end_clip()
	battle._story_flow.end_dialogue(hud)
	battle._rotate_camera(-1)
	camera.target_elevation_radians = deg_to_rad(30)
	camera.focus_position = Iso.grid_to_world(Vector2i(15, 9), battle.renderer.unit_level(15, 9))
	battle.board._target_zoom = 2.65
	await create_timer(0.6).timeout
	if not _begin_clip(""):
		return false
	_notice("hourglass", "晴昼")
	await _shot(battle, 1.55, 3.25)
	var air = battle.renderer.atmosphere
	air.set_weather("snow", 4)
	_notice("crystal", "落雪")
	await _shot(battle, 3.0, 2.65, battle._unit_sprites[chapter.enemyUnits[2].id].global_position)
	if air.climate.snow <= 0:
		return false
	air.set_weather("rain", 3)
	_notice("hourglass", "入夜")
	var span := roundi(fps * 2.65)
	for i in span:
		var k := smoothstep(0.0, 1.0, (i + 1.0) / span)
		battle.set_lighting_cycle_progress(lerpf(10.0, 21.0, k) / 24.0)
		if not await _step():
			return false
	await _shot(battle, 1.55, 3.45, battle._unit_sprites[chapter.playerUnits[0].id].global_position)
	if air.climate.rain <= 0 or air.night < 0.5:
		return false
	await _fade_out()
	_end_clip()
	battle.queue_free()
	await process_frame
	return playing


# 用两段原声中停顿后的完整命令配合战棋底部对白，保持音频与动画原速。
func _parley(battle) -> bool:
	var binding: Dictionary = StoryBindings.load_bindings().bindings.ch03
	var data := StoryCaptionsLoader.load_for_binding(binding, ArchivePaths.data_root())
	if not data.ok:
		push_error(data.error)
		return false
	var lines := []
	for scene in data.captions.scenes:
		if scene.id in ["ch03_mid_search_village", "ch03_mid_young_paladin"]:
			var line: Dictionary = scene.lines.back().duplicate()
			var cue := "立刻放开村民" if line.speaker == "hero" else "圣裁队，列阵"
			if not cue in line.text:
				return false
			line.text = line.text.substr(line.text.find(cue))
			lines.append(line)
	if lines.size() != 2 or lines[0].speaker != "hero" or lines[1].speaker != "young_paladin":
		return false
	var hud: bool = battle._story_flow.begin_dialogue()
	var hero = battle._unit_sprites[battle.chapter.playerUnits[1].id]
	var knight = battle._unit_sprites[battle.chapter.enemyUnits[0].id]
	var center: Vector3 = hero.global_position.lerp(knight.global_position, 0.5)
	battle.board.camera.focus_position = center
	battle.board._target_zoom = 3.25
	await create_timer(0.8).timeout
	if not _begin_clip("bgm_battle_player_adv"):
		return false
	var dialogue := Overlay.new()
	dialogue.battle_mode = true
	battle.add_child(dialogue)
	dialogue.play(data.captions, {"title": "松风村", "lines": lines}, "开战")
	for i in 2:
		if i:
			dialogue._view.emit_action("dialogue.advance", {})
		var voice = dialogue._voice_player
		if not is_instance_valid(voice) or not voice.playing or dialogue._view.model.text != lines[i].text:
			return false
		var offset := 4.74 if i == 0 else 2.34
		voice.seek(offset)
		var seconds: float = voice.stream.get_length() - offset
		print("战前对白 ", dialogue._view.model.speaker, " ", lines[i].text, " @", _now())
		await _shot(battle, seconds + 0.18, 3.8 if i == 0 else 3.4, center.lerp(
			hero.global_position if i == 0 else knight.global_position, 0.48))
		if voice.playing or not dialogue._view.is_visible_in_tree():
			return false
	await _fade_out()
	_end_clip()
	dialogue.stop()
	battle._story_flow.end_dialogue(hud)
	return playing


# 复用战斗角色与技能，替换录制副本的地形、阵型。每张图有独立的首回合快照。
const BATTLES := {
	"fireball": [VILLAGE, 0, "松风村交锋"],
	"sword": ["f71a26f9-56a5-4565-bf89-3c1c467dbb9b", 1, "通商古道"],
	"bow": ["d494be62-be1b-4e06-8afd-599c62d7b5ff", 2, "黑松峡谷"],
	"rider": ["57c5b657-72a1-4508-b9ab-a8260d5459e1", 3, "风蚀荒谷"],
}


func _battle(part: String) -> bool:
	for key in BATTLES:
		if part in ["all", "combat", key] or (part == "parley" and key == "fireball"):
			if not await _encounter(key, part):
				push_error("演示失败 " + key)
				return false
	return playing


func _encounter(key: String, part: String) -> bool:
	var setup: Array = BATTLES[key]
	var chapter := _chapter(setup[0])
	if chapter.is_empty():
		return false
	var cast := chapter if key == "fireball" else _chapter(VILLAGE)
	var plans := _formation(cast)
	var plan: Array = plans[setup[1]]
	var unit: Dictionary = plan[0]
	var target: Dictionary = plan[2]
	var boss: Dictionary = cast.enemyUnits[0]
	var ally: Dictionary = cast.playerUnits[0]
	if key != "fireball":
		chapter.reinforcements = []
		chapter.victory = {"type": "rout"}
		chapter.defeat = {"type": "all_players_dead"}
		chapter.playerUnits = [unit, ally]
		chapter.enemyUnits = [target]
		target.stats.hp = 80
		target.hp = 80
		chapter.undo_limit = 3
		chapter.time_of_day = 10.5
	match key:
		"sword":
			unit.position = Vector2i(5, 13)
			plan[1] = Vector2i(10, 13)
			target.position = Vector2i(10, 12)
			ally.position = Vector2i(4, 14)
		"bow":
			unit.position = Vector2i(9, 28)
			plan[1] = Vector2i(13, 28)
			target.position = Vector2i(16, 28)
			ally.position = Vector2i(11, 26)
			unit.exp = WeaponData.exp_to_next(unit.level) - 4
		"rider":
			unit.position = Vector2i(24, 26)
			plan[1] = Vector2i(29, 26)
			target.position = Vector2i(30, 26)
			target.hp = 8
			boss.position = Vector2i(32, 25)
			chapter.playerUnits = [unit]
			chapter.enemyUnits = [boss, target]
			# 开战对白已在松风村展示，此处从天马与骑士的对决对白已读状态开始。
			chapter.battle_talk_seen = {"duels_03_1": true}
			chapter.time_of_day = 17.0
	var battle = await _open_battle(chapter)
	if not battle:
		return false
	if key == "fireball" and part in ["all", "parley"]:
		if not await _parley(battle):
			return false
		if part == "parley":
			battle.queue_free()
			await process_frame
			return playing
	var stage = battle._immersive_stage
	var entry: Callable = stage.enter_transition
	stage.set_enabled(true)
	stage.set_backdrop_scene(Backdrops.scene_index_for_id(plan[6]))
	if key != "fireball":
		stage.enter_transition = func(_event, _speed): pass
	stage.strike_scheduled.connect(func(_strike):
		if is_instance_valid(stage._fx_player):
			stage._fx_player.fx_spawned.connect(func(_sprite): effects += 1)
			stage._fx_player.fx_finished.connect(func(_sprite): completed += 1)
	, CONNECT_ONE_SHOT)
	battle.turn_director.set_anim_defaults(1.0, false)
	stage.impact_presented.connect(func(impact):
		if impact.get("hit", false):
			hits.append(impact.target_id)
			print("命中 ", impact.target_id, " @", _now()))
	stage.presentation_finished.connect(func(event, skipped):
		if not skipped:
			finished += 1
			if battle.turn.phase == &"enemy" and event.get("attacker_id") == boss.id:
				enemy_attack = true
		print("舞台结束 ", event.get("attacker_id"), " @", _now()))
	battle.turn.phase_enemy.connect(func(_turn): _notice("shield", "敌方回合"))
	var actor = battle._unit_sprites[unit.id]
	var other = battle._unit_sprites[target.id]
	battle.board.camera.focus_position = other.global_position if key == "fireball" else actor.global_position.lerp(other.global_position, 0.45)
	battle.board._target_zoom = 2.5 if key == "fireball" else 3.15
	if key == "bow":
		battle.renderer.atmosphere.set_weather("snow", 2)
	await create_timer(2.0).timeout
	if not _begin_clip("bgm_battle_player_adv"):
		return false
	if key != "fireball" and OS.has_feature("movie"):
		root.get_node("Bgm").seek({"sword":17.0, "bow":27.0, "rider":37.0}[key])
	_notice("flags", setup[2])
	print("战场 ", setup[2], " ", unit.name, " ", unit.position, "→", plan[1], " @", _now())
	if not await _action(battle, plan, key):
		return false
	if key == "rider":
		stage.enter_transition = entry
		stage.set_backdrop_scene(Backdrops.scene_index_for_id("valley_fortress"))
		if not _begin_clip(""):
			return false
		for i in range(fps * 22):
			if battle.turn.phase == &"player" and battle.turn.turn_number >= 2:
				break
			if not await _step():
				return false
		if not enemy_attack or battle.turn.turn_number < 2 or not hits.has(unit.id):
			return false
		await _shot(battle, 0.65, 2.7)
		title_at = _now()
		await _wait_seconds(1.9)
		_end_clip()
	battle.queue_free()
	await process_frame
	return playing


func _advance_to_attack(battle, plan: Array) -> bool:
	var unit: Dictionary = plan[0]
	var dest: Vector2i = plan[1]
	var actor = battle._unit_sprites[unit.id]
	var camera = battle.board.camera
	await _glide(_unit_point(battle, unit), 0.29)
	_click()
	battle._hud_select_unit(unit.id)
	battle._handoff.stop_focus()
	if not battle.current_move_range.has("%d,%d" % [dest.x, dest.y]):
		push_error("不可到达 " + str(dest))
		return false
	await _glide(battle._b2_cell_to_screen(dest.x, dest.y), 0.4)
	battle.cursor_pos = dest
	battle._update_hover_path(dest)
	battle._update_attack_preview_targets(dest)
	battle.range_overlay.update_cursor_particles(dest.x, dest.y, true)
	await _wait_seconds(0.28)
	_click()
	battle._on_tile_click(dest.x, dest.y)
	create_tween().tween_property(overlay.get_node("Pointer"), "modulate:a", 0.0, 0.17)
	for i in range(3 * fps):
		if unit.position == dest and battle.battle_ui.has_open_menu():
			break
		camera.focus_position = camera.focus_position.lerp(actor.global_position, 1.0 - exp(-7.0 / fps))
		battle.board._target_zoom = lerpf(battle.board._target_zoom, 3.8, 1.0 - exp(-4.0 / fps))
		if not await _step():
			return false
	overlay.get_node("Pointer").hide()
	if unit.position != dest or not battle.battle_ui.has_open_menu():
		return false
	print("落格 ", unit.position, " @", _now())
	_notice(plan[5], SkillData.skill_name(plan[3]))
	var menu = battle.battle_ui._menu
	menu._plan = {unit = unit, target = plan[2], skill = plan[3], gear = 0}
	menu.submit_plan()
	return true


func _rewind(battle, unit: Dictionary, origin: Vector2i) -> bool:
	var ui = battle.battle_ui
	var history = battle._action_history
	if history.entries.size() != 1 or not battle._can_rewind():
		return false
	battle._handoff.cancel()
	battle._handoff.stop_focus()
	if not _begin_clip(""):
		return false
	_notice("hourglass", "悔棋")
	var start: Vector3 = battle._unit_sprites[unit.id]._b2_cell_world(origin)
	await _shot(battle, 0.55, 3.0, start.lerp(battle._unit_sprites[unit.id].global_position, 0.5))
	if not await _press(ui.srpg_hud.get_node("%UndoButton")):
		return false
	await _wait_seconds(0.22)
	if not await _press(ui._hud.history_list.get_node_or_null("RewindLatest"), 0.42):
		return false
	await _wait_seconds(0.38)
	if not await _press(ui.get_sidebar().get_node("%RewindConfirm"), 0.36):
		return false
	overlay.get_node("Pointer").hide()
	await _wait_seconds(0.65)
	if unit.position != origin or unit.hasActed or not history.entries.is_empty() or history.rewinds_remaining != 2:
		return false
	print("悔棋完成 ", unit.position, " @", _now())
	await _shot(battle, 0.65, 3.55, start)
	await _fade_out()
	_end_clip()
	return playing


func _select_fireball(battle, plan: Array) -> bool:
	var u: Dictionary = plan[0]
	var dest: Vector2i = plan[1]
	var target: Dictionary = plan[2]
	var skill: StringName = plan[3]
	var ui = battle.battle_ui
	var actor = battle._unit_sprites[u.id]
	var other = battle._unit_sprites[target.id]
	var camera = battle.board.camera
	await _shot(battle, 1.0, 3.35, actor.global_position)
	await _glide(_unit_point(battle, u))
	_click()
	battle._hud_select_unit(u.id)
	battle._handoff.stop_focus()
	if not battle.current_move_range.has("%d,%d" % [dest.x, dest.y]):
		push_error("无法移动到 " + str(dest))
		return false
	_notice("helmet", "选择角色")
	var center: Vector3 = actor.global_position.lerp(other.global_position, 0.5)
	var tilt := create_tween().set_trans(Tween.TRANS_SINE)
	tilt.tween_property(camera, "target_elevation_radians", deg_to_rad(46), 0.65)
	await _shot(battle, 0.81, 2.95, center)
	var mid := Vector2i(13, 11)
	await _glide(battle._b2_cell_to_screen(mid.x, mid.y))
	battle._update_hover_path(mid)
	await _wait_seconds(0.28)
	await _glide(battle._b2_cell_to_screen(dest.x, dest.y))
	battle.cursor_pos = dest
	battle._update_hover_path(dest)
	battle._update_attack_preview_targets(dest)
	battle.range_overlay.update_cursor_particles(dest.x, dest.y, true)
	await _wait_seconds(0.41)
	_click()
	battle._on_tile_click(dest.x, dest.y)
	var follow := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	follow.tween_property(camera, "target_elevation_radians", deg_to_rad(30), 0.68)
	follow.tween_property(overlay.get_node("Pointer"), "modulate:a", 0.0, 0.18)
	for i in range(3 * fps):
		if u.position == dest and ui.has_open_menu():
			break
		camera.focus_position = camera.focus_position.lerp(actor.global_position, 1.0 - exp(-10.0 / fps))
		battle.board._target_zoom = lerpf(battle.board._target_zoom, 4.0, 1.0 - exp(-5.0 / fps))
		if not await _step():
			return false
	if u.position != dest or not ui.has_open_menu():
		return false
	overlay.get_node("Pointer").hide()
	center = actor.global_position.lerp(other.global_position, 0.5)
	await _shot(battle, 0.32, 3.6, center)
	var menu: Control = ui.menu_container
	var attack = menu.find_child("BattleActionAttack", true, false)
	if not attack:
		attack = menu.find_child("BattleActionSkill", true, false)
	if not await _press(attack):
		return false
	_notice("flame", "选择火球术")
	await _wait_seconds(0.10)
	current_menu = menu
	menu_at = _now()
	if not await _press(menu.find_child("PlanSkill_" + str(skill), true, false), 0.55):
		return false
	await _wait_seconds(0.15)
	if not await _press(menu.find_child("PlanWeapon_" + str(plan[4]), true, false)):
		return false
	menu_at = INF
	await _wait_seconds(0.13)
	if not ui.is_picking_skill_target() or not ui.srpg_hud.forecast.is_visible_in_tree():
		return false
	var choice = menu.find_child("AttackTarget_" + str(target.id), true, false)
	if not await _press(choice, 0.72):
		return false
	overlay.get_node("Pointer").hide()
	_notice("swords", "沉浸式战斗")
	return true


func _action(battle, plan: Array, key: String) -> bool:
	var u: Dictionary = plan[0]
	var target: Dictionary = plan[2]
	var origin: Vector2i = u.position
	var hp := int(target.hp)
	var mp := int(u.mp)
	var level := int(u.level)
	var prev := finished
	var prev_fx := completed
	if battle.turn_director.get_action_anim_options(u.id).anim_speed != 1.0:
		return false
	battle._handoff.cancel()
	if key == "fireball":
		if not await _select_fireball(battle, plan):
			return false
	elif not await _advance_to_attack(battle, plan):
		return false
	for i in range(fps * 18):
		if finished > prev:
			break
		if not await _step():
			return false
	if finished == prev or completed <= prev_fx or effects != completed:
		return false
	if key != "bow":
		_end_clip()
	var reward_seen := false
	var upgrade_seen := false
	for i in range(fps * 10):
		if battle.selected_unit.get("id") != u.id:
			break
		if key == "bow":
			var strip = battle._level_up.get_node_or_null("CombatRewards")
			if strip and strip.is_visible_in_tree() and "经验 +" in strip.text and not reward_seen:
				reward_seen = true
				print("获取经验 ", strip.text, " @", _now())
			if battle._level_up.is_playing() and not upgrade_seen:
				upgrade_seen = battle._level_up._dialogue.is_visible_in_tree()
				_notice("trophy", "角色升级")
				print("升级 ", battle._level_up._level_label.text, " @", _now())
			if not await _step():
				return false
		else:
			await process_frame
	print("结算 ", u.name, " HP ", hp, "→", target.hp, " MP ", mp, "→", u.mp, " FX ", completed, "/", effects, " @", _now())
	if battle.selected_unit.get("id") == u.id or target.hp >= hp or u.mp >= mp or not u.hasActed:
		return false
	if key == "bow":
		_end_clip()
		return reward_seen and upgrade_seen and u.level == level + 1
	if key == "sword":
		return await _rewind(battle, u, origin) and target.hp == hp and u.mp == mp
	return true


func _now() -> float:
	return frame / float(fps)


func _step() -> bool:
	if not playing or frame >= fps * 90:
		_fail("超出时长上限或采集失败")
		return false
	if walking_town != null:
		for sprite in walking_town._unit_sprites.values():
			if sprite._hp_bar != null and sprite._hp_bar.is_visible_in_tree():
				_fail("漫步血条意外显示")
				return false
	_caption()
	# Movie Maker 每次主循环都写一帧，窗口遮挡时绘制信号可能少于影片帧。
	playing = await capture_frame(false)
	return playing


func _wait_seconds(seconds: float) -> void:
	for i in roundi(seconds * fps):
		if not await _step():
			return


func _shot(scene, seconds: float, zoom: float, focus := Vector3.INF) -> void:
	var board: IsoBoard = scene.board
	var initial: Vector3 = board.camera.focus_position
	var before := board._target_zoom
	var frames := roundi(seconds * fps)
	for i in frames:
		var weight := smoothstep(0, 1, (i + 1.0) / frames)
		board._target_zoom = lerpf(before, zoom, weight)
		if focus.is_finite():
			board.camera.focus_position = initial.lerp(focus, weight)
		if not await _step():
			return


func _fade_out() -> void:
	fade_at = _now()
	await _wait_seconds(0.35)


func _notice(icon: String, label: String) -> void:
	var notice := overlay.get_node("Notice")
	notice.get_node("Icon").texture = load("res://srpg-ui-prototype/assets/ui/icon_%s.png" % icon)
	notice.get_node("Label").text = label
	notice_at = _now()


func _caption() -> void:
	var t := _now()
	if is_finite(menu_at):
		var amount := smoothstep(0, 0.36, t - menu_at)
		for panel in current_menu.get_children():
			if panel.name in [&"SrpgBattlePicker", &"SkillDetails", &"WeaponPicker"]:
				panel.pivot_offset = current_menu.size * Vector2(0.64, 0.5) - panel.position
				panel.scale = Vector2.ONE * (1.0 + 0.15 * amount)
	var notice: Panel = overlay.get_node("Notice")
	var age := t - notice_at
	var alpha := smoothstep(0, 0.22, age) * (1 - smoothstep(1.5, 1.85, age))
	notice.position = Vector2(42 * alpha, 38)
	notice.modulate.a = alpha
	notice.get_node("Line").scale.x = clampf(1.0 - age / 1.85, 0, 1)
	var fade := 1.0 - smoothstep(0, 0.38, t - clip_at)
	if is_finite(fade_at):
		fade = maxf(fade, smoothstep(0, 0.35, t - fade_at))
	if is_finite(title_at):
		var local := t - title_at
		fade = smoothstep(0, 0.45, local)
		overlay.get_node("Title").modulate.a = smoothstep(0.33, 0.65, local) * (1 - smoothstep(1.62, 1.9, local))
	overlay.get_node("Fade").modulate.a = fade
