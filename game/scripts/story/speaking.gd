## 原 GIF 按行排列，30 帧，每帧 100 ms。
extends Sprite2D

var _elapsed := 0.0


func _init() -> void:
	name = "Speaking"
	texture = preload("res://assets/markers/speaking.png")
	hframes = 6
	vframes = 5
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _process(delta: float) -> void:
	_elapsed += delta
	frame = floori(_elapsed * 10.0) % (hframes * vframes)
