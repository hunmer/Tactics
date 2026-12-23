## 固定界面的编辑器预览沿用运行时组件主题。
@tool
extends Control

const Tokens := preload("res://ui/theme/component_theme.gd")


func _enter_tree() -> void:
	if Engine.is_editor_hint() or get_tree().current_scene == self:
		theme = Tokens.create()


func _validate_property(property: Dictionary) -> void:
	if property.name == "theme":
		property.usage = PROPERTY_USAGE_NONE
