## 战场设置卡。偏好由 Settings 保存，镜头生命周期由 Battle 管理。
@tool
extends PanelContainer

const Tokens = preload("res://ui/theme/component_theme.gd")
const Palette = preload("res://scripts/ui/ui_theme.gd")

var srpg_ui := true


func _validate_property(property: Dictionary) -> void:
	if property.name == "theme":
		property.usage = PROPERTY_USAGE_NONE


static func populate(tab: VBoxContainer, immersive_enabled: bool, on_changed: Callable,
		use_srpg := true) -> CheckButton:
	var card := (load("res://scenes/BattleSettings.tscn") as PackedScene).instantiate()
	card.srpg_ui = use_srpg
	var toggle := card.get_node("%ImmersivePresentationToggle") as CheckButton
	toggle.button_pressed = immersive_enabled
	if on_changed.is_valid():
		toggle.toggled.connect(on_changed)
	tab.add_child(card)
	return toggle


func _ready() -> void:
	var blend: CheckButton = %TileEdgeBlendToggle
	var shake_flash: CheckButton = %BattleShakeFlashToggle
	if not Engine.is_editor_hint():
		var settings := get_node("/root/Settings")
		shake_flash.set_pressed_no_signal(settings.battle_shake_flash)
		shake_flash.toggled.connect(settings.set_battle_shake_flash)
		settings.battle_shake_flash_changed.connect(shake_flash.set_pressed_no_signal)
		blend.set_pressed_no_signal(settings.tile_edge_blend)
		blend.toggled.connect(settings.set_tile_edge_blend)
		settings.tile_edge_blend_changed.connect(blend.set_pressed_no_signal)
	theme = %ImmersivePresentationToggle.theme
	for toggle: CheckButton in [%ImmersivePresentationToggle, shake_flash, blend]:
		_style_toggle(toggle)
	if not srpg_ui:
		remove_theme_stylebox_override("panel")
		theme_type_variation = Tokens.PANEL_VARIATION
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		for heading: Label in [$Body/Heading, $Body/TerrainHeading]:
			heading.add_theme_font_size_override("font_size", Tokens.FONT_BODY)
			heading.add_theme_color_override("font_color", Palette.TEXT_MAIN)
		$Body/Description.add_theme_font_size_override("font_size", Tokens.FONT_CAPTION)
		$Body/Description.add_theme_color_override("font_color", Palette.TEXT_DIM)


func _style_toggle(toggle: CheckButton) -> void:
	if not srpg_ui:
		toggle.custom_minimum_size.y = 0
		return
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled", &"focus"]:
		toggle.add_theme_stylebox_override(state, theme.get_stylebox(state, Tokens.SRPG_PICKER_ROW))
	for color: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color", &"font_disabled_color"]:
		toggle.add_theme_color_override(color, theme.get_color(color, Tokens.SRPG_PICKER_ROW))
