@tool
extends ColorRect

const TILES := [
	preload("res://assets/ui/paper_borders/lattice_a2.png"),
	preload("res://assets/ui/paper_borders/vine_b2.png"),
	preload("res://assets/ui/paper_borders/braid_c2.png"),
]

@export_enum("A2 银灰花格", "B2 铃花藤蔓", "C2 白银绳结") var preset := 0:
	set(value):
		preset = clampi(value, 0, TILES.size() - 1)
		if is_node_ready():
			_fit()

@export var ink_color := Color("797480"):
	set(value):
		ink_color = value
		if is_node_ready():
			$Accent.self_modulate = value


func _ready() -> void:
	$Accent.self_modulate = ink_color
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	var art := $Accent as TextureRect
	art.texture = TILES[preset]
	if size.y <= 0.0:
		return
	var tile := art.texture.get_size()
	var ratio := size.y / tile.y
	# 奇数个单元居中，左右对称裁切，宽度变化不改变纹样比例。
	var count := 2 * ceili(size.x / (2.0 * tile.x * ratio)) + 1
	art.size = Vector2(tile.x * count, tile.y)
	art.scale = Vector2.ONE * ratio
	art.position = Vector2((size.x - art.size.x * ratio) * 0.5, 0.0)
