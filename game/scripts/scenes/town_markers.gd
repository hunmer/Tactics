## 屏幕空间绘制，缩放镜头时保持图标大小，不参与鼠标命中。
extends Node2D

const Bubble = preload("res://scripts/scenes/town_bubble.gd")
const Residents = preload("res://scripts/scenes/town_residents.gd")
const Quests = preload("res://scripts/campaign/town_sidequests.gd")
const QUEST := 1
const SHOP := 2
const INK := Color("#26202b")
const GOLD := Color("#ffcf59")
const MINT := Color("#79e5c1")

var icons := {}
var camera: Camera3D
var bubble: Bubble


func refresh(sprites: Dictionary, residents: Array, context: Dictionary) -> void:
	icons.clear()
	for npc: Dictionary in residents:
		var sprite := sprites.get(npc.id) as UnitSprite3D
		if sprite == null or npc.get("isDead", false):
			continue
		var asset := str(npc.get("assetId", ""))
		var flags := SHOP if asset in Residents.VENDORS else 0
		if not context.is_empty():
			for option in Quests.options(asset, context.records, context.chapter):
				if option.id == "supply" or (option.id in Quests.QUESTS and context.records.get(option.id, {}).get("state", "active") == "active"):
					flags |= QUEST
					break
		if flags:
			icons[sprite] = flags
	queue_redraw()


func _draw() -> void:
	for sprite: UnitSprite3D in icons:
		if bubble.visible and bubble.speaker == sprite:
			continue
		if not Bubble.head_anchor_visible(camera, sprite, get_viewport_rect().size):
			continue
		var head := sprite.global_position + Vector3.UP * sprite.get_head_y()
		var center := camera.unproject_position(head).round() + Vector2.UP * 16
		var flags: int = icons[sprite]
		var shift := Vector2.RIGHT * 14 if flags == (QUEST | SHOP) else Vector2.ZERO
		if flags & QUEST:
			var p := center - shift
			_badge(p, GOLD)
			draw_rect(Rect2(p + Vector2(-2, -8), Vector2(4, 10)), GOLD)
			draw_circle(p + Vector2(0, 6), 2, GOLD)
		if flags & SHOP:
			var p := center + shift
			_badge(p, MINT)
			draw_arc(p + Vector2.UP * 3, 4, PI, TAU, 12, MINT, 2, true)
			draw_rect(Rect2(p + Vector2(-7, -3), Vector2(14, 10)), MINT)
			draw_line(p + Vector2(-4, 0), p + Vector2(4, 0), INK, 2)


func _badge(p: Vector2, tint: Color) -> void:
	draw_circle(p, 13, INK, true, -1, true)
	draw_circle(p, 11, tint, false, 1.5, true)
