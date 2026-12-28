## 每张卡片持有自己的初始值，切换尺寸时始终从原值计算。
extends PanelContainer

var preview: Control
var _extent: Vector2
var _tint: Color
var _accent: CanvasItem
var _alignment: HorizontalAlignment
var _background: StringName


func setup(title: String, file: String, component: Control, area: Vector2) -> void:
	$Body/Header/Title.text = title
	set_asset(file)
	$Body/Preview.custom_minimum_size = area
	preview = component
	_extent = preview.custom_minimum_size
	_tint = preview.self_modulate
	if preview is SrpgButton:
		_alignment = preview.alignment
	elif preview is SrpgFrame:
		_background = preview.background_variation
	elif preview.has_node("Accent"):
		_accent = preview.get_node("Accent")
	$Body/Preview.add_child(preview)


func set_asset(file: String) -> void:
	$Body/File.text = file.get_file()
	$Body/File.tooltip_text = SrpgAssets.ui_path(file)


func _ready() -> void:
	# 子组件可能在入树时才应用导出的初始墨色。
	if _accent != null:
		_tint = _accent.self_modulate


func apply_style(factor: float, tint: Color, opacity: float) -> void:
	preview.custom_minimum_size = (_extent * factor).round()
	preview.modulate.a = opacity
	if _accent != null:
		_accent.self_modulate = _tint if tint == Color.TRANSPARENT else tint
	elif preview is SrpgArtwork:
		preview.self_modulate = _tint if tint == Color.TRANSPARENT else tint
	elif preview is SrpgButton or preview is SrpgFrame:
		preview.set_border_color(tint)


func set_alignment_variant(index: int) -> void:
	if preview is SrpgButton:
		preview.alignment = _alignment if index == 0 else index - 1


func set_background_variant(variation: StringName) -> void:
	if preview is SrpgFrame:
		preview.background_variation = _background if variation == &"" else variation
		preview.refresh_skin()
