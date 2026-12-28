class_name SrpgInfoRow
extends HBoxContainer

enum StatusFill { ORIGINAL, HOLLOW, SOLID }

var _status_source: Texture2D
var _status_masks := {}
@export var status_fill := StatusFill.ORIGINAL:
	set(value):
		status_fill = value
		if _status_source != null:
			$Accent.texture = _status_texture()


func is_status() -> bool:
	return _status_source != null


func _status_texture() -> Texture2D:
	if _status_source == null or status_fill == StatusFill.ORIGINAL:
		return _status_source
	if _status_masks.has(status_fill):
		return _status_masks[status_fill]
	# 状态目录的菱形底和白色图案合在同一张图里，保留原始抗锯齿外缘。
	var source := _status_source.get_image()
	var mask := Image.create(source.get_width(), source.get_height(), false, Image.FORMAT_RGBA8)
	var center := Vector2(source.get_size()) * 0.5
	for y in source.get_height():
		for x in source.get_width():
			var pixel := source.get_pixel(x, y)
			var glyph := smoothstep(0.64, 0.94, minf(pixel.r, minf(pixel.g, pixel.b)))
			var offset := (Vector2(x + 0.5, y + 0.5) - center).abs() / center
			var edge := smoothstep(0.82, 0.88, offset.x + offset.y)
			var alpha := maxf(edge, glyph) if status_fill == StatusFill.HOLLOW else 1.0 - glyph
			mask.set_pixel(x, y, Color(1, 1, 1, pixel.a * alpha))
	_status_masks[status_fill] = ImageTexture.create_from_image(mask)
	return _status_masks[status_fill]


func set_status(title: String, image: Texture2D, turns: int, beneficial: bool) -> void:
	if image != _status_source:
		_status_source = image
		_status_masks.clear()
	$Accent.texture = _status_texture()
	$Accent.visible = image != null
	$Caption.text = title
	$Detail.text = "%d 回合" % maxi(turns, 0)
	$Detail.theme_type_variation = &"SrpgGreen" if beneficial else &"SrpgRed"


func set_objective(title: String, progress: int, target: int) -> void:
	_status_source = null
	_status_masks.clear()
	target = maxi(target, 1)
	progress = clampi(progress, 0, target)
	var done := progress == target
	$Accent.texture = SrpgAssets.ui_texture("icon_check.png" if done else "icon_flags.png")
	$Accent.visible = true
	$Caption.text = title
	$Detail.text = "已完成" if done else "%d / %d" % [progress, target]
	$Detail.theme_type_variation = &"SrpgGreen" if done else &"SrpgGold"
