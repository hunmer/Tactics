extends CanvasLayer
## 使用真实时间统计绘制帧率，暂停和战斗变速不影响读数。

var _label := preload("res://ui/layouts/fps.tscn").instantiate() as Label
var _since: int
var _frames: int


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_label)
	_since = Time.get_ticks_usec()


func _process(_delta: float) -> void:
	_frames += 1
	var now := Time.get_ticks_usec()
	if now - _since >= 250000:
		_label.text = "%d FPS" % roundi(_frames * 1000000.0 / (now - _since))
		_since = now
		_frames = 0
