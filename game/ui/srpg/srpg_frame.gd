## srpg_frame.gd — 深底 + 原型九宫格边框 + PixelMargin/PixelVBox 内容槽
@tool
class_name SrpgFrame
extends Control

const ComponentThemeScript = preload("res://ui/theme/component_theme.gd")

var panel_variation: StringName = ComponentThemeScript.SRPG_PANEL
var background_variation: StringName = ComponentThemeScript.SRPG_PANEL_BG
var content_margin: int = ComponentThemeScript.SPACE_MD


func _init() -> void:
	theme = ComponentThemeScript.create()


func _validate_property(property: Dictionary) -> void:
	if property.name == "theme":
		property.usage = PROPERTY_USAGE_NONE


func refresh_skin() -> void:
	$Background.theme_type_variation = background_variation
	$Border.theme_type_variation = panel_variation
	$Margin.set_margin_all(content_margin)


func get_content_slot() -> PixelVBox:
	return $Margin/Content


func set_background_color(color: Color) -> void:
	$Background.self_modulate = color


func set_border_color(color: Color) -> void:
	SrpgSkin.tint($Border, &"panel", color)
	$PaperDecor.gold_tint = Color.WHITE if color == Color.TRANSPARENT else color


## 使用纸面装饰时替换原边框，关闭后完整恢复主题皮肤。
func set_paper_decor(enabled: bool) -> SrpgPaperDecor:
	$Border.visible = not enabled
	$PaperDecor.visible = enabled
	return $PaperDecor
