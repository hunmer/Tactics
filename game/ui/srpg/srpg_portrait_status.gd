## 独立于光环贴图的状态层，避免选中金环被阵营色二次染色。
class_name SrpgPortraitStatus
extends Control

var hp_ratio := -1.0
var selected := false
var faction_color := Color.WHITE


func set_status(color: Color, hp: float, maximum: float, active: bool) -> void:
	faction_color = color
	hp_ratio = clampf(hp / maximum, 0.0, 1.0) if maximum > 0.0 else -1.0
	selected = active
	queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	var diameter := minf(size.x, size.y)
	if diameter < 8.0:
		return
	if selected:
		var gold := Color("ffdb72")
		var radius := diameter * 0.48
		draw_arc(center, radius, 0, TAU, 96, Color(gold, 0.28), diameter * 0.075, true)
		draw_arc(center, radius, 0, TAU, 96, gold, maxf(1.5, diameter * 0.018), true)
	if hp_ratio < 0.0:
		return
	var width := maxf(2.0, diameter * 0.035)
	var radius := diameter * 0.395
	draw_arc(center, radius, 0, TAU, 96, Color("17131b"), width + 1.5, true)
	if hp_ratio > 0.0:
		draw_arc(center, radius, -PI / 2, TAU * hp_ratio - PI / 2, 96, faction_color, width, true)
