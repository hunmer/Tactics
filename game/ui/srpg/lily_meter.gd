@tool
extends ProgressBar

# B2 原图高 448，内槽高 256。仅拉长两端花饰之间的直线。
func _ready() -> void:
	resized.connect(_fit_frame)
	_fit_frame()


func _fit_frame() -> void:
	var rim := $Accent as NinePatchRect
	var ratio := size.y / (rim.texture.get_height() - rim.patch_margin_top - rim.patch_margin_bottom)
	if ratio <= 0.0:
		return
	rim.scale = Vector2.ONE * ratio
	rim.position = -Vector2(rim.patch_margin_left, rim.patch_margin_top) * ratio
	rim.size = Vector2(size.x / ratio + rim.patch_margin_left + rim.patch_margin_right, rim.texture.get_height())
