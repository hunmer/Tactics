## scripts/scenes/campaign_modal.gd — 冒险 UI 模态弹层（确认/输入/通知）
##
## PixelPanel + PixelCenter 组合。打开时对背景层做确定性焦点陷阱：
## 收集并临时禁用背景层全部可聚焦控件（不依赖引擎版本的递归焦点开关），
## 关闭时恢复并把焦点还给打开前的焦点控件；ESC 等价「取消」。
## 按钮一律 UIFactory（禁直预加载 pixel_button，全局 Sfx 发声）。
extends Control

signal chosen(action_id: String)

const UIThemeScript = preload("res://scripts/ui/ui_theme.gd")
const UIFactoryScript = preload("res://scripts/ui/ui_factory.gd")
const ComponentThemeScript = preload("res://ui/theme/component_theme.gd")
const CampaignFormatScript = preload("res://scripts/scenes/campaign_format.gd")
const PixelHBoxScript = preload("res://ui/components/pixel_h_box.gd")
const SrpgUi = preload("res://ui/srpg/srpg_ui.gd")

var srpg_style := false
var _input_edit: LineEdit
var _difficulty_group: ButtonGroup
var _difficulty_buttons: Array[Button] = []
var _scope: Node
var _cancelable := true
var _cancel_on_b := false
var _default_focus: Control
var _first_button: Button
var _previous_focus: Control
var _focus_disabled: Array = []
var _closing := false


## 构建弹层视觉树（加入场景树前调用）。
## actions: [{text:String, semantic:int(0/1/2), id:String, focus:bool}]；
## want_input 时提供输入框并默认聚焦输入框；scope_focus 为要屏蔽焦点的背景层。
## difficulty_options（可选）：[{id, label}] 选项组，非空时渲染互斥 toggle 按钮
## （PixelButton 语义变体 + ButtonGroup），difficulty_default 为默认选中 id。
func build(
	title: String,
	message: String,
	actions: Array,
	scope_focus: Node,
	want_input: bool = false,
	input_placeholder: String = "",
	input_default: String = "",
	cancelable: bool = true,
	difficulty_options: Array = [],
	difficulty_default: String = "",
	presentation: Dictionary = {}
) -> void:
	_scope = scope_focus
	_cancelable = cancelable
	_cancel_on_b = bool(presentation.get("close_button", false))
	name = "CampaignModal"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 整层拦截鼠标，屏蔽下方屏幕的点击（子内容在其上正常接收）。
	mouse_filter = Control.MOUSE_FILTER_STOP

	var scene := preload("res://ui/layouts/modal.tscn") if srpg_style else preload("res://ui/layouts/pixel_modal.tscn")
	var layout := scene.instantiate()
	add_child(layout)
	if srpg_style:
		theme = ComponentThemeScript.create()
		var letter := bool(presentation.get("letter_frame", false))
		var trim := layout.get_node("%Trim") as Control
		trim.visible = letter or bool(presentation.get("ornate", false))
		if letter:
			var heading := layout.get_node("%TradeHeading") as Label
			heading.text = "◆   " + title
			heading.show()
			layout.get_node("%ModalTitle").get_parent().hide()
			layout.get_node("%Divider02").hide()
			trim.get_node("OrnateBorder").hide()
			var frame := layout.get_node("%LetterFrame") as SrpgFrame
			frame.show()
			var decor := frame.set_paper_decor(true)
			decor.floral_opacity = 0.24
			decor.gold_corner = 20
			decor.shadow_opacity = 0.35
		layout.get_node("%ModalTitle").text = title
		var icon := layout.get_node("%ModalIcon") as TextureRect
		icon.texture = SrpgAssets.ui_texture(str(presentation.get("icon", "")))
		icon.visible = icon.texture != null
		var close_button := layout.get_node("%CloseButton") as Button
		close_button.visible = _cancel_on_b
		close_button.pressed.connect(close.bind("cancel"))
	else:
		layout.get_node("%ModalPanel").title = title
	var body := layout.get_node("%ModalBody") as VBoxContainer
	var message_label := layout.get_node("%ModalMessage") as Label
	message_label.text = message
	message_label.visible = not message.is_empty()
	var edit := layout.get_node("%ModalInput") as LineEdit
	edit.visible = want_input
	if want_input:
		_input_edit = edit
		edit.placeholder_text = input_placeholder
		edit.text = input_default

	# 难度选择组（可选）：UIFactory.button(styled=false) 走 PixelButton 组件
	# 语义变体；toggle_mode + ButtonGroup 互斥，选中 id 挂按钮 meta。
	if not difficulty_options.is_empty():
		var difficulty_caption: Label = UIFactoryScript.label(
			"难度", ComponentThemeScript.FONT_CAPTION, UIThemeScript.TEXT_DIM
		)
		difficulty_caption.name = "DifficultyCaption"
		body.add_child(difficulty_caption)
		var difficulty_row := PixelHBoxScript.new()
		difficulty_row.name = "DifficultyRow"
		body.add_child(difficulty_row)
		_difficulty_group = ButtonGroup.new()
		for opt: Variant in difficulty_options:
			var spec: Dictionary = opt
			var option_id := String(spec.get("id", ""))
			var toggle: Button = UIFactoryScript.button(
				String(spec.get("label", option_id)), Callable(), "", false
			)
			toggle.name = "Difficulty_%s" % option_id
			toggle.set_meta("difficulty_id", option_id)
			toggle.toggle_mode = true
			toggle.button_group = _difficulty_group
			toggle.button_pressed = option_id == difficulty_default
			difficulty_row.add_child(toggle)
			_difficulty_buttons.append(toggle)

	var supplemental := presentation.get("body") as Control
	if supplemental != null:
		body.add_child(supplemental)
	var row := layout.get_node("%ModalActions") as HBoxContainer
	body.move_child(row, -1)

	for action: Variant in actions:
		var spec: Dictionary = action
		var action_id := String(spec.get("id", "ok"))
		var button: Button
		var semantic := clampi(int(spec.get("semantic", 1)), 0, 2)
		var text := str(spec.get("text", "确定"))
		if srpg_style:
			var skins := [ComponentThemeScript.SRPG_PLAQUE_BUTTON, ComponentThemeScript.SRPG_PLAQUE_SECONDARY, ComponentThemeScript.SRPG_PLAQUE_DANGER]
			button = SrpgUi.button(text, "", skins[semantic])
			button.custom_minimum_size.x = 116
		else:
			button = UIFactoryScript.button(text, Callable(), "", false)
			button.set("semantic", semantic)
		button.name = "Action_%s" % action_id
		if _first_button == null:
			_first_button = button
		if bool(spec.get("focus", false)):
			_default_focus = button
		var handler: Callable = spec.get("handler", Callable())
		button.pressed.connect(handler if handler.is_valid() else _on_action.bind(action_id))
		row.add_child(button)


## 进入场景树后调用：启用焦点陷阱并抓默认焦点。
func open() -> void:
	_previous_focus = get_viewport().gui_get_focus_owner()
	_focus_disabled.clear()
	if _scope != null:
		for node: Variant in _scope.find_children("*", "Control", true, false):
			var control := node as Control
			if control != self and not is_ancestor_of(control) and control.focus_mode != Control.FOCUS_NONE:
				_focus_disabled.append([control, control.focus_mode])
				control.focus_mode = Control.FOCUS_NONE
	# 默认焦点：带输入框时输入框优先（caret 到末尾），否则取 spec 标记的
	# focus 按钮或首按钮。spec.focus 只在不带输入框的弹窗生效。
	if _input_edit != null:
		_default_focus = _input_edit
	elif _default_focus == null:
		_default_focus = _first_button
	if CampaignFormatScript.can_grab_focus(_default_focus):
		_default_focus.grab_focus()
		if _input_edit != null and _default_focus == _input_edit:
			_input_edit.caret_column = _input_edit.text.length()


func get_input_text() -> String:
	if _input_edit == null:
		return ""
	return _input_edit.text.strip_edges()


## 当前选中的难度档 id（来自选项组按钮 meta）；无选项组或未选中返回 ""。
func get_selected_difficulty() -> String:
	if _difficulty_group == null:
		return ""
	var pressed_button: Button = _difficulty_group.get_pressed_button()
	if pressed_button == null:
		return ""
	return str(pressed_button.get_meta("difficulty_id", ""))


func close(action_id: String) -> void:
	if _closing:
		return
	_closing = true
	# 先恢复背景焦点与原焦点，再发 chosen：处理器里若开新弹窗（如空名→错误
	# 提示），新弹窗的焦点陷阱才能建立在已恢复的干净状态上。
	for pair: Variant in _focus_disabled:
		# pair[0] 可能已在弹层存活期间被释放（战斗切换/嵌套流程销毁节点）：
		# freed 对象连 `as Control` 都会报 cast 错，必须先判活再取回。
		if is_instance_valid(pair[0]):
			var control := pair[0] as Control
			control.focus_mode = pair[1]
	_focus_disabled.clear()
	if CampaignFormatScript.can_grab_focus(_previous_focus):
		_previous_focus.grab_focus()
	# 先脱离父节点再发 chosen：chosen 处理器内同步开的新弹层才能拿到干净的
	# "CampaignModal" 节点名——否则旧弹层同名未删，Godot 会把新弹层自动改名
	# （@CampaignModal@…），按名定位（测试断言/清场）全部失准。此时不 free：
	# 信号源按钮仍在 pressed 发射栈上（曾因同步 free 报 freed-while-emitted），
	# 由末尾 queue_free 延迟释放。
	var parent := get_parent()
	if parent != null:
		parent.remove_child(self)
	chosen.emit(action_id)
	queue_free()


func _on_action(action_id: String) -> void:
	close(action_id)


func _unhandled_input(event: InputEvent) -> void:
	if _cancelable and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("menu_back") or
		(_cancel_on_b and event is InputEventKey and event.keycode == KEY_B and event.pressed)):
		get_viewport().set_input_as_handled()
		close("cancel")
