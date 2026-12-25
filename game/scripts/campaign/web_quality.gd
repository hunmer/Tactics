## 仅网页样章注册。UI 和指针始终使用原始画布尺寸。
extends Node

const CONFIG := "user://web_quality.cfg"
const PRESETS := {"auto": "自动", "low": "流畅", "medium": "均衡", "high": "高清"}
const SCALES := [0.5, 0.625, 0.75, 0.875, 1.0]
const FIXED := {"low": 0, "medium": 2, "high": 4}
var preset := "auto"
var _step := 2
var _battle: Node
var _start := 0
var _last := 0
var _frames := 0
var _streak := 0


func _ready() -> void:
	var config := ConfigFile.new()
	if config.load(CONFIG) == OK:
		var saved := str(config.get_value("display", "quality", "auto"))
		if PRESETS.has(saved):
			preset = saved
	_step = FIXED.get(preset, 2)
	_apply()


func setting_row() -> Dictionary:
	var options := []
	for id: String in PRESETS:
		options.append({"id": id, "label": PRESETS[id]})
	return {"id": "web_quality", "tab": "general", "kind": "option", "label": "网页画质",
		"value": preset, "options": options,
		"description": "自动按帧率调整战场分辨率。流畅、均衡、高清分别为 50%、75%、100%。战斗中按 F8 切换。"}


func choose(id: String) -> void:
	if not PRESETS.has(id):
		return
	preset = id
	_step = FIXED.get(id, 2)
	_apply()
	var config := ConfigFile.new()
	config.set_value("display", "quality", preset)
	if config.save(CONFIG) != OK:
		push_warning("无法保存网页画质设置")


func attach_battle(battle: Node) -> void:
	_battle = battle
	battle.tree_exiting.connect(_detach_battle, CONNECT_ONE_SHOT)
	_apply()


func _detach_battle() -> void:
	_battle = null
	set_process(false)
	set_process_input(false)


func _apply() -> void:
	get_viewport().scaling_3d_scale = SCALES[_step]
	set_process(_battle != null and preset == "auto")
	set_process_input(_battle != null)
	_start = Time.get_ticks_msec()
	_last = _start
	_frames = 0
	_streak = 0
	if _battle != null:
		_battle._sunlight.sun.shadow_enabled = _step > 0
		_battle.renderer.atmosphere.set_reduced_effects(_step == 0)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_F8 and event.pressed and not event.echo:
		var ids := PRESETS.keys()
		choose(ids[(ids.find(preset) + 1) % ids.size()])
		_battle.battle_ui.show_toast("网页画质 · " + PRESETS[preset])
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	# 浏览器后台暂停和切回页面的首帧不用于判断负载。
	if now - _last >= 1000:
		_start = now
		_frames = 0
		_streak = 0
	_last = now
	_frames += 1
	if now - _start >= 1200:
		sample_fps(_frames * 1000.0 / (now - _start))
		_start = now
		_frames = 0


## 严重掉帧时快速降档，恢复需持续三次高帧率，避免反复重建渲染目标。
func sample_fps(fps: float) -> void:
	if preset != "auto":
		return
	if fps < 27.0:
		_streak = mini(0, _streak) - 1
	elif fps > 45.0:
		_streak = maxi(0, _streak) + 1
	else:
		_streak = 0
	if (fps < 18.0 or _streak <= -2) and _step > 0:
		_step -= 1
		_apply()
	elif _streak >= 3 and _step < SCALES.size() - 1:
		_step += 1
		_apply()
