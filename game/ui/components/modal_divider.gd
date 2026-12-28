@tool
extends Control

const LINE := preload("res://srpg-ui-prototype/assets/ui/divider_07.png")


func _draw() -> void:
	# 原图 532×51。保留两端和中央花纹的比例，只伸缩两段直线。
	var height := minf(size.y, size.x * 51.0 / 532.0)
	var tip := roundf(80.0 * height / 51.0)
	var half_flower := roundf(106.0 * height / 51.0)
	var center := roundf(size.x * 0.5)
	var source := [0, 80, 160, 372, 452, 532]
	var target := [0.0, tip, center - half_flower, center + half_flower, size.x - tip, size.x]
	for i in 5:
		draw_texture_rect_region(LINE,
			Rect2(target[i], (size.y - height) * 0.5, target[i + 1] - target[i], height),
			Rect2(source[i], 0, source[i + 1] - source[i], 51))
