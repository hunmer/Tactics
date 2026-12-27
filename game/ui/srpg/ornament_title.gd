@tool
extends Label

const FRAMES := [
	preload("res://assets/ui/text_frames/lily_b2.webp"),
	preload("res://assets/ui/text_frames/raven_c1.webp"),
]

@export_enum("B2 百合卷草", "C1 紫晶鸦翼") var preset := 0:
	set(value):
		preset = clampi(value, 0, FRAMES.size() - 1)
		if is_node_ready():
			$Accent.texture = FRAMES[preset]


func _ready() -> void:
	$Accent.texture = FRAMES[preset]
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	var frame := $Accent as NinePatchRect
	var height := frame.texture.get_height()
	var ratio := minf(size.y / height, size.x / (frame.patch_margin_left + frame.patch_margin_right))
	if ratio <= 0.0:
		return
	frame.scale = Vector2.ONE * ratio
	frame.size = Vector2(size.x / ratio, height)
	frame.position.y = (size.y - height * ratio) * 0.5
