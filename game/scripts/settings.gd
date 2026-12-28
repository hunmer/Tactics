## settings.gd — 全局用户偏好（autoload 单例）
##
## 用 ConfigFile 持久化到 user://settings.cfg，下次启动自动加载。
## 保存战斗演出、AI 难度、音量与显示模式。
## 难度校验用内联名单而非 preload AIDifficulty：autoload 尽量少依赖，且
## 非法值统一宽容回 "normal"。

extends Node

signal tile_edge_blend_changed(enabled: bool)
signal battle_shake_flash_changed(enabled: bool)
signal controls_changed

const MobileLayout := preload("res://scripts/ui/mobile_layout.gd")
const Bindings := preload("res://scripts/input_bindings.gd")
const TEXT_SPEEDS := [20, 40, 80, 0]
var text_speed := 40
var dialogue_auto := false
var key_bindings := {}

const PATH := "user://settings.cfg"
const PREVIEW_PATH := "user://studio_preview_window.cfg"
const SECTION_BATTLE := "battle"
const SECTION_AUDIO := "audio"
const SECTION_DISPLAY := "display"
const VOLUME_BUSES := {"music_volume": &"Music", "effects_volume": &"Effects", "system_volume": &"System"}
const KEY_ENEMY_AI_DIFFICULTY := "enemy_ai_difficulty"
const KEY_HOST_AI_DIFFICULTY := "host_ai_difficulty"
const KEY_IMMERSIVE_PRESENTATION := "immersive_presentation"
const KEY_ANIM_SPEED := "battle_anim_speed"
const KEY_SKIP_ENEMY_ANIM := "skip_enemy_anim"
const KEY_BATTLE_SHAKE_FLASH := "battle_shake_flash"

const Difficulty := preload("res://scripts/systems/ai_difficulty.gd")
## 战斗演出合法倍速
const ANIM_SPEED_VALID: Array[int] = [1, 2, 4]


## 敌方 AI 难度档（novice/normal/hard，缺省 normal=历史行为）
var enemy_ai_difficulty: String = "normal"
## 玩家托管 AI 难度档（同上）
var host_ai_difficulty: String = "normal"
## 沉浸式交战镜头：默认开启；战斗中也可切换。
var battle_immersive_presentation: bool = true
## 战斗演出倍速（1/2/4，缺省 1=原速）
var battle_anim_speed: int = 1
## 跳过敌方行动演出（默认关闭）
var skip_enemy_anim: bool = false
var battle_shake_flash := true:
	set(value):
		if battle_shake_flash != value:
			battle_shake_flash = value
			battle_shake_flash_changed.emit(value)


var fullscreen := false
var tile_edge_blend := true:
	set(value):
		if tile_edge_blend != value:
			tile_edge_blend = value
			tile_edge_blend_changed.emit(value)
var _volumes := {}
var _ui_scale := 1.0


func _ready() -> void:
	_load()
	Bindings.install(key_bindings)
	for key: String in VOLUME_BUSES:
		_apply_volume(key)
	if CmdArgs.has_flag("studio-map-preview") or CmdArgs.has_flag("story-flow-preview"):
		if DisplayServer.get_name() != "headless":
			var window := get_window()
			var usable := DisplayServer.screen_get_usable_rect(window.current_screen)
			_restore_preview_window(window, usable, PREVIEW_PATH)
			tree_exiting.connect(_save_preview_window.bind(window, PREVIEW_PATH))
	elif DisplayServer.get_name() != "headless" and not OS.get_cmdline_args().has("--windowed"):
		_apply_startup_display(get_window())
	if self == get_tree().root.get_node_or_null("Settings"):
		get_window().size_changed.connect(_update_ui_scale)
		_update_ui_scale()


func _apply_startup_display(window: Window) -> void:
	# 未启用全屏时保留引擎启动模式，避免把最大化窗口还原。
	if fullscreen:
		window.mode = Window.MODE_FULLSCREEN


func _update_ui_scale() -> void:
	var window := get_window()
	var factor := MobileLayout.scale_for(window)
	if not is_equal_approx(factor, _ui_scale):
		_ui_scale = factor
		window.content_scale_factor = factor


## 网页测试独立于正式游戏的全屏偏好，换屏后限制在可用区域内。
func _restore_preview_window(window: Window, usable: Rect2i, path: String) -> void:
	if window.mode == Window.MODE_MAXIMIZED:
		return
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	var saved: Variant = cfg.get_value(SECTION_DISPLAY, "size", null)
	if saved is Vector2i and saved.x > 0 and saved.y > 0 and usable.has_area():
		window.size = saved.min(usable.size)
		window.position = usable.get_center() - window.size / 2
	if cfg.get_value(SECTION_DISPLAY, "maximized", false) == true:
		window.mode = Window.MODE_MAXIMIZED


func _save_preview_window(window: Window, path: String) -> void:
	if window.mode not in [Window.MODE_WINDOWED, Window.MODE_MAXIMIZED]:
		return
	var cfg := ConfigFile.new()
	if window.mode == Window.MODE_WINDOWED:
		cfg.set_value(SECTION_DISPLAY, "size", window.size)
	else:
		cfg.load(path)
	cfg.set_value(SECTION_DISPLAY, "maximized", window.mode == Window.MODE_MAXIMIZED)
	if cfg.save(path) != OK:
		push_warning("无法保存网页测试窗口大小")


func _load() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load(PATH)
	if err != OK:
		return  # 文件不存在或解析失败，用默认值
	for key: String in VOLUME_BUSES:
		var value: Variant = cfg.get_value(SECTION_AUDIO, key, 100)
		if value is int or value is float:
			_volumes[key] = clampi(int(value), 0, 100)
	fullscreen = bool(cfg.get_value(SECTION_DISPLAY, "fullscreen", false))
	var blend: Variant = cfg.get_value(SECTION_DISPLAY, "tile_edge_blend", true)
	tile_edge_blend = blend if blend is bool else true
	enemy_ai_difficulty = _clamp_difficulty(cfg.get_value(SECTION_BATTLE, KEY_ENEMY_AI_DIFFICULTY, "normal"))
	host_ai_difficulty = _clamp_difficulty(cfg.get_value(SECTION_BATTLE, KEY_HOST_AI_DIFFICULTY, "normal"))
	var immersive: Variant = cfg.get_value(SECTION_BATTLE, KEY_IMMERSIVE_PRESENTATION, true)
	battle_immersive_presentation = immersive if immersive is bool else true
	battle_anim_speed = _clamp_anim_speed(cfg.get_value(SECTION_BATTLE, KEY_ANIM_SPEED, 1))
	var skip_raw: Variant = cfg.get_value(SECTION_BATTLE, KEY_SKIP_ENEMY_ANIM, false)
	skip_enemy_anim = skip_raw if typeof(skip_raw) == TYPE_BOOL else false
	var shake_flash: Variant = cfg.get_value(SECTION_BATTLE, KEY_BATTLE_SHAKE_FLASH, true)
	battle_shake_flash = shake_flash if shake_flash is bool else true
	var speed: Variant = cfg.get_value("dialogue", "text_speed", 40)
	text_speed = speed if speed is int and speed in TEXT_SPEEDS else 40
	var autoplay: Variant = cfg.get_value("dialogue", "auto", false)
	dialogue_auto = autoplay if autoplay is bool else false
	key_bindings.clear()
	if cfg.has_section("controls"):
		var keys := {}
		for id: String in cfg.get_section_keys("controls"):
			var code: Variant = cfg.get_value("controls", id)
			if Bindings.ACTIONS.has(id) and code is int:
				keys[id] = code
		# 一次校验整张表，允许通过临时按键交换两个快捷键。
		if keys.keys().all(func(id): return Bindings.conflict(id, keys[id], keys).is_empty()):
			key_bindings = keys


func _input(event: InputEvent) -> void:
	track_device(event)
	if Bindings.wrap_button_list(event, get_viewport().gui_get_focus_owner()):
		get_viewport().set_input_as_handled()


func track_device(event: InputEvent) -> void:
	var pad := event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5)
	if not pad and not (event is InputEventKey or event is InputEventMouseButton):
		return
	if pad != Bindings.using_pad:
		Bindings.using_pad = pad
		controls_changed.emit()


func rebind(id: String, code: int) -> String:
	var error := Bindings.conflict(id, code, key_bindings)
	if not error.is_empty():
		return error
	if code == Bindings.ACTIONS[id][1]:
		key_bindings.erase(id)
	else:
		key_bindings[id] = code
	Bindings.install(key_bindings)
	controls_changed.emit()
	save()
	return ""


func set_text_speed(value: int) -> void:
	if value in TEXT_SPEEDS and value != text_speed:
		text_speed = value
		save()


func set_dialogue_auto(value: bool) -> void:
	if value != dialogue_auto:
		dialogue_auto = value
		save()


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("dialogue", "text_speed", text_speed)
	cfg.set_value("dialogue", "auto", dialogue_auto)
	for id: String in key_bindings:
		cfg.set_value("controls", id, key_bindings[id])
	cfg.set_value(SECTION_BATTLE, KEY_ENEMY_AI_DIFFICULTY, enemy_ai_difficulty)
	cfg.set_value(SECTION_BATTLE, KEY_HOST_AI_DIFFICULTY, host_ai_difficulty)
	cfg.set_value(SECTION_BATTLE, KEY_IMMERSIVE_PRESENTATION, battle_immersive_presentation)
	cfg.set_value(SECTION_BATTLE, KEY_ANIM_SPEED, battle_anim_speed)
	cfg.set_value(SECTION_BATTLE, KEY_SKIP_ENEMY_ANIM, skip_enemy_anim)
	cfg.set_value(SECTION_BATTLE, KEY_BATTLE_SHAKE_FLASH, battle_shake_flash)
	for key: String in VOLUME_BUSES:
		cfg.set_value(SECTION_AUDIO, key, get_volume(key))
	cfg.set_value(SECTION_DISPLAY, "fullscreen", fullscreen)
	cfg.set_value(SECTION_DISPLAY, "tile_edge_blend", tile_edge_blend)
	var err := cfg.save(PATH)
	if err != OK:
		push_warning("[Settings] 保存失败: %s (%d)" % [PATH, err])
	elif is_inside_tree():
		var sfx := get_node_or_null("/root/Sfx")
		if sfx != null:
			sfx.call("play", &"save")


## 非法/缺失/非字符串难度回 "normal"（运行时宽容；声明式 CLI 侧由 loader 严格报错）。
## ConfigFile 可能存出任意类型（数字/bool/数组），先 typeof 防御再转字符串。
func _clamp_difficulty(value) -> String:
	return str(Difficulty.normalize(value))


## 非法/缺失/非整数倍速回 1（只接受 1/2/4 整型）。
func _clamp_anim_speed(value: Variant) -> int:
	if typeof(value) != TYPE_INT or not ANIM_SPEED_VALID.has(value):
		return 1
	return int(value)


## 设置 AI 难度档并持久化。kind: "enemy"/"host"；非法难度忽略（不改配置）。
func set_ai_difficulty(kind: String, difficulty: String) -> void:
	if not Difficulty.validate(difficulty):
		return
	match kind:
		"enemy":
			if enemy_ai_difficulty == difficulty:
				return
			enemy_ai_difficulty = difficulty
		"host":
			if host_ai_difficulty == difficulty:
				return
			host_ai_difficulty = difficulty
		_:
			return
	save()
	print("[Settings] AI 难度（%s）→ %s" % [kind, difficulty])


## 设置沉浸式交战镜头并持久化；false 会请求正在演出的镜头恢复战术视角。
func set_battle_immersive_presentation(value: bool) -> void:
	if battle_immersive_presentation == value:
		return
	battle_immersive_presentation = value
	save()
	print("[Settings] 沉浸式演出 → %s" % ("开启" if value else "关闭"))


## 设置战斗演出倍速（1/2/4）并持久化；非法倍速忽略。
func set_battle_anim_speed(value: int) -> void:
	if not ANIM_SPEED_VALID.has(value) or battle_anim_speed == value:
		return
	battle_anim_speed = value
	save()
	print("[Settings] 战斗演出速度 → %d×" % value)


## 设置是否跳过敌方演出并持久化。
func set_skip_enemy_anim(value: bool) -> void:
	if skip_enemy_anim == value:
		return
	skip_enemy_anim = value
	save()
	print("[Settings] 跳过敌方演出 → %s" % ("开启" if value else "关闭"))


func set_battle_shake_flash(value: bool) -> void:
	if battle_shake_flash != value:
		battle_shake_flash = value
		save()


func get_volume(key: String) -> int:
	return int(_volumes.get(key, 100))


func set_volume(key: String, value: int) -> void:
	if not VOLUME_BUSES.has(key) or get_volume(key) == value:
		return
	_volumes[key] = clampi(value, 0, 100)
	_apply_volume(key)
	save()


func _apply_volume(key: String) -> void:
	var bus := AudioServer.get_bus_index(VOLUME_BUSES[key])
	if bus >= 0:
		var volume := get_volume(key)
		AudioServer.set_bus_volume_linear(bus, maxf(0.001, volume / 100.0))
		AudioServer.set_bus_mute(bus, volume == 0)


func set_fullscreen(value: bool) -> void:
	if fullscreen != value:
		fullscreen = value
		_apply_display()
		save()


func set_tile_edge_blend(value: bool) -> void:
	if tile_edge_blend != value:
		tile_edge_blend = value
		save()


func _apply_display() -> void:
	if DisplayServer.get_name() != "headless":
		get_window().mode = Window.MODE_FULLSCREEN if fullscreen else Window.MODE_WINDOWED


func reset_defaults() -> void:
	text_speed = 40
	dialogue_auto = false
	key_bindings.clear()
	Bindings.install(key_bindings)
	controls_changed.emit()
	enemy_ai_difficulty = "normal"
	host_ai_difficulty = "normal"
	battle_immersive_presentation = true
	battle_anim_speed = 1
	skip_enemy_anim = false
	battle_shake_flash = true
	fullscreen = false
	tile_edge_blend = true
	_volumes.clear()
	for key: String in VOLUME_BUSES:
		_apply_volume(key)
	_apply_display()
	save()
