## 操作表由设置单例安装。方向和确认同时写入 Godot 原生 UI 动作，菜单与地图共用改键。
extends RefCounted

const DIRECTIONS := {"up": Vector2i.UP, "down": Vector2i.DOWN, "left": Vector2i.LEFT, "right": Vector2i.RIGHT}
const UI := {"up": "ui_up", "down": "ui_down", "left": "ui_left", "right": "ui_right",
	"accept": "ui_accept", "cancel": "ui_cancel"}
const EXTRA := {"up": [KEY_UP], "down": [KEY_DOWN], "left": [KEY_LEFT], "right": [KEY_RIGHT],
	"accept": [KEY_ENTER, KEY_KP_ENTER], "cancel": [KEY_ESCAPE], "interact": [KEY_ENTER, KEY_KP_ENTER]}
## 中文名、可改键盘主键、手柄按钮（或摇杆轴与方向）、手柄键帽。
const ACTIONS := {
	"up": ["向上", KEY_W, JOY_BUTTON_DPAD_UP, "↑"],
	"down": ["向下", KEY_S, JOY_BUTTON_DPAD_DOWN, "↓"],
	"left": ["向左", KEY_A, JOY_BUTTON_DPAD_LEFT, "←"],
	"right": ["向右", KEY_D, JOY_BUTTON_DPAD_RIGHT, "→"],
	"accept": ["确认", KEY_J, JOY_BUTTON_A, "A"],
	"cancel": ["返回", KEY_K, JOY_BUTTON_B, "B"],
	"previous": ["上一名可行动单位", KEY_Q, JOY_BUTTON_LEFT_SHOULDER, "LB"],
	"next": ["下一名可行动单位", KEY_E, JOY_BUTTON_RIGHT_SHOULDER, "RB"],
	"rotate_left": ["镜头左转", KEY_Z, [JOY_AXIS_RIGHT_X, -1], "右杆←"],
	"rotate_right": ["镜头右转", KEY_X, [JOY_AXIS_RIGHT_X, 1], "右杆→"],
	"projection": ["切换视角", KEY_V, JOY_BUTTON_RIGHT_STICK, "RS"],
	"reset_camera": ["复位镜头", KEY_R, JOY_BUTTON_LEFT_STICK, "LS"],
	"danger": ["敌方威胁范围", KEY_T, JOY_BUTTON_Y, "Y"],
	"all_danger": ["全体威胁范围", KEY_G, JOY_BUTTON_X, "X"],
	"intel": ["战场情报", KEY_I, JOY_BUTTON_START, "Start"],
	"end_turn": ["结束回合", KEY_Y, JOY_BUTTON_BACK, "View"],
	"tutorial": ["重看教学", KEY_F1, [JOY_AXIS_RIGHT_Y, -1], "右杆↑"],
	"pan": ["拖动地图 / 跳过演出", KEY_SPACE, [JOY_AXIS_TRIGGER_LEFT, 1], "LT"],
	"speed": ["加速 / 奔跑", KEY_SHIFT, [JOY_AXIS_TRIGGER_RIGHT, 1], "RT"],
	"attack": ["行动菜单 · 攻击 / 战技", KEY_1, JOY_BUTTON_X, "X"],
	"item": ["行动菜单 · 物品", KEY_3, JOY_BUTTON_Y, "Y"],
	"wait": ["行动菜单 · 待命", KEY_4, JOY_BUTTON_RIGHT_SHOULDER, "RB"],
	"journal": ["城镇 · 任务日志", KEY_J, JOY_BUTTON_Y, "Y"],
	"interact": ["城镇 · 互动", KEY_E, JOY_BUTTON_A, "A"],
	"town_menu": ["城镇 · 菜单", KEY_M, JOY_BUTTON_START, "Start"],
	"mount": ["城镇 · 骑乘", KEY_G, JOY_BUTTON_X, "X"],
	"outfit": ["城镇 · 换装", KEY_P, JOY_BUTTON_BACK, "View"],
	"party": ["城镇 · 跟随", KEY_F, JOY_BUTTON_LEFT_SHOULDER, "LB"],
	"costume": ["城镇 · 职业装束", KEY_C, JOY_BUTTON_RIGHT_SHOULDER, "RB"],
	"cinematic": ["城镇 · 隐藏界面", KEY_H, JOY_BUTTON_LEFT_STICK, "LS"],
}
const TOWN := ["journal", "interact", "town_menu", "mount", "outfit", "party", "costume", "cinematic"]
const SHARED := ["up", "down", "left", "right", "cancel", "pan", "speed", "projection", "rotate_left", "rotate_right"]
const MENU := {"up": KEY_UP, "down": KEY_DOWN, "left": KEY_LEFT, "right": KEY_RIGHT,
	"accept": KEY_ENTER, "attack": KEY_1, "item": KEY_3, "wait": KEY_4}
static var using_pad := false


static func conflict(id: String, code: int, keys: Dictionary) -> String:
	if not ACTIONS.has(id) or code <= 0 or code in [KEY_CTRL, KEY_META, KEY_ALT, KEY_TAB, KEY_F8, KEY_B] \
			or OS.get_keycode_string(code).is_empty():
		return "该键不可用，请重新选择。"
	for other: String in ACTIONS:
		if code in EXTRA.get(other, []):
			return "此键保留给「%s」。" % ACTIONS[other][0]
		if id == other or (id not in SHARED and other not in SHARED and (id in TOWN) != (other in TOWN)):
			continue
		if code == keys.get(other, ACTIONS[other][1]):
			return "与「%s」冲突，请重新选择。" % ACTIONS[other][0]
	return ""


static func _key(code: int) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	return event


static func _axis(axis: int, value: float) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.device = -1
	event.axis = axis
	event.axis_value = value
	return event


static func install(keys: Dictionary) -> void:
	for id: String in ACTIONS:
		var spec: Array = ACTIONS[id]
		var events := [_key(keys.get(id, spec[1]))]
		for code: int in EXTRA.get(id, []):
			events.append(_key(code))
		if spec[2] is Array:
			events.append(_axis(spec[2][0], spec[2][1]))
		else:
			var button := InputEventJoypadButton.new()
			button.device = -1
			button.button_index = spec[2]
			events.append(button)
		if DIRECTIONS.has(id):
			var direction: Vector2i = DIRECTIONS[id]
			events.append(_axis(JOY_AXIS_LEFT_X if direction.x else JOY_AXIS_LEFT_Y, direction.x + direction.y))
		var actions := ["tactics_" + id]
		if UI.has(id):
			actions.append(UI[id])
		if id == "cancel":
			actions.append("menu_back")
		for action: String in actions:
			if not InputMap.has_action(action):
				InputMap.add_action(action)
			InputMap.action_erase_events(action)
			for event: InputEvent in events:
				InputMap.action_add_event(action, event)
	if keys.get("pan", KEY_SPACE) == KEY_SPACE:
		InputMap.action_add_event("ui_accept", _key(KEY_SPACE))
	if not InputMap.has_action("tactics_building"):
		InputMap.add_action("tactics_building")
		InputMap.action_add_event("tactics_building", _key(KEY_B))


# 只处理同一竖列的首尾循环，列表内部移动和显式焦点路径交给 Godot。
static func wrap_button_list(event: InputEvent, focused: Control) -> bool:
	if not focused is BaseButton:
		return false
	var up := event.is_action_pressed(&"ui_up", true)
	if not up and not event.is_action_pressed(&"ui_down", true):
		return false
	var neighbor := focused.focus_neighbor_top if up else focused.focus_neighbor_bottom
	if not neighbor.is_empty():
		return false
	var list := focused.get_parent()
	if not ((list is BoxContainer and list.vertical) or (list is GridContainer and list.columns == 1)):
		return false
	var first: BaseButton
	var last: BaseButton
	for child in list.get_children():
		if not child is BaseButton or child.disabled or child.focus_mode != Control.FOCUS_ALL:
			continue
		if not child.is_visible_in_tree() or child.is_queued_for_deletion():
			continue
		if first == null:
			first = child
		last = child
	if first == last or focused != (first if up else last):
		return false
	var target := last if up else first
	target.grab_focus()
	return true


static func watch(node: Node, update: Callable) -> void:
	if not node.is_inside_tree():
		node.tree_entered.connect(watch.bind(node, update), CONNECT_ONE_SHOT)
		return
	var settings := node.get_node("/root/Settings")
	settings.controls_changed.connect(update)
	node.tree_exiting.connect(func(): settings.controls_changed.disconnect(update), CONNECT_ONE_SHOT)
	update.call()


static func pressed(event: InputEvent, id: String, repeat := false) -> bool:
	if event is InputEventKey and (event.is_command_or_control_pressed() or event.alt_pressed):
		return false
	return event.is_action_pressed("tactics_" + id, repeat, event is InputEventJoypadMotion)


static func first(event: InputEvent, actions: Array) -> String:
	for id: String in actions:
		if pressed(event, id, DIRECTIONS.has(id)):
			return id
	return ""


static func label(id: String, pad := using_pad) -> String:
	if pad:
		return ACTIONS[id][3]
	var action := "tactics_" + id
	var code: int = ACTIONS[id][1]
	if InputMap.has_action(action):
		code = InputMap.action_get_events(action)[0].keycode
	return OS.get_keycode_string(code)
