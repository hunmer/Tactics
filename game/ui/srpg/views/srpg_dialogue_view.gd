## 可滚动的 SRPG 对话框与左右立绘，推进和分支通过 action 回传。
extends SrpgView

const CharacterNames := preload("res://scripts/story/character_names.gd")

const Ui = preload("res://ui/srpg/srpg_ui.gd")
const Assets = preload("res://ui/srpg/srpg_assets.gd")

var _text_speed := 40
const HISTORY_AVATAR_SIZE := 72
const PORTRAIT_FADE_OUT := 0.10
const PORTRAIT_FADE_IN := 0.15

const AUTO_DELAY := 2.0
const AUTO_MARK_INTERVAL := 0.5

var voice_player: AudioStreamPlayer
var _auto_button: SrpgButton
var _auto_enabled := false
var _auto_elapsed := 0.0
var _typing := false
var _reveal_elapsed := 0.0
var _portrait_fade: Tween
var _target_left: Texture2D
var _target_right: Texture2D
var _stage: Control
var _body: Control
var _portrait_inset: float
var _advance_mark: Label
var _left: TextureRect
var _right: TextureRect
var _title: Label
var _heading: Label
var _speaker_row: HBoxContainer
var _back: SrpgButton
var _text_scroll: PixelScroll
var _text: Label
var _choices: PixelScroll
var _choice_list: VBoxContainer
var _hint: Label
var _advance: SrpgButton
var _skip: SrpgButton
var history_lines: Array[Dictionary] = []
var _dialogue: Control
var _history_button: Button
var _history: Control
var _history_text: RichTextLabel
var _history_close: Button
var _previous_focus: Control


func _init() -> void:
	super._init()
	screen_id = "dialogue"
	var layout := preload("res://ui/layouts/dialogue.tscn").instantiate()
	add_child(layout)
	_stage = layout.get_node("%Stage")
	_body = layout.get_node("%Body")
	_portrait_inset = _body.offset_right
	_advance_mark = layout.get_node("%AdvanceMark")
	_advance_mark.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_left = layout.get_node("%DialogueLeftPortrait")
	_right = layout.get_node("%DialogueRightPortrait")
	_right.texture = null # 清除编辑器预览立绘
	_title = layout.get_node("%Title")
	_heading = layout.get_node("%DialogueHeading")
	_speaker_row = layout.get_node("%SpeakerRow")
	_back = layout.get_node("%Back")
	_text_scroll = layout.get_node("%DialogueTextScroll")
	_text = layout.get_node("%DialogueText")
	_text.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	set_process(false)
	_choices = layout.get_node("%ChoicePopup")
	_choice_list = layout.get_node("%Choices")
	_hint = layout.get_node("%DialogueHint")
	_advance = layout.get_node("%DialogueAdvance")
	_auto_button = layout.get_node("%DialogueAuto")
	_auto_button.pressed.connect(_toggle_auto)
	_skip = layout.get_node("%Skip")
	_dialogue = layout.get_node("MarginContainer")
	_history_button = layout.get_node("%DialogueHistory")
	_history = layout.get_node("%HistoryOverlay")
	_history_text = layout.get_node("%HistoryText")
	_history_close = layout.get_node("%CloseHistory")
	_history_button.pressed.connect(_open_history)
	_history_close.pressed.connect(_close_history)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.get_parent_control().resized.connect(_layout_portraits)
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
	var dual := _target_left != null and _target_right != null
	var framed := _stage.visible and not dual and (_target_left != null or _target_right != null)
	_body.offset_right = _portrait_inset if framed else -_body.offset_left
	_speaker_row.offset_right = _portrait_inset if framed else -_speaker_row.offset_left
	_speaker_row.alignment = BoxContainer.ALIGNMENT_END if not framed and model.get("active_side") == "right" else BoxContainer.ALIGNMENT_BEGIN
	_fit_speaker_name()
	_stage.get_node("Diamond").visible = framed or (not dual and (_left.texture != null or _right.texture != null))
	var mask := _stage.get_node("Mask") as Polygon2D
	mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY if not dual else CanvasItem.CLIP_CHILDREN_DISABLED
	mask.color = Color.TRANSPARENT if dual else Color.WHITE
	# 双人对话仍在横框上方左右并排，避免遮挡名牌。
	_left.position = Vector2(-_stage.position.x, -_stage.position.y - _left.size.y) if dual else Vector2.ZERO
	_right.position = Vector2(0, _left.position.y)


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
	_left.flip_h = bool(model.get("left_flip_h", false if left_is_texture else Assets.should_flip(left_value, "left" if _target_right != null else "right")))
	_right.flip_h = bool(model.get("right_flip_h", false if right_is_texture else Assets.should_flip(right_value, "right")))
	var active := str(model.get("active_side", "left"))
	var single := _target_left == null or _target_right == null
	_left.modulate.a = 1.0 if single or active == "left" else 0.42
	_right.modulate.a = 1.0 if single or active == "right" else 0.42


func _rebuild() -> void:
	if is_inside_tree():
		var settings := get_node("/root/Settings")
		_text_speed = settings.text_speed
		_auto_enabled = settings.dialogue_auto
		_auto_button.text = "自动·开" if _auto_enabled else "自动·关"
	if _history.visible:
		_close_history()
	var battle_mode := bool(model.get("battle_mode", false))
	_title.visible = not battle_mode
	_rebuild_portraits()
	_title.text = str(model.get("chapter_title", "剧情"))
	var speaker := CharacterNames.display(str(model.get("speaker", "未知"))).strip_edges().replace("\n", " ")
	if speaker.begins_with("[") and speaker.ends_with("]"):
		speaker = speaker.substr(1, speaker.length() - 2).strip_edges()
	_heading.text = "" if speaker == "旁白" else speaker
	_speaker_row.visible = not _heading.text.is_empty()
	_layout_portraits()
	var color: Variant = model.get("speaker_color")
	if color is Color:
		_heading.add_theme_color_override("font_color", color)
	else:
		_heading.remove_theme_color_override("font_color")
	_back.visible = not battle_mode and bool(model.get("show_back", true))
	_text.text = CharacterNames.expand(str(model.get("text", model.get("placeholder_notice", "对话数据未接入"))))
	_history_button.visible = model.get("show_history", true) and not _text.text.is_empty()
	if _history_button.visible:
		# 按本句的发言侧记录，淡出中的立绘可能仍是上一位角色。
		var side := str(model.get("active_side", "left"))
		history_lines.append({
			"speaker": _heading.text,
			"text": _text.text,
			"avatar": model.get(side + "_texture"),
			"portrait": str(model.get("history_portrait", model.get(side + "_portrait", ""))),
		})
	_reveal_elapsed = 0.0
	_typing = _text_speed > 0 and bool(model.get("typewriter", false)) and _text.text.length() > 1 and not model.has("visible_characters")
	_text.visible_characters = 1 if _typing else int(model.get("visible_characters", -1))
	_text_scroll.scroll_vertical = 0
	set_hint(str(model.get("hint", "")))
	_skip.text = "退出对话" if battle_mode else "跳过"
	_skip.visible = bool(model.get("show_skip", true))
	_skip.disabled = not bool(model.get("can_skip", false))
	var choices: Array = model.get("choices", [])
	Ui.clear_children(_choice_list)
	_choices.scroll_vertical = 0
	for value: Variant in choices:
		var choice: Dictionary = value if value is Dictionary else {"id": str(value), "label": str(value)}
		var choice_id := str(choice.get("id", ""))
		var button := Ui.button(str(choice.get("label", choice_id)))
		button.custom_minimum_size.y = 56
		button.add_theme_font_size_override("font_size", 20)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.disabled = not bool(choice.get("enabled", true))
		button.pressed.connect(_select_choice.bind(choice_id))
		_choice_list.add_child(button)
	_sync_reveal_controls()


func _select_choice(choice_id: String) -> void:
	_choices.hide()
	emit_action("dialogue.choice", {"choice_id": choice_id})


func _history_avatar(line: Dictionary) -> Texture2D:
	# 本句没有传入贴图时，按立绘路径加载历史头像。
	if line.avatar == null and not line.portrait.is_empty():
		line.avatar = Assets.portrait(line.portrait)
	var texture: Texture2D = line.avatar
	if texture != null and texture.get_width() != texture.get_height():
		# 竖版半身像取上方脸部，横图居中裁剪，避免压扁。
		var size := mini(texture.get_width(), texture.get_height())
		var head := AtlasTexture.new()
		head.atlas = texture
		head.region = Rect2((texture.get_width() - size) * 0.5, 0, size, size)
		line.avatar = head
	return line.avatar


func _open_history() -> void:
	if _history.visible or history_lines.is_empty():
		return
	_previous_focus = get_viewport().gui_get_focus_owner()
	_dialogue.hide()
	_history.show()
	_history_text.clear()
	for index in history_lines.size():
		var line := history_lines[index]
		if index > 0:
			_history_text.add_text("\n\n")
		var avatar := _history_avatar(line)
		if avatar != null:
			_history_text.push_table(2)
			_history_text.set_table_column_expand(1, true)
			_history_text.push_cell()
			_history_text.set_cell_padding(Rect2(0, 0, 12, 0))
			_history_text.add_image(avatar, HISTORY_AVATAR_SIZE, HISTORY_AVATAR_SIZE)
			_history_text.pop()
			_history_text.push_cell()
		if not line.speaker.is_empty():
			_history_text.push_color(_title.get_theme_color("font_color"))
			_history_text.add_text(line.speaker + "\n")
			_history_text.pop()
		var content: String = line.text
		if index == history_lines.size() - 1 and _text.visible_characters >= 0:
			content = content.left(_text.visible_characters)
		_history_text.add_text(content)
		if avatar != null:
			_history_text.pop()
			_history_text.pop()
	_history_text.scroll_to_line(_history_text.get_line_count() - 1)
	_history_close.grab_focus()


func _close_history() -> void:
	_history.hide()
	_dialogue.show()
	if is_instance_valid(_previous_focus) and _previous_focus != _history_button:
		_focus_if_visible(_previous_focus)
	else:
		focus_first()
	_previous_focus = null


func _input(event: InputEvent) -> void:
	if _history.is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close_history()


func _process(delta: float) -> void:
	if _history.visible or not is_visible_in_tree():
		return
	if not _typing:
		if not _auto_enabled or _advance.disabled or _choices.visible:
			return
		_auto_elapsed += delta
		_advance_mark.visible_characters = 1 + floori(_auto_elapsed / AUTO_MARK_INTERVAL) % 2
		if _auto_elapsed >= AUTO_DELAY and (voice_player == null or not voice_player.playing):
			set_process(false)
			_request("dialogue.advance")
		return
	_reveal_elapsed += delta
	var count := 1 + floori(_reveal_elapsed * _text_speed)
	if count >= _text.text.length():
		set_text_reveal(-1)
	else:
		if count > _text.visible_characters:
			get_node("/root/Sfx").play(&"ui_text", 0.085)
		_text.visible_characters = count


func set_text_reveal(count: int) -> void:
	_typing = false
	_text.visible_characters = count
	_sync_reveal_controls()


func _sync_reveal_controls() -> void:
	var typing := _typing
	var has_choices := _choice_list.get_child_count() > 0
	_choices.visible = not typing and has_choices
	_advance.text = "显示全文" if typing else str(model.get("advance_text", "继续"))
	_advance.disabled = not typing and not bool(model.get("can_advance", not has_choices))
	_reset_auto_delay()
	if _choices.visible:
		focus_first()


func _toggle_auto() -> void:
	_auto_enabled = not _auto_enabled
	get_node("/root/Settings").set_dialogue_auto(_auto_enabled)
	_auto_button.text = "自动·开" if _auto_enabled else "自动·关"
	_reset_auto_delay()


func _reset_auto_delay() -> void:
	_auto_elapsed = 0.0
	# 始终为双标记留出宽度，避免打字结束时挤压正文、改变换行。
	if _typing or _advance.disabled:
		_advance_mark.visible_characters = 0
	else:
		_advance_mark.visible_characters = 1 if _auto_enabled else -1
	set_process(_typing or (_auto_enabled and not _advance.disabled and not _choices.visible))


## 地图舞台在两句之间走位：保留上一句，停用推进和选项，避免点击落空。
func pause_advance() -> void:
	model["can_advance"] = false
	set_text_reveal(-1)
	_choices.hide()
	set_hint("演出中")


func focus_first() -> void:
	if _choices.visible:
		_focus_if_visible.call_deferred(_first_focusable(_choice_list))
	elif not _advance.disabled:
		_focus_if_visible.call_deferred(_advance)
	else:
		super.focus_first()


func set_hint(text: String) -> void:
	_hint.text = text if not text.is_empty() else ("选择回应" if not model.get("choices", []).is_empty() else "推进对话")


func _request(action: String) -> void:
	if _history.visible:
		return
	if action == "dialogue.advance":
		if _typing:
			set_text_reveal(-1)
			return
		if _advance.disabled:
			return
		get_node("/root/Sfx").play(&"ui_page", 0.15)
	emit_action(action, {"chapter_id": str(model.get("chapter_id", ""))})


func _on_text_input(event: InputEvent) -> void:
	if not bool(model.get("advance_on_text_click", model.get("typewriter", false))):
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		_text_scroll.accept_event()
		_request("dialogue.advance")
