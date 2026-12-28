## srpg_forecast_gauge.gd — 对称 HP 预演槽；只绘制输入的当前/剩余值，不计算伤害
class_name SrpgForecastGauge
extends NinePatchRect

const UIThemeScript = preload("res://scripts/ui/ui_theme.gd")

var _flash_loss := false
var _phase := 0.0
var current_hp: float = 0.0
var remaining_hp: float = 0.0
var maximum_hp: float = 1.0
var side: String = "left"
var fill_color: Color:
	get:
		return $Bar.self_modulate


func _init() -> void:
	set_process(false)
	visibility_changed.connect(_sync_flash)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_values(current: float, remaining: float, maximum: float, side_id: String, color: Color, reduce_motion := false) -> void:
	current_hp = maxf(0.0, current)
	remaining_hp = clampf(remaining, 0.0, current_hp)
	maximum_hp = maxf(1.0, maximum)
	side = side_id
	var bar := $Bar as ProgressBar
	bar.self_modulate = color
	bar.fill_mode = ProgressBar.FILL_BEGIN_TO_END if side == "left" else ProgressBar.FILL_END_TO_BEGIN
	bar.max_value = maximum_hp
	bar.value = remaining_hp
	_flash_loss = remaining_hp < current_hp and not reduce_motion
	_sync_flash()
	queue_redraw()


func _sync_flash() -> void:
	set_process(_flash_loss and is_visible_in_tree())


func _process(delta: float) -> void:
	_phase = fmod(_phase + delta * TAU / 0.8, TAU)
	queue_redraw()


func _draw() -> void:
	if remaining_hp >= current_hp:
		return
	var bar := $Bar as ProgressBar
	var current_width := bar.size.x * minf(current_hp / maximum_hp, 1.0)
	var remaining_width := bar.size.x * bar.ratio
	var loss_x := remaining_width if side == "left" else bar.size.x - current_width
	var loss_alpha := 0.6 + 0.36 * cos(_phase) if _flash_loss else 0.68
	var loss := Rect2(bar.position + Vector2(loss_x, 0), Vector2(current_width - remaining_width, bar.size.y))
	draw_rect(loss, Color(UIThemeScript.SRPG_BONE, loss_alpha))
