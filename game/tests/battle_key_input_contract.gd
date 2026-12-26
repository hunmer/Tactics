## battle_key_input_contract.gd — 战斗按键路由、光标重复与单次操作回归。
extends SceneTree

var failures: Array[String] = []
var routed_count: int = 0
const Bindings := preload("res://scripts/input_bindings.gd")


func _initialize() -> void:
	call_deferred("_run")


func _on_routed() -> void:
	routed_count += 1


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)


func _run() -> void:
	var battle_script := load("res://scripts/scenes/battle.gd") as GDScript
	if battle_script == null or not battle_script.can_instantiate():
		push_error("战斗脚本无法实例化，终止按键契约")
		quit(1)
		return
	var battle: Node = battle_script.new()
	Bindings.install({})
	var event := InputEventKey.new()
	event.pressed = true
	var route: Dictionary = battle._controls.key_route()
	for code: Key in [KEY_T, KEY_G, KEY_J, KEY_ENTER, KEY_K, KEY_ESCAPE, KEY_Z, KEY_X]:
		event.keycode = code
		var mapped := Bindings.first(event, route.keys())
		var expected: String = {KEY_T: "danger", KEY_G: "all_danger", KEY_J: "accept", KEY_ENTER: "accept",
			KEY_K: "cancel", KEY_ESCAPE: "cancel", KEY_Z: "rotate_left", KEY_X: "rotate_right"}[code]
		_expect(mapped == expected and route[expected].is_valid(), "默认键 %s 应映射 %s" % [OS.get_keycode_string(code), expected])
	for key in [KEY_Z, KEY_X]:
		var rotate: Callable = route["rotate_left" if key == KEY_Z else "rotate_right"]
		_expect(rotate.get_method() == &"_rotate_camera" and rotate.get_bound_arguments() == [-1 if key == KEY_Z else 1],
			"Z/X 应分别向左、向右旋转镜头")
	var directions := {
		KEY_W: Vector2i.UP, KEY_UP: Vector2i.UP,
		KEY_S: Vector2i.DOWN, KEY_DOWN: Vector2i.DOWN,
		KEY_A: Vector2i.LEFT, KEY_LEFT: Vector2i.LEFT,
		KEY_D: Vector2i.RIGHT, KEY_RIGHT: Vector2i.RIGHT,
	}
	var probe_route := {}
	for key: Key in directions:
		var direction: Vector2i = directions[key]
		event.keycode = key
		var action := Bindings.first(event, route.keys())
		var handler: Callable = route[action]
		_expect(handler.get_method() == &"_move_cursor" and handler.get_bound_arguments() == [direction.x, direction.y],
			"%s 应绑定到对应的光标方向" % OS.get_keycode_string(key))
		probe_route[action] = Callable(self, "_on_routed")
	battle._controls.set("_key_handlers", probe_route)
	for key: Key in directions:
		routed_count = 0
		event.keycode = key
		event.pressed = true
		event.echo = false
		battle._unhandled_input(event)
		event.echo = true
		battle._unhandled_input(event)
		event.pressed = false
		event.echo = false
		battle._unhandled_input(event)
		_expect(routed_count == 2,
			"%s 应在按下和重复时各移动一格，松开时不移动" % OS.get_keycode_string(key))
	battle._controls.set("_key_handlers", {"accept": Callable(self, "_on_routed"), "cancel": Callable(self, "_on_routed")})
	for key: Key in [KEY_J, KEY_K]:
		routed_count = 0
		event.keycode = key
		event.pressed = true
		battle._unhandled_input(event)
		event.echo = true
		battle._unhandled_input(event)
		event.pressed = false
		event.echo = false
		battle._unhandled_input(event)
		_expect(routed_count == 1, "J/K 单次按下仅触发一次")
	event.keycode = KEY_F12
	event.pressed = true
	battle._unhandled_input(event)
	_expect(routed_count == 1, "未绑定键应安全忽略")
	Bindings.install({"accept": KEY_U})
	event.keycode = KEY_J
	battle._unhandled_input(event)
	_expect(routed_count == 1 and not event.is_action_pressed("ui_accept"), "旧确认键不再生效")
	event.keycode = KEY_U
	battle._unhandled_input(event)
	_expect(routed_count == 2 and event.is_action_pressed("ui_accept"), "新确认键同步地图与焦点")
	var pad := InputEventJoypadButton.new()
	for key: int in [JOY_BUTTON_A, JOY_BUTTON_B]:
		pad.button_index = key
		pad.pressed = true
		_expect(pad.is_action_pressed("ui_accept" if key == JOY_BUTTON_A else "ui_cancel"), "手柄确认与返回")
		battle._unhandled_input(pad)
		pad.pressed = false
		battle._unhandled_input(pad)
	_expect(routed_count == 4, "手柄 A 与 B 每次按下触发一次")
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_X
	stick.axis_value = -1
	_expect(Bindings.first(stick, route.keys()) == "left" and stick.is_action_pressed("ui_left"), "左摇杆映射光标与菜单")
	stick.axis_value = 0.15
	_expect(Bindings.first(stick, route.keys()).is_empty(), "摇杆回中不误触")
	stick.axis = JOY_AXIS_RIGHT_X
	stick.axis_value = 1
	_expect(Bindings.first(stick, route.keys()) == "rotate_right", "右摇杆左右旋转")
	Bindings.install({})
	battle.free()
	if failures.is_empty():
		print("BATTLE_KEY_INPUT_CONTRACT_OK")
	quit(0 if failures.is_empty() else 1)
