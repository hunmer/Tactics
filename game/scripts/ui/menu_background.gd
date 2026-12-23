## 两个菜单共用工程外的种子背景，编辑器预览与运行时走同一解析路径。
@tool
extends TextureRect

const Resolver := preload("res://scripts/studio/seed_content_resolver.gd")


func _ready() -> void:
	texture = Resolver.load_texture("res://assets/bg/home-background.png")


## 避免保存场景时把解码后的图像嵌入 tscn。
func _validate_property(property: Dictionary) -> void:
	if property.name == "texture":
		property.usage = PROPERTY_USAGE_NONE
