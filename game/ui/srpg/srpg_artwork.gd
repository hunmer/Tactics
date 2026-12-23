## 透明 PNG 图标、分隔线、角饰、横幅与光环共用的显示组件。
class_name SrpgArtwork
extends TextureRect


func configure(file: String, extent: Vector2, tint: Color, mirror_x := false, mirror_y := false) -> void:
	texture = SrpgAssets.ui_texture(file)
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = extent
	self_modulate = tint
	flip_h = mirror_x
	flip_v = mirror_y
