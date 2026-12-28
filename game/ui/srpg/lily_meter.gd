@tool
extends ProgressBar

# B2 两侧花饰各宽 448，填充从原图 288 处开始，延伸到卷草下方。
const FILL_INSET_X := 288.0

func _ready() -> void:
	resized.connect(_fit_frame)
	_fit_frame()


func _fit_frame() -> void:
	var rim := $Accent as NinePatchRect
	var ratio := size.y / (rim.texture.get_height() - rim.patch_margin_top - rim.patch_margin_bottom)
	if ratio <= 0.0:
		return
	rim.scale = Vector2.ONE * ratio
	rim.position = -Vector2(FILL_INSET_X, rim.patch_margin_top) * ratio
	rim.size = Vector2(size.x / ratio + 2 * FILL_INSET_X, rim.texture.get_height())
