## iso/iso_coords.gd — 二维地块柱与屏幕坐标换算。三维战场使用 iso_projection_3d.gd。
class_name IsoCoords
extends RefCounted

const TILE_W := 32.0
const TILE_H := 16.0
const LEVEL_H := 10.0


## cell (x,y) → 屏幕坐标（菱形顶面中心，像素）。推荐入口。
static func to_screen(x: float, y: float, level: float = 0.0) -> Vector2:
	return Vector2(
		(x - y) * TILE_W * 0.5,
		(x + y) * TILE_H * 0.5 - level * LEVEL_H,
	)


## 屏幕坐标 → cell（四舍五入）。
## 输入：相对 board（Node2D）的局部坐标或全局世界坐标（两者在 board 无平移时一致）。
static func to_cell(world: Vector2) -> Vector2i:
	# 反解：sx = (cx-cy)*W/2, sy = (cx+cy)*H/2
	# → (cx-cy) = sx/(W/2) = 2sx/W； (cx+cy) = sy/(H/2) = 2sy/H
	# → cx = ((2sx/W) + (2sy/H)) / 2 = sx/W + sy/H
	# → cy = ((2sy/H) - (2sx/W)) / 2 = sy/H - sx/W
	var hx := world.x / TILE_W
	var hy := world.y / TILE_H
	return Vector2i(roundi(hx + hy), roundi(hy - hx))
