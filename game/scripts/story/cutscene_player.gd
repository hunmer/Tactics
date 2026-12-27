## cutscene_player.gd — 地图剧场播放器：按步骤驱动舞台（纯表现编排）。
##
## 输入：cutscene_script.gd 规范化后的剧场 + 舞台 host + captions 解析产物（可空）。
## 职责：步骤顺序、异步走位（async/join，同一演员串行）、台词展开与打字机、
## 点击/确认推进、Esc 跳过（快进到终态：走位瞬移、台词与等待略过）。
## 不直接碰场景节点：一切表现经 host 鸭子接口完成，便于小镇与战场各自实现、
## 契约用替身 host 验证。host 接口：
##   begin(cutscene) / finish()
##   resolve_actor(ref: String) -> Variant（找不到返回 null）
##   actor_world(handle) -> Vector3 / cell_world(cell: Vector2i) -> Vector3
##   on_screen(handle) -> bool
##   set_cinematic(on: bool) / follow(handle 或 null)
##   focus_camera(world: Vector3, seconds: float)            （可 await）
##   move_actor(handle, to: Vector2i 或 handle, run, instant)  （可 await）
##   place_actor(handle, to: Vector2i 或 null) / set_weather(mode: String, level: int)
##   face(handle, world: Vector3)
##   show_bubble(handle, text) / reveal_bubble(progress) / hide_bubble()
##   say_box(said: Dictionary)（可 await）/ cancel_box()
##   hurry()（可选：跳过时把进行中的走位/镜头补间快进到终点）
## 坏引用（演员不存在、captions 行越界）跳过该步并 push_warning，不阻断。
extends Node

signal finished
signal advanced
signal _settled

const CutsceneScript := preload("res://scripts/story/cutscene_script.gd")
const Bindings := preload("res://scripts/input_bindings.gd")
## 战场逐句聚焦，其他地图只在说话人出画时移动镜头。
var center_speakers := false
const SPEAKER_FOCUS_SECONDS := 0.4

## >= 0 时台词显示完整后自动推进（秒）；-1 = 等玩家点击（默认）。
var auto_advance_seconds := -1.0
var playing := false
var skipping := false
## 已执行的步骤数（含跳过的坏步骤），运行态断言用。
var steps_done := 0
## 播放中记录的 warning（契约断言用；同时 push_warning）。
var warnings: Array[String] = []

var _host: Variant
var _cutscene: Dictionary
var _captions: Dictionary
var _handles := {}
var _busy := {}
var _bubble_open := false
var _bubble_length := 0
var _reveal := 0.0
var _hold := 0.0
var _text_speed := 40
var _auto_delay := -1.0
var _box_open := false


## 播放一个剧场，播完（或跳过到终态）后发 finished。可 await。
func play(cutscene: Dictionary, host: Variant, captions: Dictionary = {}, start_step := 0) -> void:
	_host = host
	_cutscene = cutscene
	_captions = captions
	_handles = {}
	_busy = {}
	playing = true
	# 预览从中途起播时，沿用跳过逻辑瞬时执行之前的走位、转向、天气与机位。
	skipping = start_step > 0 and start_step < cutscene.get("steps", []).size()
	steps_done = 0
	_host.begin(cutscene)
	for step: Dictionary in cutscene.get("steps", []):
		if not is_inside_tree():
			return
		if steps_done == start_step:
			skipping = false
		await _run(step)
		steps_done += 1
	await _join()
	if _bubble_open:
		_close_bubble()
	_host.finish()
	playing = false
	finished.emit()


## 快进到终态（幂等）。
func skip() -> void:
	if not playing or skipping:
		return
	skipping = true
	if _host.has_method("hurry"):
		_host.hurry()
	if _bubble_open:
		advanced.emit()
	if _box_open:
		_host.cancel_box()


## 推进：打字未完先显示全文，已完整则进入下一句。
func advance() -> void:
	if not _bubble_open:
		return
	if _reveal < 1.0:
		_reveal = 1.0
		_host.reveal_bubble(1.0)
		return
	advanced.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not playing:
		return
	if Bindings.pressed(event, "cancel"):
		skip()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept") or Bindings.pressed(event, "interact"):
		advance()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		advance()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not _bubble_open:
		return
	if _reveal < 1.0:
		_reveal = minf(1.0, _reveal + delta * _text_speed / maxf(1.0, _bubble_length))
		_host.reveal_bubble(_reveal)
		return
	if _auto_delay >= 0.0:
		_hold += delta
		if _hold >= _auto_delay:
			advanced.emit()


func _run(step: Dictionary) -> void:
	match String(step.op):
		"cinematic":
			_host.set_cinematic(bool(step.on))
		"camera":
			var world: Variant = _world(step.focus)
			if world == null:
				return
			await _host.focus_camera(world, 0.0 if skipping else float(step.seconds))
		"follow":
			var key := String(step.actor)
			if key.is_empty():
				_host.follow(null)
				return
			var handle: Variant = _actor(key)
			if handle != null:
				_host.follow(handle)
		"move":
			await _move(step)
		"face":
			var handle: Variant = _actor(String(step.actor))
			var world: Variant = _world(step.to)
			if handle == null or world == null:
				return
			await _idle(String(step.actor))
			_host.face(handle, world)
		"say":
			await _say(step)
		"wait":
			await _sleep(float(step.seconds))
		"join":
			await _join()
		"place":
			var handle: Variant = _actor(String(step.actor))
			if handle == null:
				return
			await _idle(String(step.actor))
			_host.place_actor(handle, step.to)
		"weather":
			_host.set_weather(String(step.mode), step.get("level", CutsceneScript.DEFAULT_WEATHER_LEVEL))


func _move(step: Dictionary) -> void:
	var key := String(step.actor)
	var handle: Variant = _actor(key)
	if handle == null:
		return
	var to: Variant = step.to
	if to is String:
		to = _actor(to)
		if to == null:
			return
	await _idle(key)
	if bool(step.get("async", false)) and not skipping:
		_busy[key] = true
		_move_async(key, handle, to, bool(step.run))
		return
	await _host.move_actor(handle, to, bool(step.run), skipping)


func _move_async(key: String, handle: Variant, to: Variant, run: bool) -> void:
	await _host.move_actor(handle, to, run, false)
	_busy.erase(key)
	_settled.emit()


func _say(step: Dictionary) -> void:
	var said := CutsceneScript.expand_say(_cutscene, step, _captions)
	if said.is_empty():
		_warn("say 台词不存在（line=%s）" % str(step.get("line", "")))
		return
	if skipping:
		return
	var handle: Variant = null
	if not String(said.actor_key).is_empty():
		handle = _actor(String(said.actor_key))
	if handle == null and not String(said.actor_key).is_empty():
		said.speaker = _placeholder_speaker(said)
	if said.style == "bubble" and handle == null:
		said.style = "box"
	if said.style == "box":
		said.handle = handle
		if handle != null and _cutscene.get("trigger") == "story":
			await _idle(String(said.actor_key))
			if not skipping and (center_speakers or not _host.on_screen(handle)):
				await _host.focus_camera(_host.actor_world(handle), SPEAKER_FOCUS_SECONDS)
			if skipping:
				return
		_box_open = true
		await _host.say_box(said)
		_box_open = false
		return
	await _idle(String(said.actor_key))
	if center_speakers or not _host.on_screen(handle):
		await _host.focus_camera(_host.actor_world(handle), SPEAKER_FOCUS_SECONDS)
		if skipping:
			return
	_bubble_length = String(said.text).length()
	var settings := get_node("/root/Settings")
	_text_speed = settings.text_speed
	_auto_delay = 2.0 if settings.dialogue_auto and auto_advance_seconds < 0.0 else auto_advance_seconds
	_reveal = 1.0 if _text_speed == 0 else 0.0
	_hold = 0.0
	_host.show_bubble(handle, String(said.text))
	_host.reveal_bubble(_reveal)
	_bubble_open = true
	await advanced
	_close_bubble()


func _close_bubble() -> void:
	_bubble_open = false
	_host.hide_bubble()


## 地图上没有的演员（占位）：台词退成对话框，没有 captions 名字时用 cast 引用
## （去掉 #n）当名字，剧本可以先写、人物后补。
func _placeholder_speaker(said: Dictionary) -> Dictionary:
	var speaker: Dictionary = said.get("speaker", {}).duplicate()
	if String(speaker.get("name", "")).is_empty():
		var ref := CutsceneScript.unit_ref(_cutscene, String(said.actor_key))
		var hash := ref.rfind("#")
		if hash > 0 and ref.substr(hash + 1).is_valid_int():
			ref = ref.substr(0, hash)
		speaker.name = ref
	return speaker


## 演员键 → host 句柄（cast 映射后解析，结果缓存）；找不到记 warning 返回 null。
func _actor(key: String) -> Variant:
	if _handles.has(key):
		return _handles[key]
	var handle: Variant = _host.resolve_actor(CutsceneScript.unit_ref(_cutscene, key))
	if handle == null:
		_warn("演员不存在：%s" % key)
	_handles[key] = handle
	return handle


## 目标（格子或演员键）→ 世界坐标；演员不存在返回 null。
func _world(target: Variant) -> Variant:
	if target is Vector2i:
		return _host.cell_world(target)
	var handle: Variant = _actor(String(target))
	return null if handle == null else _host.actor_world(handle)


## 等某演员的异步走位结束（同一演员的动作串行）。
func _idle(key: String) -> void:
	while _busy.has(key):
		await _settled


func _join() -> void:
	while not _busy.is_empty():
		await _settled


func _sleep(seconds: float) -> void:
	var left := seconds
	while left > 0.0 and not skipping and is_inside_tree():
		await get_tree().process_frame
		left -= get_process_delta_time()


func _warn(message: String) -> void:
	var text := "[cutscene] %s：%s" % [String(_cutscene.get("id", "")), message]
	warnings.append(text)
	push_warning(text)
