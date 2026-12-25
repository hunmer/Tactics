## 仅录制时固定随机序列，走城镇原有逐格移动和进屋流程。
extends "res://tools/record_game.gd"

const Demo = preload("res://tools/house_demo.gd")
const Loader = preload("res://scripts/core/battlefield_loader.gd")
const Iso = preload("res://scripts/iso/iso_projection_3d.gd")

func _record(_args: PackedStringArray) -> void:
	var loaded := Loader.load_battlefield_inline(Demo.document())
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
	for crossing in 4:
		var entering := crossing % 2 == 0
		for tick in 3 * fps:
			var active = transition.current
			active._hint.get_parent().hide()
			active.get_node("EnvironmentControls").hide()
			active.board.set_process(false)
			active._follow_actor = false
			if active == town:
				camera.focus_position = Iso.grid_to_world(Vector2i(8, 7)) + Vector3.UP * 0.58
			else:
				active.board.camera.focus_position = Iso.grid_to_world(Vector2i(4, 3))
				active.board.camera.zoom = 3.4
			if tick == fps or (crossing == 0 and tick == fps / 2):
				if not active._start_step(Vector2i.UP if entering else Vector2i.DOWN):
					push_error("移动失败 %s" % active.hero.position)
					quit(1)
					return
			if transition._style != last:
				last = transition._style
				print("ROOM style=", last, " frame=", frame)
				if last != count % 3:
					quit(1)
					return
				count += 1
			if not await capture_frame():
				return
		var arrived = transition.current
		var expected := Vector2i(4, 4) if entering else Vector2i(8, 10)
		if arrived.hero.position != expected or (arrived == town) == entering or arrived._sunlight.sun.visible == entering:
			push_error("地图或出入口错误")
			quit(1)
			return
	if count != 4:
		quit(1)
		return
	finish_recording()
