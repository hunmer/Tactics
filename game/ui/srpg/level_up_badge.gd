@tool
extends Control

@export_range(1, 999) var level := 3:
	set(value):
		level = clampi(value, 1, 999)
		if is_node_ready():
			_update_level()


func _ready() -> void:
	resized.connect(_fit)
	_update_level()
	_fit()


func _update_level() -> void:
	$Accent/Level.text = str(level)
	var font_size := 244 if level < 10 else (174 if level < 100 else 132)
	$Accent/Level.add_theme_font_size_override("font_size", font_size)


func _fit() -> void:
	var art := $Accent as TextureRect
	var title_height: float = -$Accent/Title.position.y
	var bounds := art.size + Vector2(0, title_height)
	var ratio := minf(size.x / bounds.x, size.y / bounds.y)
	art.scale = Vector2.ONE * ratio
	art.position = (size - bounds * ratio) * 0.5 + Vector2(0, title_height * ratio)
