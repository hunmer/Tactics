## 可滚动的 SRPG 对话框与左右立绘，推进和分支通过 action 回传。
extends SrpgView

const Ui = preload("res://ui/srpg/srpg_ui.gd")
const Assets = preload("res://ui/srpg/srpg_assets.gd")

const PORTRAIT_FADE_OUT := 0.10
const PORTRAIT_FADE_IN := 0.15

var _portrait_fade: Tween
var _target_left: Texture2D
var _target_right: Texture2D
var _stage: Control
var _left: TextureRect
var _right: TextureRect
var _title: Label
var _heading: Label
var _speaker_row: HBoxContainer
var _back: SrpgButton
var _text_scroll: PixelScroll
var _text: Label
var _choices: HFlowContainer
var _hint: Label
var _advance: SrpgButton
var _skip: SrpgButton


func _init() -> void:
	super._init()
	screen_id = "dialogue"
	var layout := preload("res://ui/layouts/dialogue.tscn").instantiate()
	add_child(layout)
	_stage = layout.get_node("%Stage")
	_left = layout.get_node("%DialogueLeftPortrait")
	_right = layout.get_node("%DialogueRightPortrait")
	_title = layout.get_node("%Title")
	_heading = layout.get_node("%DialogueHeading")
	_speaker_row = layout.get_node("%SpeakerRow")
	_speaker_row.get_parent().resized.connect(_fit_speaker_name)
	_back = layout.get_node("%Back")
	_text_scroll = layout.get_node("%DialogueTextScroll")
	_text = layout.get_node("%DialogueText")
	_choices = layout.get_node("%Choices")
	_hint = layout.get_node("%DialogueHint")
	_advance = layout.get_node("%DialogueAdvance")
	_skip = layout.get_node("%Skip")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.resized.connect(_layout_portraits)
	_back.pressed.connect(_request.bind("dialogue.back"))
	_text_scroll.gui_input.connect(_on_text_input)
	_advance.pressed.connect(_request.bind("dialogue.advance"))
	_skip.pressed.connect(_request.bind("dialogue.skip"))


## 以面板宽度为准，避免长名牌撑大容器后无法跟随窗口缩小。
func _fit_speaker_name() -> void:
	var panel := _speaker_row.get_parent_control()
	var padding := _heading.get_parent_control()
	var available := panel.size.x + _speaker_row.offset_right - _speaker_row.offset_left
	available -= padding.get_theme_constant("margin_left") + padding.get_theme_constant("margin_right")
	var font := _heading.get_theme_font("font")
	var font_size := _heading.get_theme_font_size("font_size")
	var width := font.get_string_size(_heading.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	_heading.custom_minimum_size.x = clampf(ceilf(width), 0.0, maxf(0.0, available))


func _layout_portraits() -> void:
	var width := maxf(0.0, minf((_stage.size.x - ComponentThemeScript.SPACE_MD) * 0.5, ComponentThemeScript.SRPG_DIALOG_PORTRAIT_WIDTH))
	var height := minf(_stage.size.y, ComponentThemeScript.SRPG_BUST_HEIGHT)
	_left.size = Vector2(width, height)
	_right.size = _left.size
	_left.position = Vector2(0.0, _stage.size.y - height)
	_right.position = Vector2(_stage.size.x - width, _left.position.y)


## 仅章回对话启用。立绘容器独立渐变，不影响背景转场或文字。
func _set_portraits(left: Texture2D, right: Texture2D) -> void:
	var animate := bool(model.get("fade_portraits", false)) and not reduce_motion and is_inside_tree()
	if animate and left == _target_left and right == _target_right:
		return
	_target_left = left
	_target_right = right
	if _portrait_fade != null and _portrait_fade.is_valid():
		_portrait_fade.kill()
	if not animate:
		_stage.modulate.a = 1.0
		_apply_portraits()
		return
	_portrait_fade = create_tween()
	if _left.texture != null or _right.texture != null:
		_portrait_fade.tween_property(_stage, "modulate:a", 0.0, PORTRAIT_FADE_OUT)
		_portrait_fade.tween_callback(_apply_portraits)
	else:
		_stage.modulate.a = 0.0
		_apply_portraits()
	if left != null or right != null:
		_portrait_fade.tween_property(_stage, "modulate:a", 1.0, PORTRAIT_FADE_IN)
	elif _left.texture == null and _right.texture == null:
		_portrait_fade.kill()


func _apply_portraits() -> void:
	_left.texture = _target_left
	_right.texture = _target_right


func _rebuild_portraits() -> void:
	var left_value := str(model.get("left_portrait", ""))
	var right_value := str(model.get("right_portrait", ""))
	# 自定义立绘：left_texture/right_texture 直接给 Texture2D（工作室对话立绘）；
	# 未提供时回退内置立绘解析（left_portrait 为内置素材名）。
	var left_texture: Variant = model.get("left_texture")
	var right_texture: Variant = model.get("right_texture")
	var left_is_texture := left_texture is Texture2D
	var right_is_texture := right_texture is Texture2D
	_set_portraits(
		left_texture if left_is_texture else Assets.portrait(left_value, true),
		right_texture if right_is_texture else Assets.portrait(right_value, true),
	)
	_left.flip_h = bool(model.get("left_flip_h", false if left_is_texture else Assets.should_flip(left_value, "left")))
	_right.flip_h = bool(model.get("right_flip_h", false if right_is_texture else Assets.should_flip(right_value, "right")))
	var active := str(model.get("active_side", "left"))
	var single := bool(model.get("fade_portraits", false))
	_left.modulate.a = 1.0 if single or active == "left" else 0.42
	_right.modulate.a = 1.0 if single or active == "right" else 0.42


func _rebuild() -> void:
	var battle_mode := bool(model.get("battle_mode", false))
	# 战斗中隐藏立绘，名牌仍按发言人站位换边。
	_speaker_row.alignment = BoxContainer.ALIGNMENT_END if model.get("active_side") == "right" else BoxContainer.ALIGNMENT_BEGIN
	_stage.visible = not battle_mode
	_title.visible = not battle_mode
	if not battle_mode:
		_rebuild_portraits()
	_title.text = str(model.get("chapter_title", "剧情"))
	var speaker := str(model.get("speaker", "未知")).strip_edges().replace("\n", " ")
	var speaker_title := str(model.get("speaker_title", "")).strip_edges().replace("\n", " ")
	_heading.text = speaker if speaker_title.is_empty() else "%s · %s" % [speaker, speaker_title]
	_speaker_row.visible = not speaker.is_empty()
	_fit_speaker_name()
	var color: Variant = model.get("speaker_color")
	if color is Color:
		_heading.add_theme_color_override("font_color", color)
	else:
		_heading.remove_theme_color_override("font_color")
	_back.visible = not battle_mode and bool(model.get("show_back", true))
	_text.text = str(model.get("text", model.get("placeholder_notice", "对话数据未接入")))
	set_text_reveal(int(model.get("visible_characters", -1)))
	_text_scroll.scroll_vertical = 0
	_hint.text = str(model.get("hint", ""))
	_advance.text = str(model.get("advance_text", "继续"))
	_skip.text = "退出对话" if battle_mode else "跳过"
	_skip.visible = bool(model.get("show_skip", true))
	_skip.disabled = not bool(model.get("can_skip", false))
	var choices: Array = model.get("choices", [])
	_advance.disabled = not bool(model.get("can_advance", choices.is_empty()))
	Ui.clear_children(_choices)
	_choices.visible = not choices.is_empty()
	for value: Variant in choices:
		var choice: Dictionary = value if value is Dictionary else {"id": str(value), "label": str(value)}
		var choice_id := str(choice.get("id", ""))
		var button := Ui.button(str(choice.get("label", choice_id)))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.disabled = not bool(choice.get("enabled", true))
		button.pressed.connect(func() -> void: emit_action("dialogue.choice", {"choice_id": choice_id}))
		_choices.add_child(button)


func set_text_reveal(count: int) -> void:
	_text.visible_characters = count


func set_hint(text: String) -> void:
	_hint.text = text


func _request(action: String) -> void:
	emit_action(action, {"chapter_id": str(model.get("chapter_id", ""))})


func _on_text_input(event: InputEvent) -> void:
	if not bool(model.get("advance_on_text_click", false)):
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		_text_scroll.accept_event()
		_request("dialogue.advance")
