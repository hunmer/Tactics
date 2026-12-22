extends CanvasLayer
## 使用真实时间统计绘制帧率，暂停和战斗变速不影响读数。

var _label := Label.new()
var _since: int
var _frames: int


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_constant_override("outline_size", 4)
	_label.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.08, 0.95))
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label.text = "— FPS"
	add_child(_label)
	_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_label.offset_left = -102
	_label.offset_right = -12
	_label.offset_top = 2
	_label.offset_bottom = 23
	_since = Time.get_ticks_usec()


func _process(_delta: float) -> void:
	_frames += 1
	var now := Time.get_ticks_usec()
	if now - _since >= 250000:
		_label.text = "%d FPS" % roundi(_frames * 1000000.0 / (now - _since))
		_since = now
		_frames = 0
