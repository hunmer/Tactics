## cutscene_player_contract.gd — 地图剧场播放器：步骤顺序、异步走位与 join、同一演员串行、
## 台词打字机与点击推进、旁白对话框、说话人离屏先移镜头、坏引用降级、Esc 跳过到终态。
## 用替身 host 记录调用，不实例化地图场景。
extends SceneTree

const Cutscene := preload("res://scripts/story/cutscene_script.gd")
const Player := preload("res://scripts/story/cutscene_player.gd")

var _fails := 0


## 替身舞台：演员是字符串句柄，走位用帧数模拟耗时。
class FakeHost:
	extends RefCounted
	var log: Array[String] = []
	var tree: SceneTree
	var cells := {"hero": Vector2i(0, 0), "envoy": Vector2i(5, 0), "keeper": Vector2i(9, 0)}
	var visible := {"hero": true, "envoy": true, "keeper": false}
	var move_frames := 3
	var box_frames := 1
	var bubble := ""
	var revealed := 0.0

	func begin(cutscene: Dictionary) -> void: log.append("begin:" + String(cutscene.id))
	func finish() -> void: log.append("finish")
	func resolve_actor(ref: String) -> Variant:
		var map := {"@leader": "hero", "npc_noble": "envoy", "npc_innkeeper": "keeper"}
		return map.get(ref, null)
	func actor_world(handle: String) -> Vector3: return Vector3(cells[handle].x, 0, cells[handle].y)
	func cell_world(cell: Vector2i) -> Vector3: return Vector3(cell.x, 0, cell.y)
	func on_screen(handle: String) -> bool: return visible[handle]
	func set_cinematic(on: bool) -> void: log.append("cinematic:%s" % on)
	func follow(handle: Variant) -> void: log.append("follow:%s" % ("-" if handle == null else handle))
	func focus_camera(world: Vector3, seconds: float) -> void:
		log.append("camera:%d,%d@%s" % [int(world.x), int(world.z), "0" if seconds == 0.0 else "t"])
	func move_actor(handle: String, to: Variant, run: bool, instant: bool) -> bool:
		var goal: Vector2i = cells[to] + Vector2i.LEFT if to is String else to
		log.append("move:%s>%d,%d%s%s" % [handle, goal.x, goal.y, " run" if run else "", " instant" if instant else ""])
		if not instant:
			for i in move_frames:
				await tree.process_frame
		cells[handle] = goal
		visible[handle] = true
		log.append("arrive:" + handle)
		return true
	func face(handle: String, world: Vector3) -> void: log.append("face:%s>%d" % [handle, int(world.x)])
	func place_actor(handle: String, to: Variant) -> void:
		log.append("place:%s>%s" % [handle, to])
		visible[handle] = to != null
	func set_weather(mode: String, level: int) -> void: log.append("weather:%s:%d" % [mode, level])
	func show_bubble(handle: String, text: String) -> void:
		bubble = text
		log.append("bubble:%s:%s" % [handle, text])
	func reveal_bubble(progress: float) -> void: revealed = progress
	func hide_bubble() -> void: bubble = ""
	func say_box(said: Dictionary) -> void:
		log.append("box:%s:%s" % [said.speaker_name, said.text])
		for i in box_frames:
			await tree.process_frame
	func cancel_box() -> void: log.append("cancel_box")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _check_sequence()
	await _check_stage_ops()
	await _check_replay()
	await _check_advance()
	await _check_skip()
	if _fails == 0:
		print("CUTSCENE_PLAYER_CONTRACT_OK")
	quit(1 if _fails > 0 else 0)


func _captions() -> Dictionary:
	return {"speakers": {"narrator": {"name": ""}, "envoy": {"name": "[议员]"}},
		"scenes": [{"id": "s", "lines": [
			{"speaker": "narrator", "text": "旁白"},
			{"speaker": "envoy", "emotion": "angry", "text": "不准进城"},
		]}]}


func _cutscene(steps: Array) -> Dictionary:
	var parsed := Cutscene.parse([{"id": "demo", "captions": {"chapter": "c", "scene": "s"},
		"cast": {"hero": "@leader", "envoy": "npc_noble", "keeper": "npc_innkeeper"}, "steps": steps}])
	_check(parsed.warnings.is_empty(), "剧场合法：%s" % str(parsed.warnings))
	return parsed.cutscenes[0]


func _player() -> Player:
	var player := Player.new()
	player.auto_advance_seconds = 0.0
	root.add_child(player)
	return player


func _host() -> FakeHost:
	var host := FakeHost.new()
	host.tree = self
	return host


## 出场、退场和天气按顺序执行，退场先等该演员走完。
func _check_stage_ops() -> void:
	var host := _host()
	var player := _player()
	await player.play(_cutscene([
		{"op": "place", "actor": "keeper", "to": [1, 2]},
		{"op": "move", "actor": "hero", "to": [3, 3], "async": true},
		{"op": "weather", "mode": "snow"},
		{"op": "weather", "mode": "snow", "level": 5},
		{"op": "weather", "mode": "rain", "level": 2},
		{"op": "weather", "mode": "fog"},
		{"op": "weather", "mode": "fog", "level": 1},
		{"op": "weather", "mode": "sandstorm", "level": 4},
		{"op": "place", "actor": "hero", "to": null},
	]), host, _captions())
	var expected: Array[String] = ["begin:demo", "place:keeper>(1, 2)", "move:hero>3,3",
		"weather:snow:3", "weather:snow:5", "weather:rain:2", "weather:fog:3", "weather:fog:1", "weather:sandstorm:4",
		"arrive:hero", "place:hero><null>", "finish"]
	_check(host.log == expected, "落位与天气顺序：%s" % str(host.log))
	player.queue_free()


## 顺序、异步走位与 join、同一演员串行、旁白框、离屏说话人先移镜头、坏引用降级。
func _check_sequence() -> void:
	var cutscene := _cutscene([
		{"op": "cinematic", "on": true},
		{"op": "camera", "focus": "envoy", "seconds": 0.5},
		{"op": "say", "line": 0},
		{"op": "follow", "actor": "hero"},
		{"op": "move", "actor": "hero", "to": "envoy"},
		{"op": "face", "actor": "envoy", "to": "hero"},
		{"op": "say", "line": 1},
		{"op": "move", "actor": "keeper", "to": [6, 0], "async": true},
		{"op": "face", "actor": "hero", "to": [9, 9]},
		{"op": "face", "actor": "keeper", "to": "hero"},
		{"op": "move", "actor": "ghost", "to": [1, 1]},
		{"op": "say", "actor": "keeper", "text": "到了"},
		{"op": "move", "actor": "hero", "to": [0, 3], "async": true, "run": true},
		{"op": "cinematic", "on": false},
	])
	var host := _host()
	var player := _player()
	await player.play(cutscene, host, _captions())
	var expected: Array[String] = [
		"begin:demo", "cinematic:true", "camera:5,0@t", "box::旁白", "follow:hero",
		"move:hero>4,0", "arrive:hero", "face:envoy>4", "bubble:envoy:不准进城",
		"move:keeper>6,0", "face:hero>9",
		"arrive:keeper", "face:keeper>4",
		"bubble:keeper:到了",
		"move:hero>0,3 run", "cinematic:false", "arrive:hero", "finish",
	]
	_check(host.log == expected, "步骤顺序\n实际 %s\n期望 %s" % [str(host.log), str(expected)])
	_check(player.warnings.size() == 1 and player.warnings[0].contains("ghost"), "缺席演员跳过并记 warning")
	_check(player.steps_done == 14 and not player.playing, "全部步骤计数、播放结束")
	player.queue_free()
	await process_frame


## 打字机：首次点击补全文本，第二次点击推进；离屏说话人先移镜头。
func _check_advance() -> void:
	var cutscene := _cutscene([{"op": "say", "actor": "keeper", "text": "一段很长很长的台词"}])
	var host := _host()
	var player := Player.new()
	root.add_child(player)
	var done := [false]
	player.finished.connect(func() -> void: done[0] = true)
	player.play(cutscene, host, {})
	await process_frame
	_check(host.log.has("camera:9,0@t"), "说话人离屏时先移镜头")
	_check(host.bubble == "一段很长很长的台词" and host.revealed < 1.0, "打字机从头显示")
	player.advance()
	_check(is_equal_approx(host.revealed, 1.0) and not done[0], "首次推进补全文本")
	player.advance()
	await process_frame
	_check(done[0] and host.bubble == "", "再次推进结束台词并收起气泡")
	player.queue_free()
	await process_frame


func _check_replay() -> void:
	var cutscene := _cutscene([
		{"op": "camera", "focus": "hero"},
		{"op": "say", "line": 0},
		{"op": "move", "actor": "hero", "to": [4, 2], "async": true},
		{"op": "weather", "mode": "rain", "level": 2},
		{"op": "camera", "focus": "hero"},
		{"op": "say", "line": 1},
	])
	var host := _host()
	var player := _player()
	await player.play(cutscene, host, _captions(), 4)
	var expected: Array[String] = ["begin:demo", "camera:0,0@0", "move:hero>4,2 instant", "arrive:hero",
		"weather:rain:2", "camera:4,2@t", "bubble:envoy:不准进城", "finish"]
	_check(host.log == expected and not player.skipping, "复原走位与天气，从所选镜头正常播完 %s" % str(host.log))
	player.queue_free()


## Esc 跳过：当前气泡立即收起，之后的走位瞬移、台词与等待略过，终态一致。
func _check_skip() -> void:
	var cutscene := _cutscene([
		{"op": "say", "actor": "hero", "text": "等我说完"},
		{"op": "wait", "seconds": 20},
		{"op": "camera", "focus": [3, 3], "seconds": 2},
		{"op": "move", "actor": "hero", "to": [7, 7], "async": true},
		{"op": "say", "line": 1},
		{"op": "say", "line": 0},
	])
	var host := _host()
	var player := Player.new()
	root.add_child(player)
	var done := [false]
	player.finished.connect(func() -> void: done[0] = true)
	player.play(cutscene, host, _captions())
	await process_frame
	var key := InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = true
	root.push_input(key)
	await process_frame
	await process_frame
	_check(done[0] and player.skipping, "Esc 跳过后立即播完")
	_check(host.log.has("camera:3,3@0") and host.log.has("move:hero>7,7 instant"), "跳过后镜头与走位瞬时到终态")
	_check(host.cells.hero == Vector2i(7, 7), "终点格一致")
	_check(not host.log.any(func(entry: String) -> bool: return entry.begins_with("box:")), "跳过后不再弹台词")
	player.queue_free()
	await process_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_fails += 1
		push_error("[cutscene_player] " + message)
