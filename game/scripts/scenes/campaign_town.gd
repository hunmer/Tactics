## 场景只装配棋盘和角色，不启动战斗回合、敌方 AI 或结算。
extends "res://scripts/scenes/battle.gd"

signal facility_requested(action: String)
## 主角进入出入口；由冒险主界面或场景测试切换地图。
signal portal_requested(portal: Dictionary)
## 地图剧场播完（含跳过）。
signal cutscene_finished(id: String)

const Torch = preload("res://scripts/iso/torch_block.gd")
const Residents = preload("res://scripts/scenes/town_residents.gd")
const Sidequests = preload("res://scripts/campaign/town_sidequests.gd")
const TownBubblesScript = preload("res://scripts/scenes/town_bubbles.gd")
const ADJACENT := [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const Layout = preload("res://scripts/core/building_layout.gd")
const CutsceneScript = preload("res://scripts/story/cutscene_script.gd")
const CutscenePlayer = preload("res://scripts/story/cutscene_player.gd")
const TownCutsceneHost = preload("res://scripts/scenes/town_cutscene_host.gd")
const StoryBindingsScript = preload("res://scripts/story/story_bindings.gd")
const StoryCaptionsLoaderScript = preload("res://scripts/story/story_captions_loader.gd")
const FACILITIES := {
	"command": ["出城 · 选择战场", "exit"], "tower": ["出城 · 选择战场", "exit"],
	"gate": ["出城 · 选择战场", "exit"], "palisade": ["营门 · 出城", "exit"],
	"shop": ["旅行商店", "shop"], "forge": ["装备铺 · 装备管理", "inventory"],
	"tent": ["兵营 · 队伍整备", "deploy"], "drill": ["训练场 · 星盘", "skilltree"],
	"medic": ["医务帐 · 队员状态", "units"], "fire": ["营火 · 队伍", "units"],
	"handcart": ["辎重车 · 背包", "inventory"], "stores": ["补给 · 背包", "inventory"],
	"crates": ["物资箱 · 背包", "inventory"],
}

const TRACKS := {
	"bgm_prep_camp": "营地", "bgm_story_bond": "羁绊", "bgm_menu_chapter_select": "旅途",
	"": "地图原曲",
}

const Wardrobe = preload("res://ui/srpg/wardrobe_dialog.gd")
const PARTY_LIMIT := CampaignRoster.TOWN_PARTY_LIMIT
var _preview_members: Array = []
const FOLLOW_RATE := 40.0
const FOLLOW_EPSILON := 0.001 # 世界单位，放大后仍小于一个像素。
var party_roster: Array = []
var _party_enabled := false
var _followers: Array[UnitSprite3D] = []

var studio_preview := false
## 章回舞台：由剧情流程播放器创建，只演剧场，不显示漫步界面，也不接受操作。
var story_stage := false
## 舞台的常驻底部对话框（story_captions_overlay，staged）。为空时台词按普通剧场显示。
var story_dialogue: Node = null
## 对话框占去画面下部，镜头焦点上移到剩余区域的中央。
const STAGE_FOCUS_LIFT := 0.15
var dialogue_mount: Callable
var input_blocked: Callable
var _follow_actor := true
var _follow_velocity := Vector3.ZERO
var _homes := {}
var _camp_guests := {}
var _present_residents := []
var _invited := ""
var _portrait_origins := {}
var _waits := {}
var _target_npc := {}
## 每名居民已交谈次数：轮播其 .talk 组台词。
var _talk_counts := {}
var _talking := false
var _preview_quests := {}
var _greeting := AudioStreamPlayer.new()
var _ambience := preload("res://scripts/audio/town_ambience.gd").new()
var _wander_rng := RandomNumberGenerator.new()
var hero: Dictionary
var actor: UnitSprite3D
var _lantern: OmniLight3D
var _lantern_energy := Torch.DEFAULT_LIGHT_ENERGY
var _weather_levels := {}
var moving := false
var _route: Array = []
var _paused_mount := ""
var _hover_cells := {}
var _roofs := {}
var _highest_roof := 0
var nearby := {}
var _facilities: Array[Dictionary] = []
## 可用出入口（chapter.portals 中目标可达的部分）。portal_open(map_id) 由宿主注入；
## 未注入或目标没有随战役发布时，该入口不显示。
var portal_open: Callable
## 从别的地图走进来时的落脚格；(-1, -1) 表示用地图自带的主角位置。
var arrival_cell := Vector2i(-1, -1)
var _portals: Array[Dictionary] = []
var _target_portal := {}
var _hint: Label
var _notice_timer: Tween
var _tracker: SrpgFrame
var _cinematic := false
var _letterbox: Control
var _bars_tween: Tween
var _hidden_hud: Array[CanvasItem] = []
var _track_index := -1
var _bubbles: TownBubblesScript
var _markers := preload("res://scripts/scenes/town_markers.gd").new()
## 地图剧场：chapter.cutscenes（battlefield_loader 已规范化）。演出期间 _staging
## 屏蔽漫步输入、NPC 闲逛与气泡调度；镜头跟随目标可切到任意演员。
var _staging := false
var _follow_target: UnitSprite3D = null
var _cutscene_player: CutscenePlayer = null
## >= 0 时剧场气泡台词显示完整后自动推进（秒）；-1 = 等玩家点击。
var cutscene_auto_advance := -1.0


func set_lighting_cycle_progress(progress: float) -> void:
	super.set_lighting_cycle_progress(progress)
	if is_instance_valid(_lantern):
		_sync_lantern()


func _sync_lantern() -> void:
	var night := SunlightSystemScript.night_amount_for_progress(_lighting_progress)
	_lantern.light_energy = _lantern_energy * night
	_lantern.visible = _lantern.light_energy > 0.0


func _ready() -> void:
	# 精灵更新动作帧后再校正立绘脚点。
	process_priority = 1
	set_process_unhandled_input(studio_preview)
	visibility_changed.connect(_reset_pan)
	hero = chapter.playerUnits[0]
	if party_roster.is_empty():
		var initial := BattlefieldLoaderScript.initial_units(chapter)
		party_roster = initial.get("units", chapter.playerUnits).slice(1)
		if studio_preview:
			_build_preview_members()
	else:
		# 存档使用独立的队员 ID。只有“队长”占位的场景由首位存活队员带队。
		var index := party_roster.find_custom(func(u): return u.get("townLeader", false) and not u.get("isDead", false))
		_party_enabled = index >= 0
		for field in ["characterId", "assetId", "name"]:
			if index >= 0 or str(hero.get(field, "")).is_empty():
				continue
			index = party_roster.find_custom(func(member): return member.get(field) == hero[field] and not member.get("isDead", false))
			if index >= 0:
				break
		if index < 0 and hero.get("name") == "队长":
			index = party_roster.find_custom(func(member): return not member.get("isDead", false))
		if index >= 0:
			_apply_look(hero, party_roster[index])
			party_roster.remove_at(index)
	var configured := party_roster.any(func(u): return u.has("townFollow"))
	party_roster = CampaignRoster.town_followers(party_roster, not configured)
	_party_enabled = _party_enabled and not party_roster.is_empty()
	chapter.playerUnits = [hero]
	_configure_battle_grid()
	_place_arrival()
	if chapter.get("indoor", false) and arrival_cell != Vector2i(-1, -1):
		Sfx.play(&"door")
	_setup_b2_render()
	_sprites.show_idle_weapons = false
	# 漫步时从东侧看主街，向北上楼在屏幕上向右移动。仅启用街景的地图使用此角度。
	board.camera.street_yaw_radians = PI * 0.5
	range_overlay.create_cursor_particles()
	_build_hover_cells()
	if renderer.stream != null:
		renderer.building_loaded.connect(_register_roof)
	_spawn_leader()
	# 地图保留访客模板，供日志、剧场和旧发布版本按原角色 ID 查找。
	var residents: Array = chapter.get("npcUnits", [])
	var camp: bool = chapter.get("id") == "pinebrook_camp_56" and residents.any(
		func(n): return n.get("assetId") == "npc_quartermaster")
	for npc: Dictionary in residents:
		if npc.get("isDead", false):
			continue
		var asset := str(npc.get("assetId", ""))
		if camp and asset in Residents.GUESTS:
			_camp_guests[asset] = {"unit": npc, "home": npc.position}
		elif not camp or asset not in Residents.RELOCATED:
			_spawn_resident(npc)
	_track_portrait(actor)
	_greeting.bus = &"Effects"
	add_child(_greeting)
	add_child(_ambience)
	_ambience.setup(chapter)
	visibility_changed.connect(_ambience.stop)
	board.camera.focus_position = actor.global_position
	# 自由漫步对白气泡：时序由 poll_movement 统一驱动（campaign 主界面轮询 /
	# 预览 _process），不另挂计时器避免双计时；交谈互斥见 _talk 的 interrupt。
	_bubbles = TownBubblesScript.new()
	_bubbles.name = "TownBubbles"
	_bubbles.setup(self)
	add_child(_bubbles)
	_markers.camera = board.camera
	_markers.bubble = _bubbles._bubble
	_markers.z_index = 49
	add_child(_markers)
	_setup_portals()
	_refresh_markers()
	var assets: Dictionary = chapter.get("user_assets", {})
	for entry: Dictionary in chapter.get("buildings", []):
		var descriptor: Dictionary = assets.get(entry.asset_id, {})
		for tag in descriptor.get("tags", []):
			if FACILITIES.has(tag):
				var service: Array = FACILITIES[tag]
				_facilities.append({"cells": Layout.occupied_cells(entry, assets), "label": service[0], "action": service[1]})
				break
	var panel := preload("res://ui/layouts/town_hint.tscn").instantiate()
	add_child(panel)
	_hint = panel.get_node("%Hint")
	Bindings.watch(_hint, _update_hint)
	var notice := preload("res://ui/layouts/battle_toast.tscn").instantiate() as Label
	add_child(notice)
	notice.hide()
	_setup_environment_controls()
	_letterbox = preload("res://ui/layouts/town_letterbox.tscn").instantiate()
	add_child(_letterbox)
	var fit_bars := func() -> void: _letterbox.size = get_viewport_rect().size
	get_viewport().size_changed.connect(fit_bars)
	fit_bars.call()
	_letterbox.get_node("Top").anchor_bottom = 0.0
	_letterbox.get_node("Bottom").anchor_top = 1.0
	_letterbox.hide()
	if story_stage:
		for item in [panel, $EnvironmentControls, _bubbles, _markers]:
			item.hide()
	else:
		_setup_shortcuts()
	if not story_stage and not studio_preview:
		_tracker = preload("res://ui/layouts/town_tracker.tscn").instantiate()
		add_child(_tracker)
		var margin := _tracker.get_node("Margin") as MarginContainer
		margin.minimum_size_changed.connect(func(): _tracker.size.y = margin.get_combined_minimum_size().y)
		get_node("/root/CampaignSession").changed.connect(_refresh_tracker)
		_refresh_tracker("loaded")
	if studio_preview:
		var requested := CmdArgs.get_string("cutscene", "")
		# 经出入口换图后不重播启动参数指定的剧场。
		if not requested.is_empty() and arrival_cell == Vector2i(-1, -1):
			play_cutscene.call_deferred(requested, int(chapter.get("previewStartStep", 0)))


func _spawns_ambient_animals() -> bool:
	return not story_stage


func _set_cinematic(enabled: bool) -> void:
	if enabled == _cinematic:
		return
	_cinematic = enabled
	if enabled:
		$BattleToast.hide()
		for item in [$TownHint, $EnvironmentControls, _bubbles, _markers,
				get_node_or_null("LeftShortcuts"), get_node_or_null("RightShortcuts")]:
			if item != null and item.visible:
				_hidden_hud.append(item)
				item.hide()
		if _tracker != null:
			_tracker.hide()
	else:
		for item in _hidden_hud:
			item.show()
		_hidden_hud.clear()
		if _tracker != null:
			_refresh_tracker("loaded")
	_draw_route()
	if _bars_tween:
		_bars_tween.kill()
	_letterbox.show()
	_bars_tween = create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_bars_tween.tween_property(_letterbox.get_node("Top"), "anchor_bottom", 0.16 if enabled else 0.0, 0.28)
	_bars_tween.tween_property(_letterbox.get_node("Bottom"), "anchor_top", 0.84 if enabled else 1.0, 0.28)
	if not enabled:
		_bars_tween.chain().tween_callback(_letterbox.hide)


func _refresh_tracker(reason: String) -> void:
	if reason not in ["sidequest", "loaded", "created", "left"]:
		return
	var context: Dictionary = get_node("/root/CampaignSession").town_quest_context()
	if not _talking and not _camp_guests.is_empty() and reason in ["sidequest", "loaded"]:
		_refresh_markers()
	var id: String = context.get("tracked_quest", "")
	_tracker.visible = not _cinematic and not id.is_empty()
	if id.is_empty():
		return
	var quest: Dictionary = Sidequests.QUESTS[id]
	_tracker.get_node("%Title").text = "◆ " + quest.title
	_tracker.get_node("%Goal").text = quest.goal
	_tracker.get_node("%Progress").text = Sidequests.progress(id, context.records[id], true)
	_tracker.size.y = _tracker.get_node("Margin").get_combined_minimum_size().y


func _setup_environment_controls() -> void:
	var panel := preload("res://ui/layouts/town_environment.tscn").instantiate() as PanelContainer
	add_child(panel)
	var row := panel.get_node("Rows/Row")
	var indoor: bool = chapter.get("indoor", false)
	if indoor:
		for control in ["Time", "Clock"]:
			row.get_node(control).hide()
	row.get_node("Cinematic").pressed.connect(_set_cinematic.bind(true))
	for mode in CutsceneScript.WEATHERS:
		var button := row.get_node(mode) as Button
		button.visible = not indoor
		button.pressed.connect(func(): set_weather(mode, _weather_levels.get(mode, CutsceneScript.DEFAULT_WEATHER_LEVEL)))
	var level := panel.get_node("Rows/Lantern/WeatherLevel/Slider") as HSlider
	level.value_changed.connect(func(value: float): set_weather(renderer.atmosphere.weather, int(value)))
	_sync_weather_controls()
	var clock := row.get_node("Clock") as Label
	var slider := row.get_node("Time") as HSlider
	slider.value = roundi(_lighting_progress * 1440.0)
	var fade := row.get_node("BuildingFade") as CheckButton
	fade.button_pressed = renderer.building_fade_enabled
	fade.toggled.connect(func(enabled: bool): renderer.building_fade_enabled = enabled)
	var update_clock := func(minutes: float) -> void:
		clock.text = "时间  %02d:%02d" % [floori(minutes / 60.0), int(minutes) % 60]
		set_lighting_cycle_progress(minutes / 1440.0)
	slider.value_changed.connect(update_clock)
	update_clock.call(slider.value)
	_bind_lantern_controls(panel.get_node("Rows/Lantern"))
	var layout := func() -> void:
		var viewport_size := get_viewport_rect().size
		panel.position = Vector2((viewport_size.x - panel.size.x) * 0.5, viewport_size.y - panel.size.y - 18).round()
	panel.resized.connect(layout)
	get_viewport().size_changed.connect(layout)
	panel.reset_size()
	layout.call()


func set_weather(mode: String, level: int = CutsceneScript.DEFAULT_WEATHER_LEVEL) -> void:
	renderer.atmosphere.set_weather(mode, level)
	_sync_weather_controls()


## 地图和剧场指定的等级也会成为本场景下次手动切换时的默认值。
func _sync_weather_controls() -> void:
	var atmosphere: Node3D = renderer.atmosphere
	var button := $EnvironmentControls/Rows/Row.get_node(atmosphere.weather) as Button
	button.button_pressed = true
	var controls := $EnvironmentControls/Rows/Lantern/WeatherLevel as HBoxContainer
	controls.visible = not chapter.get("indoor", false) and atmosphere.weather in CutsceneScript.LEVELED_WEATHERS
	if controls.visible:
		_weather_levels[atmosphere.weather] = atmosphere.weather_level
		controls.get_node("Slider").set_value_no_signal(atmosphere.weather_level)
		controls.get_node("Caption").text = "%s %d 级" % [button.text, atmosphere.weather_level]


func _bind_lantern_controls(row: HBoxContainer) -> void:
	var color := row.get_node("Color") as ColorPickerButton
	color.color = _lantern.light_color
	color.color_changed.connect(func(value: Color): _lantern.light_color = value)
	var energy := _light_slider(row, "Energy", _lantern_energy)
	energy.value_changed.connect(func(value: float):
		_lantern_energy = value
		_sync_lantern())
	var radius := _light_slider(row, "Range", _lantern.omni_range)
	radius.value_changed.connect(func(value: float): _lantern.omni_range = value)
	row.get_node("Reset").pressed.connect(func():
		energy.value = Torch.DEFAULT_LIGHT_ENERGY
		radius.value = Torch.DEFAULT_LIGHT_RANGE
		color.color = Torch.DEFAULT_LIGHT_COLOR
		_lantern.light_color = color.color)


func _light_slider(row: HBoxContainer, key: String, initial: float) -> HSlider:
	var label := row.get_node(key + "Label") as Label
	var caption := label.text
	var slider := row.get_node(key) as HSlider
	slider.value = initial
	var update := func(value: float): label.text = "%s %.1f" % [caption, value]
	slider.value_changed.connect(update)
	update.call(initial)
	return slider


func _reset_pan() -> void:
	_controls.cancel_pan()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_reset_pan()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _talking or _staging or (input_blocked.is_valid() and input_blocked.call()):
		_reset_pan()
		return
	if $TownHint.visible:
		if Bindings.pressed(event, "cancel"):
			$TownHint.hide()
			get_viewport().set_input_as_handled()
		elif event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
			get_viewport().set_input_as_handled()
		return
	if event is not InputEventMouseMotion:
		get_node("/root/Settings").track_device(event)
	if not has_node("Wardrobe"):
		if Bindings.pressed(event, "cinematic") or (_cinematic and Bindings.pressed(event, "cancel")):
			_set_cinematic(not _cinematic)
			get_viewport().set_input_as_handled()
			return
		if _cinematic and not Bindings.first(event, ["journal", "town_menu", "outfit"]).is_empty():
			_set_cinematic(false)
	if event is InputEventGesture or (event is InputEventMouseButton and event.ctrl_pressed \
			and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]):
		# 环境滑条和快捷按钮优先接收各自的滚动输入。
		var hovered := get_viewport().gui_get_hovered_control()
		if hovered == null or not is_ancestor_of(hovered):
			_controls.handle_map_zoom(event, _follow_actor)
		return
	var action := Bindings.first(event, ["projection", "rotate_left", "rotate_right", "party", "costume", "outfit", "mount"])
	if not action.is_empty():
		var shifted: bool = event is InputEventKey and event.shift_pressed
		if action == "mount":
			if shifted or has_node("Wardrobe"):
				return
			get_viewport().set_input_as_handled()
			_toggle_town_mount()
		elif action == "outfit":
			if shifted:
				return
			get_viewport().set_input_as_handled()
			cancel_route()
			if studio_preview:
				var dialog := Wardrobe.new()
				add_child(dialog)
				dialog.studio_preview = true
				dialog.require_flight = requires_flight()
				dialog.open(_preview_members, hero.rosterId, hero.rosterId, _apply_preview)
			else:
				facility_requested.emit("wardrobe")
		elif action == "costume":
			if shifted or (event is InputEventKey and event.ctrl_pressed) or not _can_toggle_outfit():
				return
			get_viewport().set_input_as_handled()
			if hero.has("rosterId") and not studio_preview:
				facility_requested.emit("outfit")
			else:
				hero.jobOutfit = not hero.get("jobOutfit", false)
				hero.erase("outfitId")
				for member in _preview_members:
					if member.id == hero.rosterId:
						member.jobOutfit = hero.jobOutfit
						member.erase("outfitId")
				actor.refresh_outfit()
				_update_hint()
		elif action == "party":
			_party_enabled = not _party_enabled and not party_roster.is_empty()
			if not _party_enabled:
				_trim_followers(0)
			_update_hint()
			get_viewport().set_input_as_handled()
		elif action == "projection":
			# 漫步切换投影只换机位，保留当前跟随或手动平移的焦点。
			var focus: Vector3 = board.camera.focus_position
			_toggle_map_projection()
			board.camera.focus_position = focus
			_update_hint()
		else:
			_rotate_camera(-1 if action == "rotate_left" else 1)
			get_viewport().set_input_as_handled()
		return
	# 在 GUI 前截获，避免空格触发有焦点的快捷按钮，左键触发寻路。
	if event.is_action("tactics_pan", true):
		_controls.space_pan_active = event.is_action_pressed("tactics_pan", true, true)
		if not _controls.space_pan_active:
			_controls.panning = false
	elif _controls.space_pan_active and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_controls.panning = event.pressed
	elif _controls.panning and event is InputEventMouseMotion:
		_follow_actor = false
		_follow_velocity = Vector3.ZERO
		board.pan(event.relative.x, event.relative.y, event.position - event.relative)
	else:
		return
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _talking or _staging or (input_blocked.is_valid() and input_blocked.call()):
		return
	var direction := Bindings.first(event, Bindings.DIRECTIONS.keys())
	if Bindings.pressed(event, "cancel"):
		get_tree().quit()
	elif Bindings.pressed(event, "interact"):
		interact()
	elif not direction.is_empty():
		step(Bindings.DIRECTIONS[direction], Input.is_action_pressed("tactics_speed"))
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		walk_to_screen(event.position)


func _setup_shortcuts() -> void:
	var available := {"journal": "任务日志（J）", "evolution": "角色进化 · 查看进化路线与熟练度要求"}
	for facility in _facilities:
		if facility.action in ["units", "deploy", "inventory"]:
			available.deploy = "整备 · 查看队员与背包"
		else:
			available[facility.action] = facility.label
	# 城镇是 Node2D，保留左右栏的直属路径并用视口尺寸适配锚点。
	var layout := preload("res://ui/layouts/town_shortcuts.tscn").instantiate()
	for column: VBoxContainer in layout.get_children():
		var anchor := column.anchor_left
		var inset := column.offset_left
		layout.remove_child(column)
		add_child(column)
		var fit := func() -> void:
			var viewport_size := get_viewport_rect().size
			column.position.x = viewport_size.x * anchor + inset
			column.size.y = viewport_size.y
		fit.call()
		get_viewport().size_changed.connect(fit)
		for button: Button in column.get_children():
			var action := str(button.name)
			if action == "help":
				button.pressed.connect(func():
					cancel_route()
					_reset_pan()
					$TownHint.move_to_front()
					$TownHint.show())
			elif action == "environment":
				button.toggled.connect($EnvironmentControls.set_visible)
			elif studio_preview:
				button.free()
			elif action == "music":
				button.pressed.connect(_cycle_music.bind(button))
			elif available.has(action):
				button.tooltip_text = available[action]
				button.pressed.connect(_use_shortcut.bind(action))
			else:
				button.free()
	layout.free()


func _use_shortcut(action: String) -> void:
	_set_cinematic(false)
	cancel_route()
	facility_requested.emit(action)


func _cycle_music(button: Button) -> void:
	var tracks := TRACKS.keys()
	var original := String(chapter.get("bgm", ""))
	tracks.erase(original if not original.is_empty() else "bgm_menu_main")
	_track_index = (_track_index + 1) % tracks.size()
	var track: String = tracks[_track_index]
	if track.is_empty() and original.is_empty():
		_restore_battle_bgm()
	elif not _apply_battle_bgm(original if track.is_empty() else track):
		button.tooltip_text = "曲目不可用，点击切换下一首"
		return
	button.text = TRACKS[track]
	button.tooltip_text = "正在播放：%s · 点击切换下一首" % button.text


func requires_flight() -> bool:
	return actor.rides_wyvern() and _hover_cells.has(hero.position)


func _toggle_town_mount() -> void:
	if moving:
		return
	cancel_route()
	_update_hint()
	if requires_flight():
		_show_notice("请先飞到空地再下坐骑")
		return
	var mount := Wardrobe.Riding.selected(hero)
	if mount.is_empty() and _paused_mount.is_empty():
		_show_notice("请先按 %s 选择坐骑" % Bindings.label("outfit"))
		return
	# 仅切换当前漫步形象，保留队伍里装备的坐骑和自定义角色素材。
	var member := hero.duplicate()
	member.id = hero.get("rosterId", hero.id)
	if studio_preview:
		for source: Dictionary in _preview_members:
			if source.id == member.id:
				member = source.duplicate()
				break
	member.mountId = _paused_mount
	_paused_mount = mount
	refresh_party([member])


func _can_toggle_outfit() -> bool:
	return FreeCharacterSheet.can_dress(hero) and FreeCharacterSheet.Outfits.JOBS.has(hero.classId)


func _show_notice(message: String) -> void:
	if story_stage or _cinematic:
		return
	if _notice_timer:
		_notice_timer.kill()
	$BattleToast.text = message
	$BattleToast.show()
	_notice_timer = create_tween()
	_notice_timer.tween_interval(2.0)
	_notice_timer.tween_callback($BattleToast.hide)


func _update_hint() -> void:
	if story_stage:
		return
	nearby = {}
	var best := 4
	for facility in ([] if studio_preview else _facilities):
		for cell: Vector2i in facility.cells:
			var delta_cell: Vector2i = (cell - hero.position).abs()
			var distance := delta_cell.x + delta_cell.y
			if distance < best:
				best = distance
				nearby = facility
	for direction: Vector2i in ADJACENT:
		var cell: Vector2i = hero.position + direction
		var npc := grid.unit_at(cell.x, cell.y)
		if npc.get("id") in _homes:
			var trade := " · 商店" if str(npc.get("assetId", "")) in Residents.VENDORS else ""
			nearby = {"npc": npc, "label": "交谈 · %s%s" % [npc.name, trade]}
			break
	# 门口优先于附近设施；与居民相邻时，站到门口格上才优先进门。
	for portal in _portals:
		var gap := GridSystem.distance(hero.position, portal.cell)
		if gap == 0 or (gap == 1 and not nearby.has("npc")):
			nearby = {"portal": portal, "label": portal.label}
			if gap == 0:
				break
	var key := Bindings.label("interact")
	# 序列帧自带 E 字样，改键或手柄沿用下方的实际按键提示。
	_markers.prompt_target = _unit_sprites.get(nearby.npc.id) if nearby.has("npc") and key == "E" else null
	var prompt := key + "  " + ("靠近居民交谈" if nearby.is_empty() else str(nearby.label))
	var view := "透视" if board.camera.map_perspective else "正交"
	var movement := "左杆 / 十字键" if Bindings.using_pad else "点击 / " + "".join(["up", "left", "down", "right"].map(func(id): return Bindings.label(id)))
	_hint.text = "%s\n%s 移动  ·  %s 奔跑  ·  %s %s\n%s\n%s/%s 旋转  ·  %s 切换视角（当前%s）" % [
		chapter.name, movement, Bindings.label("speed"), Bindings.label("cancel"), "退出" if studio_preview else "菜单",
		prompt, Bindings.label("rotate_left"), Bindings.label("rotate_right"), Bindings.label("projection"), view]
	if not Bindings.using_pad:
		_hint.text += "\n%s + 左键拖拽  ·  捏合 / Ctrl + 滚轮缩放" % Bindings.label("pan")
	_hint.text += "\n%s 换装与队列  ·  %s 队伍跟随（%s）" % [Bindings.label("outfit"), Bindings.label("party"), "无队员" if party_roster.is_empty() else ("开" if _party_enabled else "关")]
	if actor.is_riding() or not _paused_mount.is_empty():
		_hint.text += "\n%s " % Bindings.label("mount") + ("下坐骑" if actor.is_riding() else "上坐骑")
	if _can_toggle_outfit():
		_hint.text += "  ·  %s " % Bindings.label("costume") + ("换回原皮" if hero.get("jobOutfit", false) else "换职业皮")


func _spawn_resident(npc: Dictionary) -> void:
	_present_residents.append(npc)
	_homes[npc.id] = npc.position
	_waits[npc.id] = _wander_rng.randf_range(1.5, 6.0)
	grid.place_unit(npc, npc.position.x, npc.position.y)
	_sprites.spawn(npc)
	var npc_sprite := _unit_sprites.get(npc.get(&"id", &"")) as UnitSprite3D
	if npc_sprite != null:
		npc_sprite.strolling = true
		npc_sprite.show_profession_icon = false
		npc_sprite.update_state()
		npc_sprite.set_persistent_bar_visible(false)
		_track_portrait(npc_sprite)


func _sync_guests(context: Dictionary, cast := {}) -> void:
	if _camp_guests.is_empty():
		return
	var lamp: Dictionary = context.get("records", {}).get("13", {})
	for asset: String in _camp_guests:
		var guest: Dictionary = _camp_guests[asset]
		var npc: Dictionary = guest.unit
		var wanted: bool = asset == _invited or npc.name in cast.values()
		if lamp.get("state") == "active":
			if asset == "npc_lantern_elder":
				wanted = true
			elif asset in Sidequests.SUPPLIES and not lamp.has(Sidequests.SUPPLIES[asset][0]):
				wanted = true
		if wanted == _homes.has(npc.id):
			continue
		if wanted:
			var home: Vector2i = guest.home
			for offset: Vector2i in [Vector2i.ZERO] + ADJACENT:
				var cell := home + offset
				if _free_cell(cell) and not _followers.any(func(f): return f.unit.position == cell):
					npc.position = cell
					_spawn_resident(npc)
					break
		else:
			var sprite: UnitSprite3D = _unit_sprites[npc.id]
			if _markers.prompt_target == sprite:
				_markers.prompt_target = null
			_portrait_origins.erase(sprite)
			_unit_sprites.erase(npc.id)
			_present_residents.erase(npc)
			_homes.erase(npc.id)
			_waits.erase(npc.id)
			grid.remove_unit(npc)
			npc.isDead = false
			npc.position = guest.home
			sprite.queue_free()


func _invite_guest(context: Dictionary) -> void:
	var choices := Sidequests.visitor_choices(context, _camp_guests)
	if not _invited.is_empty():
		choices.append({"id": "dismiss", "label": "结束本次会面"})
	var message := "请选择委托。新访客会替换上一次邀请的人。" if not choices.is_empty() else "目前没有可以邀请的委托人。"
	var choice: String = await _conversation("军需书记官", message, "", choices).chosen
	if choice == "dismiss":
		_invited = ""
	elif choice in Sidequests.QUESTS:
		_invited = Sidequests.QUESTS[choice].npc
	_refresh_markers()
	if choice in Sidequests.QUESTS:
		var npc: Dictionary = _camp_guests[_invited].unit
		var line := "%s在%s等你。" % [npc.name, Residents.GUESTS[_invited]]
		if not _homes.has(npc.id):
			line = "会面地点被占用，请稍后再邀请。"
		await _conversation("军需书记官", line).chosen


func _wander(delta: float) -> void:
	for id in _homes:
		if grid.units[id].get("assetId") in _camp_guests:
			continue
		_waits[id] -= delta
		if _waits[id] > 0:
			continue
		_waits[id] = _wander_rng.randf_range(3.0, 7.0)
		var npc: Dictionary = grid.units[id]
		if id == _target_npc.get("id") or GridSystem.distance(npc.position, hero.position) <= 1:
			continue
		var options: Array[Vector2i] = []
		for direction: Vector2i in ADJACENT:
			var cell: Vector2i = npc.position + direction
			if _portals.any(func(p): return p.cell == cell):
				continue
			if GridSystem.distance(cell, _homes[id]) > 2 or cell in _route or _followers.any(func(member): return member.unit.position == cell):
				continue
			if GridSystem.distance(cell, hero.position) <= 1 or not _free_cell(cell) or not _can_cross(npc.position, cell):
				continue
			options.append(cell)
		if options.is_empty():
			continue
		var next := options[_wander_rng.randi_range(0, options.size() - 1)]
		grid.place_unit(npc, next.x, next.y)
		var sprite: UnitSprite3D = _unit_sprites[id]
		sprite.move_along_path([next], func(): pass)


func _build_hover_cells() -> void:
	for y in grid.height:
		for x in grid.width:
			if not grid.can_stand(x, y) or chapter.map[y][x] == &"water":
				_hover_cells[Vector2i(x, y)] = true
	for entry: Dictionary in chapter.get("buildings", []):
		_register_roof(entry)


func _register_roof(entry: Dictionary) -> void:
	var roof: int = renderer.roof_level(entry)
	_highest_roof = maxi(_highest_roof, roof)
	for cell in Layout.occupied_cells(entry, chapter.get("user_assets", {})):
		_roofs[cell] = maxi(roof, _roofs.get(cell, 0))
		_hover_cells[cell] = true


func _flight_cell(cell: Vector2i) -> bool:
	return grid.in_bounds(cell.x, cell.y) and grid.unit_at(cell.x, cell.y).is_empty()


func _free_cell(cell: Vector2i) -> bool:
	return grid.can_stand(cell.x, cell.y) and chapter.map[cell.y][cell.x] != &"water" \
		and grid.unit_at(cell.x, cell.y).is_empty()


## 每步最多升降一层，按角色脚下的实际顶面计算。
func _can_cross(origin: Vector2i, target: Vector2i) -> bool:
	return absi(renderer.visual_top_level(origin.x, origin.y) - renderer.visual_top_level(target.x, target.y)) <= 1


func _walking_path(goal: Vector2i) -> Array:
	if actor.rides_wyvern():
		return grid.find_path(hero.position, goal, &"town_flight", grid.width * grid.height)
	return grid.find_path(hero.position, goal, &"foot", grid.width * grid.height, true, _can_cross)


func _approach(npc: Dictionary) -> void:
	if GridSystem.distance(hero.position, npc.position) == 1:
		if moving:
			_target_npc = npc
		else:
			_talk(npc)
		return
	for direction: Vector2i in ADJACENT:
		var cell: Vector2i = npc.position + direction
		if not _free_cell(cell):
			continue
		var path := _walking_path(cell)
		if not path.is_empty() and (_route.is_empty() or path.size() < _route.size()):
			_route = path
	if _route.is_empty():
		_show_notice("无法靠近")
		return
	_target_npc = npc
	_draw_route()


func _talk(npc: Dictionary) -> void:
	if moving or _talking or GridSystem.distance(hero.position, npc.position) != 1:
		return
	_set_cinematic(false)
	cancel_route()
	_talking = true
	_bubbles.interrupt()
	var asset_id := str(npc.get("assetId", ""))
	var trade_label := ""
	if asset_id in Residents.VENDORS:
		trade_label = "查看货架" if studio_preview else "买卖物品"
	var npc_id: Variant = npc.get("id")
	var text := Residents.talk_line(chapter, npc, int(_talk_counts.get(npc_id, 0)))
	_talk_counts[npc_id] = int(_talk_counts.get(npc_id, 0)) + 1
	_greeting.stream = Residents.greeting_audio(chapter, asset_id)
	if _greeting.stream != null:
		_greeting.play()
	var context := _quest_context()
	var options := []
	if not context.is_empty():
		options = Sidequests.options(asset_id, context.records, context.chapter)
		if asset_id == "npc_quartermaster" and not _camp_guests.is_empty():
			options.push_front({"id": "invite", "label": "查看委托 · 邀请访客"})
	var supports: Array = [] if studio_preview else get_node("/root/CampaignSession").available_supports()
	if not supports.is_empty():
		options.append({"id": "supports", "label": "支援会话（%d）" % supports.size()})
	var dialog = _conversation(npc.name, text, trade_label, options)
	var choice: String = await dialog.chosen
	_greeting.stop()
	if choice == "shop" and studio_preview:
		await _conversation("营地商店", Residents.preview_stock()).chosen
	elif choice == "supports":
		await _support_dialogue(supports)
	elif choice == "invite":
		await _invite_guest(context)
	elif choice == "journal":
		await _conversation("委托簿", Sidequests.journal(context.records)).chosen
	elif choice in Sidequests.QUESTS or choice == "supply":
		await _quest_dialogue(npc.name, asset_id, choice, context)
		if choice in Sidequests.QUESTS and asset_id == _invited:
			_invited = ""
		_refresh_markers()
	_talking = false
	if choice == "shop" and not studio_preview:
		facility_requested.emit("shop")


func _support_dialogue(supports: Array) -> void:
	var index := 0
	while true:
		var scene: Dictionary = supports[index]
		var choices := [{"id": "play", "label": "开始会话"}]
		if supports.size() > 1:
			choices.append({"id": "next", "label": "下一组"})
		var choice: String = await _conversation("支援会话", scene.label, "", choices).chosen
		if choice == "next":
			index = (index + 1) % supports.size()
			continue
		if choice != "play":
			return
		var history: Array[Dictionary] = []
		for line: Dictionary in scene.lines:
			if await _conversation(scene.names[line.speaker], line.text, "", [], line.speaker, history).chosen != "advance":
				return
		if not get_node("/root/CampaignSession").finish_support(scene.id):
			await _conversation("支援会话", "进度保存失败，请重试。").chosen
		return


func _refresh_markers() -> void:
	var context := _quest_context()
	if not _staging:
		_sync_guests(context)
	_markers.refresh(_unit_sprites, _present_residents, context)
	if context.is_empty() or _camp_guests.is_empty():
		return
	for option in Sidequests.visitor_choices(context, _camp_guests):
		if not context.records.has(option.id):
			for npc: Dictionary in _present_residents:
				if npc.get("assetId") == "npc_quartermaster":
					_markers.icons[_unit_sprites[npc.id]] = _markers.QUEST
					return


func _quest_context() -> Dictionary:
	if str(chapter.get("id", "")) != "pinebrook_camp_56":
		return {}
	if studio_preview:
		return {"chapter": 0, "records": _preview_quests}
	return get_node("/root/CampaignSession").town_quest_context()


func _quest_dialogue(speaker: String, asset_id: String, id: String, context: Dictionary) -> void:
	var action := "collect"
	if id != "supply":
		var detail := Sidequests.detail(id, context.records)
		var title := "《%s》" % Sidequests.QUESTS[id].title
		if not context.records.has(id):
			action = await _quest_popup(id, title, detail.text, true).chosen
		else:
			action = await _conversation(title, detail.text, "", detail.choices).chosen
		if action == "cancel":
			return
	var text: String
	if studio_preview:
		text = Sidequests.apply(_preview_quests, 0, asset_id, id, action)
		text += "\n（地图预览，不写入冒险档案）"
	else:
		text = get_node("/root/CampaignSession").town_quest_action(asset_id, id, action)
	if action == "accept" and text.begins_with("已接下《") and text.contains("\n"):
		var lines := text.split("\n", true, 1)
		await _quest_popup(id, lines[0].trim_suffix("。"), lines[1], false).chosen
	elif action == "shelter" and _quest_context().records[id].get("sheltered", false):
		await _quest_dialogue(speaker, asset_id, id, _quest_context())
	else:
		await _conversation(speaker, text).chosen


func _conversation(speaker: String, text: String, trade_label := "", options := [], speaker_id := "", history: Array[Dictionary] = []):
	var dialog := preload("res://scripts/scenes/town_dialogue.gd").new()
	_mount_dialog(dialog)
	dialog.history_lines = history
	dialog.present(chapter.name, speaker, text, trade_label, options, speaker_id)
	return dialog


func _quest_popup(id: String, title: String, text: String, offer: bool):
	var dialog := preload("res://ui/layouts/town_quest_dialog.tscn").instantiate()
	_mount_dialog(dialog)
	dialog.present(title, text, offer, id)
	return dialog


func _mount_dialog(dialog: Control) -> void:
	if dialogue_mount.is_valid():
		dialogue_mount.call(dialog)
	else:
		var layer := CanvasLayer.new()
		add_child(layer)
		layer.add_child(dialog)
		dialog.chosen.connect(func(_choice): layer.queue_free())


func _draw_route() -> void:
	if _cinematic or _route.is_empty():
		range_overlay.clear_path()
		range_overlay.update_cursor_particles(0, 0, false)
		return
	var goal: Vector2i = _route.back()
	range_overlay.update_cursor_particles(goal.x, goal.y, _target_npc.is_empty())
	range_overlay.show_path(_route, Color("#78dfff"))


func cancel_route() -> void:
	_target_npc = {}
	_target_portal = {}
	_route.clear()
	_draw_route()


func walk_to_screen(screen_pos: Vector2) -> void:
	if _talking or _staging:
		return
	var goal := _pick_battle_cell(screen_pos)
	if actor.rides_wyvern() and not _roofs.is_empty():
		var hit := IsoProjection.pick_top_face(board.camera, screen_pos, 0, _highest_roof,
			func(cell: Vector2i): return _roofs.get(cell, -1))
		goal = hit.get("cell", goal)
	if not grid.in_bounds(goal.x, goal.y):
		return
	cancel_route()
	_update_hint()
	var portal := _portal_at(goal)
	if goal == hero.position:
		if not portal.is_empty() and not moving:
			_enter_portal(portal)
		return
	var npc := grid.unit_at(goal.x, goal.y)
	if npc.get("id") in _homes:
		_approach(npc)
		return
	# 移动中逻辑位置已是本步落点，从这里改道，不打断当前动画。
	if actor.rides_wyvern() or _free_cell(goal):
		_route = _walking_path(goal)
	if _route.is_empty():
		_show_notice("这里无法到达")
		return
	_target_portal = portal
	_draw_route()


func step(direction: Vector2i, sprint := false) -> bool:
	if not _route.is_empty():
		cancel_route()
	return _start_step(_camera_relative_direction(direction), sprint)


func _spawn_leader() -> void:
	_sprites.spawn(hero, not studio_preview)
	actor = _unit_sprites[hero.id]
	actor.set_flight_overlay(requires_flight())
	_lantern = Torch.make_light(actor, Vector3.ZERO)
	_sync_lantern()
	actor.set_pose(&"idle")
	actor.show_profession_icon = false
	actor.update_state()
	actor.set_persistent_bar_visible(false)


func _build_preview_members() -> void:
	_preview_members = [hero.duplicate(true)] + party_roster.duplicate(true)
	hero.rosterId = hero.id
	var present := {}
	for i in _preview_members.size():
		var member: Dictionary = _preview_members[i]
		member.townLeader = i == 0
		member.townFollow = i < PARTY_LIMIT
		if FreeCharacterSheet.can_dress(member):
			present[FreeCharacterSheet.character_for_unit(member)] = true
	for id in FreeCharacterSheet.character_ids():
		if present.has(id):
			continue
		var entry := FreeCharacterSheet.character_entry(id)
		var member := hero.duplicate(true)
		member.merge({id = "preview_" + String(id), name = entry.get("name_cn", id),
			characterId = id, classId = entry.get("class_id", hero.classId),
			assetId = "", townFollow = false, townLeader = false, jobOutfit = false}, true)
		member.erase("mountId")
		member.erase("outfitId")
		_preview_members.append(member)


func _apply_preview(members: Array) -> void:
	_preview_members = members
	refresh_party(members, true)


func _apply_look(target: Dictionary, member: Dictionary) -> void:
	target.characterId = FreeCharacterSheet.character_for_unit(member)
	target.assetId = member.get("assetId", "")
	target.classId = member.classId
	target.name = member.name
	target.mountId = member.get("mountId", "")
	target.jobOutfit = member.get("jobOutfit", false)
	target.erase("outfitId")
	if member.has("outfitId"):
		target.outfitId = member.outfitId
	target.rosterId = member.id


func refresh_party(roster: Array, rebuild := false) -> void:
	_refresh_markers()
	if rebuild:
		_trim_followers(0)
		party_roster = CampaignRoster.town_followers(roster)
		_party_enabled = not party_roster.is_empty()
	for member in roster:
		if member.get("isDead", false):
			continue
		var is_leader: bool = member.get("townLeader", false) if rebuild else hero.get("rosterId") == member.id
		if is_leader:
			var changed: bool = hero.get("rosterId") != member.id
			if changed or (rebuild and member.get("mountId", "") != _paused_mount):
				_paused_mount = ""
			elif not _paused_mount.is_empty() and member.get("mountId", "") == _paused_mount:
				member = member.duplicate()
				member.mountId = ""
			if studio_preview:
				member = Wardrobe.Riding.preview_unit(member)
				if hero.get("assetId", "") != member.get("assetId", ""):
					changed = true
			_apply_look(hero, member)
			if changed:
				_portrait_origins.erase(actor)
				actor.hide()
				actor.queue_free()
				moving = false
				_spawn_leader()
				_track_portrait(actor)
			else:
				actor.refresh_outfit()
				actor.set_flight_overlay(requires_flight())
			_update_hint()
		for i in party_roster.size():
			if party_roster[i].id == member.id:
				if studio_preview:
					member = Wardrobe.Riding.preview_unit(member)
				party_roster[i] = member
				if i < _followers.size():
					_apply_look(_followers[i].unit, member)
					_followers[i].refresh_outfit()


func _trim_followers(count: int) -> void:
	while _followers.size() > count:
		var sprite: UnitSprite3D = _followers.pop_back()
		_portrait_origins.erase(sprite)
		_unit_sprites.erase(sprite.unit.id)
		sprite.hide()
		sprite.queue_free()


# 只移动立绘，不占用战棋格。每人走向前一人的旧位置，折返时收起重叠的队尾。
func _advance_followers(previous: Vector2i, target: Vector2i, speed: float) -> void:
	for i in _followers.size():
		var sprite := _followers[i]
		var origin: Vector2i = sprite.unit.position
		sprite.unit.position = previous
		sprite.move_along_path([previous], func(): pass, Callable(), true, speed)
		if origin == target:
			_trim_followers(i + 1)
			return
		previous = origin
	if _followers.size() >= party_roster.size():
		return
	var member: Dictionary = party_roster[_followers.size()].duplicate(true)
	member.id = StringName("town_follower_%d" % _followers.size())
	member.position = previous
	_sprites.spawn(member, not studio_preview)
	var follower: UnitSprite3D = _unit_sprites[member.id]
	_followers.append(follower)
	follower.show_profession_icon = false
	follower.update_state()
	follower.set_persistent_bar_visible(false)
	_track_portrait(follower)


func _track_portrait(sprite: UnitSprite3D) -> void:
	if sprite.portrait == null:
		return
	# 避让建筑的立绘沿视线前移，不能再从该平面向地面投第二道影子。
	sprite.portrait.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_portrait_origins[sprite] = sprite.portrait.position
	# Tween 在 _process 后移动。用这一帧的实际脚点修正深度，避免向远处走时穿回墙后。
	sprite.position_changed.connect(renderer.align_town_portraits.bind({sprite: sprite.portrait.position}))
	sprite.set_notify_local_transform(true)


func _start_step(direction: Vector2i, sprint := false) -> bool:
	if _talking or _staging or moving or direction not in Bindings.DIRECTIONS.values():
		return false
	var target: Vector2i = hero.position + direction
	var flying := actor.rides_wyvern()
	if flying:
		if not _flight_cell(target):
			return false
	elif not _free_cell(target) or not _can_cross(hero.position, target):
		return false
	_follow_actor = true
	moving = true
	var speed := 2.0 if sprint else 1.0
	if flying and (_hover_cells.has(target) or _hover_cells.has(hero.position)):
		actor.set_flight_overlay(true)
		_trim_followers(0)
	elif _party_enabled:
		_advance_followers(hero.position, target, speed)
	grid.place_unit(hero, target.x, target.y, flying)
	actor.move_along_path([target], func() -> void:
		moving = false
		actor.set_flight_overlay(requires_flight())
		if _route.size() <= 1:
			var target_npc := _target_npc
			var target_portal := _target_portal
			cancel_route()
			if not target_npc.is_empty():
				_talk(target_npc)
			elif target_portal.get("cell") == hero.position:
				_enter_portal(target_portal)
		elif not _route.is_empty():
			_draw_route()
		_update_hint()
	, Callable() if flying else _play_step, true, speed)
	return true


func _play_step(cell: Vector2i) -> void:
	Sfx.play_map_step(StringName(grid.tile_at(cell.x, cell.y).get(&"type", &"plain")), chapter, cell)


func interact() -> void:
	if moving or _talking or _staging:
		return
	_update_hint()
	if nearby.has("npc"):
		_talk(nearby.npc)
	elif nearby.has("portal"):
		_enter_portal(nearby.portal)
	elif nearby.has("action"):
		_use_shortcut(nearby.action)


func _place_arrival() -> void:
	if arrival_cell == Vector2i(-1, -1) or arrival_cell == hero.position:
		return
	var taken: bool = chapter.get("npcUnits", []).any(func(npc): return npc.position == arrival_cell)
	if taken or not grid.in_bounds(arrival_cell.x, arrival_cell.y) or not _free_cell(arrival_cell):
		push_warning("[portal] %s 的到达格 %s 不可站立，改用默认位置" % [chapter.get("id", ""), arrival_cell])
		return
	grid.place_unit(hero, arrival_cell.x, arrival_cell.y)


func _setup_portals() -> void:
	for portal: Dictionary in chapter.get("portals", []):
		if portal_open.is_valid() and portal_open.call(portal.map):
			_portals.append(portal)
			var cell: Vector2i = portal.cell
			_markers.doors.append(IsoProjection.grid_to_world(cell, renderer.visual_top_level(cell.x, cell.y)))


func _portal_at(cell: Vector2i) -> Dictionary:
	for portal in _portals:
		if portal.cell == cell:
			return portal
	return {}


func _enter_portal(portal: Dictionary) -> void:
	_set_cinematic(false)
	cancel_route()
	portal_requested.emit(portal)


## 临界阻尼跟随。跨格时保留速度，折返和停步时连续减速，楼梯沿平滑坡线取样。
func _follow_camera(delta: float) -> void:
	var followed: UnitSprite3D = _follow_target if is_instance_valid(_follow_target) else actor
	var target := followed.camera_follow_position()
	var offset: Vector3 = board.camera.focus_position - target
	if offset == Vector3.ZERO and _follow_velocity == Vector3.ZERO:
		return
	var decay := exp(-FOLLOW_RATE * delta)
	var change := (_follow_velocity + offset * FOLLOW_RATE) * delta
	offset = (offset + change) * decay
	_follow_velocity = (_follow_velocity - change * FOLLOW_RATE) * decay
	if not (moving or followed != actor) and offset.length() < FOLLOW_EPSILON and _follow_velocity.length() < FOLLOW_EPSILON * FOLLOW_RATE:
		offset = Vector3.ZERO
		_follow_velocity = Vector3.ZERO
	board.camera.focus_position = target + offset


func _process(delta: float) -> void:
	if is_visible_in_tree():
		var night := SunlightSystemScript.night_amount_for_progress(_lighting_progress)
		_ambience.advance(IsoProjection.world_to_grid_position(actor.global_position), chapter, _talking or _staging, delta, night, _present_residents)
	# 正式场景由冒险主界面轮询，独立测试自行处理长按和寻路。
	if studio_preview:
		poll_movement(delta)
	if not moving and actor.get_pose() == &"run":
		actor.set_pose(&"idle")
	if not moving:
		for follower in _followers:
			if follower.get_pose() == &"run":
				follower.set_pose(&"idle")
	if _follow_actor:
		_follow_camera(delta)
	if story_stage:
		board.camera.v_offset = -board.camera.size * STAGE_FOCUS_LIFT
	renderer.align_town_portraits(_portrait_origins)
	_markers.update_prompt(_markers.prompt_target != null and not moving and not _town_input_blocked())


func _town_input_blocked() -> bool:
	return _talking or _staging or $TownHint.visible or has_node("Wardrobe") or (input_blocked.is_valid() and input_blocked.call())


func poll_movement(delta := 0.0) -> void:
	if _town_input_blocked():
		return
	_wander(delta)
	_bubbles.tick(delta)
	if _controls.space_pan_active:
		return
	for id: String in Bindings.DIRECTIONS:
		if Input.is_action_pressed("tactics_" + id):
			step(Bindings.DIRECTIONS[id], Input.is_action_pressed("tactics_speed"))
			return
	if not moving and _route.size() >= 2:
		if _start_step(_route[1] - hero.position):
			_route.pop_front()
		else:
			cancel_route()


# ---------------------------------------------------------------------------
# 地图剧场（cutscenes）：演员走位、面对面气泡、镜头跟随。纯表现，不写存档；
# 播放器 scripts/story/cutscene_player.gd，舞台接口 town_cutscene_host.gd。
# ---------------------------------------------------------------------------

## 本图剧场列表（规范化后）。
func cutscenes() -> Array:
	var list: Variant = chapter.get("cutscenes", [])
	return list if list is Array else []


func is_staging() -> bool:
	return _staging


## 播放本图的一个剧场（可 await）；正在交谈/演出或 id 不存在返回 false。
func play_cutscene(id: String, start_step := 0) -> bool:
	if _staging or _talking or not is_inside_tree():
		return false
	var cutscene := CutsceneScript.find(cutscenes(), id)
	if cutscene.is_empty():
		push_warning("[cutscene] 本图没有剧场 \"%s\"" % id)
		if studio_preview:
			get_node("/root/SceneArgs").preview_failed("地图剧场预览失败，未找到指定剧场。")
		return false
	_sync_guests(_quest_context(), cutscene.get("cast", {}))
	_cutscene_player = CutscenePlayer.new()
	_cutscene_player.name = "CutscenePlayer"
	_cutscene_player.auto_advance_seconds = cutscene_auto_advance
	add_child(_cutscene_player)
	await _cutscene_player.play(cutscene, TownCutsceneHost.new(self), _cutscene_captions(cutscene), start_step)
	if is_instance_valid(_cutscene_player):
		_cutscene_player.queue_free()
	_cutscene_player = null
	_refresh_markers()
	cutscene_finished.emit(id)
	return true


## 首次进入场景时的剧场（trigger=on_enter）：按列表顺序播放未看过的。已看标记
## 在播放前落盘（与章回剧情幕同口径：崩溃/读档不重播，跳过也算已看），键为
## 「cutscene:<地图 id>」，与章回幕的章节键互不相干。等加载遮罩与弹层关闭后
## 才开播；studio 预览没有冒险档案，只播 --cutscene 指定的剧场。
## session 供契约注入替身；省略时取 CampaignSession。
func play_entry_cutscenes(session: Node = null) -> void:
	if session == null:
		if studio_preview:
			return
		session = get_tree().root.get_node_or_null("CampaignSession")
	if session == null or not session.has_method("story_seen_scenes"):
		return
	var key := entry_cutscene_key()
	for cutscene: Dictionary in cutscenes():
		if cutscene.trigger != "on_enter" or (session.story_seen_scenes(key) as Array).has(cutscene.id):
			continue
		while is_inside_tree() and input_blocked.is_valid() and input_blocked.call():
			await get_tree().process_frame
		if not is_inside_tree() or not is_visible_in_tree():
			return
		session.mark_story_scene_seen(key, cutscene.id)
		await play_cutscene(cutscene.id)


func entry_cutscene_key() -> String:
	return "cutscene:%s" % String(chapter.get("id", ""))


## 外部转发的点击 / 确认（冒险主界面的 GUI 层会先吃掉地图点击）。
func cutscene_advance() -> void:
	if _cutscene_player != null:
		_cutscene_player.advance()


func cutscene_skip() -> void:
	if _cutscene_player != null:
		_cutscene_player.skip()


## 剧场引用的 captions：先看预览快照内嵌（chapter.cutscene_captions[章 id]），
## 再按绑定表从 game-archive 工作区读；缺失返回 {}（say.line 步骤跳过）。
func _cutscene_captions(cutscene: Dictionary) -> Dictionary:
	if story_dialogue != null:
		return story_dialogue.captions()
	var chapter_id := String(cutscene.get("captions", {}).get("chapter", ""))
	if chapter_id.is_empty():
		return {}
	var inline: Variant = chapter.get("cutscene_captions", {}).get(chapter_id)
	if inline is Dictionary:
		var parsed: Dictionary = StoryCaptionsLoaderScript.Captions.parse_document(inline)
		if parsed.get("ok", false):
			return parsed.captions
	var bindings := StoryBindingsScript.load_bindings()
	var binding: Dictionary = bindings.get("bindings", {}).get(chapter_id, {})
	if binding.is_empty():
		push_warning("[cutscene] 绑定表没有章节 %s，台词行将跳过" % chapter_id)
		return {}
	var loaded := StoryCaptionsLoaderScript.load_for_binding(binding)
	if not loaded.get("ok", false):
		push_warning("[cutscene] %s" % loaded.get("error", ""))
		return {}
	return loaded.captions


## 进入演出：收起寻路与队伍尾随，掐断闲聊气泡（host.begin 调用）。
func begin_staging() -> void:
	_staging = true
	cancel_route()
	_reset_pan()
	_bubbles.interrupt()
	_trim_followers(0)


## 结束演出：走动过的居民以终点为新的闲逛中心，镜头回到主角（host.finish 调用）。
func end_staging(moved_ids: Array) -> void:
	for id: Variant in moved_ids:
		if _homes.has(id):
			_homes[id] = grid.units[id].position
	_staging = false
	set_follow_target(actor)
	_update_hint()


## 镜头跟随：sprite 为演员（主角同样）开始临界阻尼跟随；null 停止跟随。
func set_follow_target(sprite: Variant) -> void:
	_follow_target = sprite if sprite is UnitSprite3D and sprite != actor else null
	_follow_actor = sprite is UnitSprite3D
	_follow_velocity = Vector3.ZERO
