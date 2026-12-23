## SrpgView 仅在运行时初始化主题，编辑器预览也使用同一套变体。
@tool
extends Control

const ComponentThemeScript := preload("res://ui/theme/component_theme.gd")


func _enter_tree() -> void:
	if Engine.is_editor_hint():
		theme = ComponentThemeScript.create()


func _validate_property(property: Dictionary) -> void:
	if property.name == "theme":
		property.usage = PROPERTY_USAGE_NONE
