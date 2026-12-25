## 仅录制时固定随机序列，走城镇原有逐格移动和进屋流程。
extends "res://tools/record_game.gd"

const House = preload("res://scripts/assets/builtin_house_assets.gd")
const Loader = preload("res://scripts/core/battlefield_loader.gd")
const Iso = preload("res://scripts/iso/iso_projection_3d.gd")

func _record(_args: PackedStringArray) -> void:
	var asset := House.snapshot()
	var rows := []
	rows.resize(14)
	rows.fill("................")
	var loaded := Loader.load_battlefield_inline({
		"mapType": "scene", "rows": rows, "weather": "rain",
		"user_assets": {asset.id: asset},
		"buildings": [{"instance_id": "home", "asset_id": asset.id, "x": 5, "y": 3, "rotation": 0}],
		"playerUnits": [{"class": "swordsman", "x": 8, "y": 11}],
	})
	if not loaded.ok:
		push_error(str(loaded))
		quit(1)
		return
	var town = load("res://scripts/scenes/campaign_town.gd").new()
	town.chapter = loaded.chapter
	town.studio_preview = true
	root.add_child(town)
	town._hint.get_parent().hide()
	town.get_node("EnvironmentControls").hide()
	town.board.set_process(false)
	var camera = town.board.camera
	camera.focus_position = Iso.grid_to_world(Vector2i(8, 7)) + Vector3.UP * 0.58
	camera.zoom = 1.47
	var transition = town._room_transition
	var rng := RandomNumberGenerator.new()
	for i in 1000:
		rng.seed = i
		if rng.randi_range(0, 2) == 0 and rng.randi_range(1, 2) == 1 and rng.randi_range(1, 2) == 1 and rng.randi_range(1, 2) == 1:
			transition._rng.seed = i
			break
	for i in 30:
		await process_frame
	var last := -1
	var count := 0
	var step := ceili(0.25 * fps)
	for crossing in 4:
		var direction := Vector2i.UP if crossing % 2 == 0 else Vector2i.DOWN
		for tick in 3 * fps:
			if tick >= fps and tick <= fps + 4 * step and (tick - fps) % step == 0:
				if not town._start_step(direction):
					push_error("移动失败 %s" % town.hero.position)
					quit(1)
					return
				town._follow_actor = false
			if transition._style != last:
				last = transition._style
				print("ROOM style=", last, " frame=", frame)
				if last != count % 3:
					quit(1)
					return
				count += 1
			var indoor: bool = town.renderer.active_room == "home"
			if indoor and (town.renderer.room_map == null or town.renderer.room_map.grid == town.grid or town.renderer._terrain_3d.visible):
				push_error("室内地图未独立")
				quit(1)
				return
			if not indoor:
				camera.focus_position = Iso.grid_to_world(Vector2i(8, 7)) + Vector3.UP * 0.58
			if not await capture_frame():
				return
		if town.renderer.active_room != ("home" if crossing % 2 == 0 else "") or town._sunlight.sun.visible != (crossing % 2 == 1):
			push_error("房屋环境切换失败")
			quit(1)
			return
		if crossing % 2 == 0:
			var route: Array = town._walking_path(Vector2i(8, 9))
			if route.is_empty() or route.back() != Vector2i(8, 9) or not town._walking_path(Vector2i(8, 11)).is_empty():
				push_error("室内寻路未限制在房间和出口")
				quit(1)
				return
		elif town.hero.position != Vector2i(8, 11) or not town.renderer._terrain_3d.visible:
			push_error("未返回室外起点")
			quit(1)
			return
	if count != 4:
		quit(1)
		return
	finish_recording()
