extends HBoxContainer

const SILVER := preload("res://ui/layouts/prep_heading_silver.tres")

@onready var _purple: StyleBox = $units/Heading.get_theme_stylebox("normal")


func set_active(tab_id: StringName) -> void:
	for button: Button in get_children():
		var heading := button.get_node("Heading") as Label
		heading.add_theme_stylebox_override("normal", _purple if button.name == tab_id else SILVER)
