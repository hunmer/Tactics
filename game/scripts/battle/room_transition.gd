## 只负责遮罩，地图解析与切换由冒险或工作台宿主负责。
extends CanvasLayer

const HALF_SECONDS := 0.32
var busy := false
var _mask := ShaderMaterial.new()
var _cover := ColorRect.new()
var _rng := RandomNumberGenerator.new()
var _style := -1


func _ready() -> void:
	layer = 110
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mask.shader = preload("res://shaders/room_transition.gdshader")
	_cover.material = _mask
	_cover.hide()
	add_child(_cover)


func close() -> void:
	busy = true
	_style = _rng.randi_range(0, 2) if _style < 0 else (_style + _rng.randi_range(1, 2)) % 3
	_mask.set_shader_parameter("style", _style)
	# 风声峰值在 0.48 秒，随短转场加速到闭幕时落下。
	_show_cover(&"spotlight", 0.48 / HALF_SECONDS)
	await _wipe(false)


func _show_cover(cue: StringName, rate: float) -> void:
	_cover.show()
	get_node("/root/Sfx").play(cue, 0.0, rate)


func reveal() -> void:
	await get_tree().process_frame
	await _wipe(true)
	_cover.hide()
	busy = false


func _wipe(opening: bool) -> void:
	_mask.set_shader_parameter("opening", opening)
	var tween := create_tween().set_trans(Tween.TRANS_SINE)
	tween.tween_method(func(amount: float): _mask.set_shader_parameter("cover", amount),
		1.0 if opening else 0.0, 0.0 if opening else 1.0, HALF_SECONDS)
	await tween.finished
