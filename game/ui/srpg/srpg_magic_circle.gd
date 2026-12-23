## srpg_magic_circle.gd — 独立着色的旋转星盘装饰；不拦截输入
class_name SrpgMagicCircle
extends SrpgArtwork

const ComponentThemeScript = preload("res://ui/theme/component_theme.gd")

@export var seconds_per_turn: float = ComponentThemeScript.SRPG_ROTATION_SECONDS
@export var clockwise: bool = true
@export var reduce_motion: bool = false


func _init() -> void:
	resized.connect(_center_pivot)


func _center_pivot() -> void:
	pivot_offset = size * 0.5


func set_motion(period: float, forward: bool = true, paused: bool = false) -> void:
	seconds_per_turn = maxf(0.0, period)
	clockwise = forward
	reduce_motion = paused


func _ready() -> void:
	# 工厂在入树前已设置尺寸，首次布局可能不会触发 resized。
	_center_pivot()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)


func _process(delta: float) -> void:
	if reduce_motion or not is_visible_in_tree() or seconds_per_turn <= 0.0:
		return
	rotation += delta * TAU / seconds_per_turn * (1.0 if clockwise else -1.0)
