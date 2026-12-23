## 可独立覆盖任意 Control 的纸面装饰。三层从底到顶为花饰、内阴影、金边。
@tool
class_name SrpgPaperDecor
extends Control

const FLORAL := preload("res://assets/ui/backgrounds/paper_damask.png")
const GOLD := preload("res://assets/ui/backgrounds/worn_gold.png")
const SHADOW := preload("res://assets/ui/backgrounds/paper_shadow.png")

@export_range(0, 1, 0.01) var floral_opacity := 0.4:
	set(value):
		floral_opacity = value
		queue_redraw()
@export_range(0.1, 1.0, 0.01) var floral_scale := 0.86:
	set(value):
		floral_scale = value
		queue_redraw()
@export_range(0, 1, 0.01) var shadow_opacity := 0.65:
	set(value):
		shadow_opacity = value
		queue_redraw()
@export_range(0, 96, 1) var shadow_depth := 40.0:
	set(value):
		shadow_depth = value
		queue_redraw()
@export_range(0, 80, 1) var gold_corner := 32.0:
	set(value):
		gold_corner = value
		queue_redraw()
@export var gold_tint := Color.WHITE:
	set(value):
		gold_tint = value
		queue_redraw()


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


func _draw() -> void:
	var side := minf(size.x, size.y)
	if side <= 0:
		return
	if floral_opacity > 0:
		var extent := Vector2.ONE * side * floral_scale
		draw_texture_rect(FLORAL, Rect2((size - extent) * 0.5, extent), false, Color(Color.WHITE, floral_opacity))
	if shadow_opacity > 0:
		_draw_edge(SHADOW, 320, shadow_depth, Color(0.12, 0.06, 0.03, shadow_opacity), true)
	_draw_edge(GOLD, 144, gold_corner, gold_tint, false)


## 源图切片以像素计，绘制时缩放坐标系，让小面板上的角饰不会交叠。
func _draw_edge(texture: Texture2D, patch: float, reach: float, tint: Color, center: bool) -> void:
	if reach <= 0:
		return
	var factor := minf(reach, minf(size.x, size.y) * 0.5) / patch
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * factor)
	RenderingServer.canvas_item_add_nine_patch(
		get_canvas_item(), Rect2(Vector2.ZERO, size / factor), Rect2(Vector2.ZERO, texture.get_size()),
		texture.get_rid(), Vector2.ONE * patch, Vector2.ONE * patch,
		RenderingServer.NINE_PATCH_STRETCH, RenderingServer.NINE_PATCH_STRETCH, center, tint
	)
	draw_set_transform(Vector2.ZERO)
