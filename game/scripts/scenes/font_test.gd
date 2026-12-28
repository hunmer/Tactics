extends ColorRect

@export var system_font: SystemFont
var samples: Array[Label] = []


func _ready() -> void:
	for family in ["缝合像素", "系统衬线"]:
		for pixels in [12, 16, 24]:
			var title := Label.new()
			title.text = "%s  %d px" % [family, pixels]
			%Rows.add_child(title)
			for mode in [OVERSAMPLING_WITH_SCALE_DISABLED, OVERSAMPLING_WITH_SCALE_ENABLED]:
				# 容器负责排版，避免 GridContainer 布局时重置文字缩放。
				var cell := ColorRect.new()
				cell.color = Color("1c2835")
				cell.clip_contents = true
				cell.size_flags_horizontal = SIZE_EXPAND_FILL
				%Rows.add_child(cell)
				var label := Label.new()
				if family == "系统衬线":
					label.add_theme_font_override("font", system_font)
					label.texture_filter = TEXTURE_FILTER_LINEAR
				label.add_theme_font_size_override("font_size", pixels)
				label.oversampling_with_scale = mode
				cell.add_child(label)
				samples.append(label)
	%Sample.text_changed.connect(_set_text)
	%Zoom.value_changed.connect(_set_zoom)
	%Reset.pressed.connect(func(): %Zoom.value = 100)
	_set_text(%Sample.text)
	_set_zoom(%Zoom.value)


func _set_text(value: String) -> void:
	for label in samples:
		label.text = value


func _set_zoom(percent: float) -> void:
	%Percent.text = "%d%%" % percent
	var factor := percent / 100.0
	for label in samples:
		var height := label.get_line_height() * factor
		var row_height := maxf(64, ceilf(height) + 16)
		label.get_parent().custom_minimum_size.y = row_height
		label.scale = Vector2.ONE * factor
		label.position = Vector2(12, roundf((row_height - height) / 2))
