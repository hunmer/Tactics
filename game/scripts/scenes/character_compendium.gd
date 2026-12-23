## 角色图鉴：按登记表浏览立绘、职业路线、精灵图动作与语音。
extends SrpgView

const Ui = preload("res://ui/srpg/srpg_ui.gd")
const Palette = preload("res://scripts/ui/ui_theme.gd")
const Sheet = preload("res://scripts/characters/free_character_sheet.gd")
const BattleSheet = preload("res://scripts/iso/character_sheet.gd")
const Resolver := preload("res://scripts/studio/seed_content_resolver.gd")
const ACTIONS := {
	BattleSheet.POSE_IDLE: "站立", BattleSheet.POSE_RUN: "跑步",
	BattleSheet.POSE_HURT: "受击", BattleSheet.POSE_DOWNED: "倒地",
}
const DIRECTIONS := {
	"右下 ↘": Vector2(1, 1), "左下 ↙": Vector2(-1, 1),
	"右上 ↗": Vector2(1, -1), "左上 ↖": Vector2(-1, -1),
}
## 基础图集（rows 0–12）的跑步方向条目：行号 + 是否水平镜像（原图朝左）。
const SHEET_RUNS := [
	{"label": "跑步 · 下", "row": Sheet.RUN_DOWN_ROW, "flip": false},
	{"label": "跑步 · 左", "row": Sheet.RUN_LEFT_ROW, "flip": false},
	{"label": "跑步 · 右", "row": Sheet.RUN_LEFT_ROW, "flip": true},
	{"label": "跑步 · 上", "row": Sheet.RUN_UP_ROW, "flip": false},
]
## 精灵图列表：列数随面板宽度在 3–7 列间自适应；单元格最小 64px（原图尺寸），
## 通过 EXPAND 撑满分配到的网格槽位（等比居中放大）。
const GALLERY_COLUMNS := 3
const GALLERY_CELL_MIN := 64
const GALLERY_CELL_TARGET := 120.0
const VOICE_LABELS := {
	"select": "出阵应答 1", "select_2": "出阵应答 2",
	"attack": "攻击", "hurt": "受击", "death": "阵亡", "victory": "胜利",
	"confused": "疑惑",
	"laugh": "笑声", "shy": "害羞", "cry": "哭泣", "panic": "惊慌",
	"critical": "暴击", "dodge": "闪避", "question": "询问", "surprise": "惊讶",
	"sorry": "道歉", "thinking": "思索", "understand": "领会",
}

var _characters := {}
var _voices := {}
var _selected_id := ""
var _buttons := {}
var _group := ButtonGroup.new()
@onready var _grid: PixelGrid = %RegisteredCharacterGrid
@onready var _selected_name: Label = %SelectedCharacterName
@onready var _route: Label = %CharacterRoute
@onready var _asset_name: Label = %CharacterRegistryId
@onready var _asset_info: Label = %CharacterAssetInfo
@onready var _portrait: TextureRect = %CharacterArtwork
@onready var _full_sheet: Button = %CharacterArtworkMode
@onready var _turnaround: Button = %CharacterTurnaroundMode
@onready var _action_options: OptionButton = %CharacterActionOptions
@onready var _direction_options: OptionButton = %CharacterActionDirections
var _preview_clip := Vector3i.ZERO
var _preview_elapsed := 0.0
var _preview_frame := -1
var _preview_hold := 0
var _sheet_row := -1
var _sheet_frames: Array[int] = []
var _sheet_fps := 8.0
var _sheet_flip := false
@onready var _sheet_gallery: Button = %CharacterSheetGalleryMode
@onready var _gallery: ScrollContainer = %CharacterSheetGallery
@onready var _gallery_grid: GridContainer = %CharacterSheetGalleryGrid
var _gallery_cells: Array[Dictionary] = []
var _gallery_active := false
@onready var _voice_options: OptionButton = %CharacterVoiceOptions
@onready var _voice_line: Label = %VoiceLine
@onready var _play_voice: Button = %PlayCharacterVoice
@onready var _audio: AudioStreamPlayer = $Audio


func _ready() -> void:
	set_process(false)
	var registry := Sheet.registry()
	_characters = _as_dict(registry.get("characters"))
	var companion := str(_as_dict(registry.get("meta")).get("companion", ""))
	_voices = _as_dict(_read_registry(companion).get("characters"))
	%RegisteredCharacterCount.text = "已登记角色  %d" % _characters.size()
	_gallery.resized.connect(_on_gallery_resized)
	for button: Button in [_full_sheet, _turnaround, _sheet_gallery]:
		button.toggled.connect(_select_artwork.bind(button))
	_turnaround.hide()
	for label: String in DIRECTIONS:
		_direction_options.add_item(label)
		_direction_options.set_item_metadata(_direction_options.item_count - 1, DIRECTIONS[label])
	_direction_options.select(0)
	_direction_options.item_selected.connect(func(_index: int) -> void: _select_action(_action_options.selected))
	for id: String in _characters:
		_add_character(id)
	if _buttons.is_empty():
		_selected_name.text = "暂无已登记角色"
		_asset_info.text = "请检查角色美术登记表。"
		_full_sheet.disabled = true
		_sheet_gallery.disabled = true
		_action_options.disabled = true
		_direction_options.disabled = true
		_play_voice.disabled = true
		_voice_options.disabled = true
		return
	var first: String = _buttons.keys()[0]
	select_character(first)
	(_buttons[first] as Button).grab_focus.call_deferred()


func _add_character(id: String) -> void:
	var entry := _as_dict(_characters[id])
	var display_name := str(entry.get("name_cn", id))
	var texture := _bust(id)
	var card := Ui.button("", "", ComponentThemeScript.SRPG_ROSTER_ROW)
	card.name = "Character_" + id
	card.custom_minimum_size = Vector2(60, 82)
	card.clip_contents = true
	card.tooltip_text = display_name
	card.toggle_mode = true
	card.button_group = _group
	card.pressed.connect(select_character.bind(id))
	card.focus_entered.connect(select_character.bind(id))
	_grid.add_child(card)
	_buttons[id] = card
	var margin := PixelMargin.new()
	margin.set_margin_all(4)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(Ui.full_rect(margin))
	var box := Ui.vbox(2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(box)
	var thumbnail := Ui.icon("icon_helmet.png", Palette.SRPG_PARCHMENT, 0)
	if texture != null:
		thumbnail.texture = texture
		thumbnail.self_modulate = Color.WHITE
	thumbnail.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	thumbnail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(thumbnail)
	var label := Ui.label(str(entry.get("short_name_cn", display_name)), ComponentThemeScript.SRPG_CAPTION)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(label)


func select_character(id: String) -> void:
	if not _buttons.has(id) or id == _selected_id:
		return
	_selected_id = id
	(_buttons[id] as Button).set_pressed_no_signal(true)
	var entry := _as_dict(_characters[id])
	var voice := _as_dict(_voices.get(str(entry.get("voice_id", ""))))
	_selected_name.text = str(entry.get("name_cn", id))
	_route.text = str(entry.get("route", ""))
	_asset_name.text = id
	var expression := _load_artwork(str(entry.get("expressions", "")))
	var has_turnaround := _load_artwork(str(entry.get("turnaround", ""))) != null
	var has_sheet := Sheet.sheet_exists(StringName(id))
	_asset_info.text = "半身像、表情图与三视图" if has_turnaround else (
		"半身像与表情图" if expression != null else "战棋精灵图")
	_full_sheet.disabled = expression == null
	_turnaround.visible = has_turnaround
	_sheet_gallery.disabled = not has_sheet
	_full_sheet.set_pressed_no_signal(false)
	_turnaround.set_pressed_no_signal(false)
	_sheet_gallery.set_pressed_no_signal(false)
	_exit_gallery()
	_action_options.clear()
	_action_options.add_item("立绘")
	var has_actions := BattleSheet.has_diagonal_atlas(StringName(id))
	if has_actions:
		for pose: StringName in ACTIONS:
			_action_options.add_item(ACTIONS[pose])
			_action_options.set_item_metadata(_action_options.item_count - 1, pose)
	else:
		_action_options.add_item("暂无斜向动作")
		_action_options.set_item_disabled(_action_options.item_count - 1, true)
	if has_sheet:
		_action_options.add_separator("精灵图动作")
		for animation_id: StringName in Sheet.preview_ids():
			var row := int(Sheet.animation_spec(animation_id).get("row", -1))
			if row < 0:
				continue
			_action_options.add_item("动作 %02d" % row)
			_action_options.set_item_metadata(_action_options.item_count - 1, {"row": row})
		for run: Dictionary in SHEET_RUNS:
			_action_options.add_item(str(run["label"]))
			_action_options.set_item_metadata(_action_options.item_count - 1, {
				"row": int(run["row"]), "flip": bool(run["flip"]),
			})
	_action_options.disabled = not has_actions and not has_sheet
	_select_action(0)
	_set_voice_options(voice)


func _select_artwork(pressed: bool, button: Button) -> void:
	if pressed:
		for other: Button in [_full_sheet, _turnaround, _sheet_gallery]:
			if other != button:
				other.set_pressed_no_signal(false)
	if _sheet_gallery.button_pressed:
		_enter_gallery()
	else:
		_exit_gallery()
		_select_action(0)


func _enter_gallery() -> void:
	if _gallery_active:
		return
	_gallery_active = true
	_sheet_gallery.text = "查看半身"
	_full_sheet.text = "查看表情"
	_turnaround.text = "查看三视图"
	_rebuild_gallery()
	_portrait.visible = false
	_gallery.visible = true
	_action_options.select(0)
	_direction_options.disabled = true
	_preview_elapsed = 0.0
	set_process(true)


func _exit_gallery() -> void:
	if not _gallery_active:
		return
	_gallery_active = false
	_sheet_gallery.text = "查看精灵图"
	_gallery.visible = false
	_portrait.visible = true
	_gallery_cells.clear()


## 画廊自适应：按可视宽度在 3–7 列间取整；网格最小高度贴齐可视高度，
## 让格子纵向撑满面板（空间不足时仍可纵向滚动）。
func _on_gallery_resized() -> void:
	_relayout_gallery()


func _relayout_gallery() -> void:
	if not _gallery_active:
		return
	var columns := clampi(roundi(_gallery.size.x / GALLERY_CELL_TARGET), GALLERY_COLUMNS, 7)
	if columns != _gallery_grid.columns:
		_gallery_grid.columns = columns
	_gallery_grid.custom_minimum_size.y = _gallery.size.y


## 精灵图列表：基础图集全部行（0–12）逐格播放（播完停驻两秒重播），格子撑满网格槽位。
func _rebuild_gallery() -> void:
	Ui.clear_children(_gallery_grid)
	_gallery_cells.clear()
	for entry: Dictionary in _gallery_entries():
		var frames: Array[int] = entry["frames"]
		if frames.is_empty():
			continue
		var box := Ui.vbox(2)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var cell := Ui.icon("", Color.WHITE, GALLERY_CELL_MIN)
		cell.name = "SheetCell_%02d" % int(entry["row"])
		cell.texture = Sheet.atlas_cell(StringName(_selected_id), int(entry["row"]), frames[0])
		cell.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.add_child(cell)
		var caption := Ui.label(str(entry["label"]), ComponentThemeScript.SRPG_CAPTION)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(caption)
		_gallery_grid.add_child(box)
		_gallery_cells.append({
			"rect": cell, "row": int(entry["row"]), "frames": frames,
			"fps": float(entry["fps"]), "frame": 0,
		})


func _gallery_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for value: Variant in Sheet.manifest().get("rows", []):
		var spec: Dictionary = value
		var row := int(spec.get("row", -1))
		var frames: Array[int] = Sheet.valid_frames(row)
		if row < 0 or frames.is_empty():
			continue
		var label := "动作 %02d" % row
		if row == Sheet.RUN_DOWN_ROW:
			label = "跑步 · 下"
		elif row == Sheet.RUN_LEFT_ROW:
			label = "跑步 · 左"
		elif row == Sheet.RUN_UP_ROW:
			label = "跑步 · 上"
		entries.append({
			"row": row, "label": label, "frames": frames,
			"fps": float(spec.get("fps", 8.0)),
		})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["row"]) < int(b["row"]))
	return entries


func _select_action(index: int) -> void:
	if index > 0 and _gallery_active:
		_sheet_gallery.set_pressed_no_signal(false)
		_exit_gallery()
	_action_options.select(index)
	_sheet_frames.clear()
	_sheet_row = -1
	_preview_clip = Vector3i.ZERO
	var entry: Variant = _action_options.get_item_metadata(index)
	if index > 0 and entry is StringName:
		_direction_options.disabled = false
		set_process(true)
		_start_pose_preview(entry)
	elif index > 0 and entry is Dictionary and not (entry as Dictionary).is_empty():
		_direction_options.disabled = true
		set_process(true)
		_start_sheet_preview(entry)
	else:
		_direction_options.disabled = true
		set_process(false)
		_show_static_figure()


func _show_static_figure() -> void:
	var entry := _as_dict(_characters.get(_selected_id))
	var show_expression := _full_sheet.button_pressed and not _full_sheet.disabled
	var show_turnaround := _turnaround.button_pressed and _turnaround.visible
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_portrait.flip_h = false
	if show_expression or show_turnaround:
		_portrait.texture = _load_artwork(str(entry.get("expressions" if show_expression else "turnaround", "")))
	else:
		_portrait.texture = _bust(_selected_id)
	_full_sheet.text = "查看半身" if show_expression else "查看表情"
	_turnaround.text = "查看半身" if show_turnaround else "查看三视图"


func _start_pose_preview(pose: StringName) -> void:
	var direction: Vector2 = _direction_options.get_selected_metadata()
	_preview_clip = BattleSheet.diagonal_clip(pose, direction)
	_preview_hold = roundi(_preview_clip.z * 0.5) if pose in [BattleSheet.POSE_HURT, BattleSheet.POSE_DOWNED] else 0
	_preview_elapsed = 0.0
	_preview_frame = -1
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_portrait.flip_h = direction.x < 0.0
	_process(0.0)


## 基础图集行预览：按 manifest 行规格（valid_frames + fps）播完一轮停驻两秒后重播。
func _start_sheet_preview(spec: Dictionary) -> void:
	_sheet_row = int(spec.get("row", -1))
	_sheet_flip = bool(spec.get("flip", false))
	var frames: Array[int] = []
	if _sheet_row >= 0:
		frames = Sheet.valid_frames(_sheet_row)
	_sheet_frames = frames
	_sheet_fps = float(Sheet.row_spec(_sheet_row).get("fps", 8.0)) if _sheet_row >= 0 else 8.0
	_preview_elapsed = 0.0
	_preview_frame = -1
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_portrait.flip_h = _sheet_flip
	if _sheet_frames.is_empty():
		_sheet_row = -1
		_portrait.texture = null
		return
	_process(0.0)


func _process(delta: float) -> void:
	_preview_elapsed += delta
	if _gallery_active:
		for cell: Dictionary in _gallery_cells:
			var frames: Array[int] = cell["frames"]
			var index := Sheet.replay_index(_preview_elapsed, frames.size(), float(cell["fps"]))
			if index != int(cell["frame"]):
				cell["frame"] = index
				(cell["rect"] as TextureRect).texture = Sheet.atlas_cell(
					StringName(_selected_id), int(cell["row"]), frames[index])
		return
	if not _sheet_frames.is_empty():
		var index := Sheet.replay_index(_preview_elapsed, _sheet_frames.size(), _sheet_fps)
		if index != _preview_frame:
			_preview_frame = index
			_portrait.texture = Sheet.atlas_cell(StringName(_selected_id), _sheet_row, _sheet_frames[index])
		return
	var tick := int(_preview_elapsed * _preview_clip.z) % (_preview_clip.y + _preview_hold)
	var frame := mini(tick, _preview_clip.y - 1)
	if frame != _preview_frame:
		_preview_frame = frame
		_portrait.texture = BattleSheet.diagonal_frame(StringName(_selected_id), _preview_clip.x + frame)


func _bust(id: String) -> Texture2D:
	var path := str(_as_dict(_characters.get(id)).get("bust", ""))
	var texture := _load_artwork(path)
	return texture if texture != null else Sheet.frame_texture(StringName(id), 10, 0)


func _set_voice_options(voice: Dictionary) -> void:
	_audio.stop()
	_audio.stream = null
	_voice_options.clear()
	_add_voice("声线样本", {"path": voice.get("sample", "")})
	var clips := _as_dict(voice.get("voices"))
	for id: String in clips:
		_add_voice(str(VOICE_LABELS.get(id, id)), _as_dict(clips[id]))
	var available := _voice_options.item_count > 0
	_voice_options.disabled = not available
	_play_voice.disabled = not available
	if available:
		_voice_options.select(0)
		_update_voice_line(0)
	else:
		_voice_line.text = "暂无可播放语音"


func _add_voice(title: String, clip: Dictionary) -> void:
	var path := str(clip.get("path", ""))
	if not path.is_empty() and Resolver.exists(path):
		_voice_options.add_item(title)
		_voice_options.set_item_metadata(_voice_options.item_count - 1, clip)


func _update_voice_line(index: int) -> void:
	var clip: Dictionary = _voice_options.get_item_metadata(index)
	_voice_line.text = str(clip.get("line_ja", "日语声线样本"))


func _play_selected_voice() -> void:
	if _voice_options.selected < 0:
		return
	var clip: Dictionary = _voice_options.get_selected_metadata()
	_audio.stream = Resolver.load_audio(str(clip["path"]))
	if _audio.stream != null:
		_audio.play()


func _return_to_menu() -> void:
	get_tree().change_scene_to_file("res://scenes/Campaign.tscn")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_return_to_menu()


static func _read_registry(path: String) -> Dictionary:
	if path.is_empty() or not FileAccess.file_exists(path):
		return {}
	return _as_dict(JSON.parse_string(FileAccess.get_file_as_string(path)))


static func _as_dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _load_artwork(path: String) -> Texture2D:
	if path.is_empty():
		return null
	return Resolver.load_texture(path)
