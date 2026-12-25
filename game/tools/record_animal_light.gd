extends "res://tools/record_game.gd"

const Animal = preload("res://scripts/iso/map_animal.gd")

func _record(args: PackedStringArray) -> void:
	var camera := preload("res://scripts/iso/isometric_camera_3d.gd").new()
	var sun := preload("res://scripts/sunlight_system.gd").new()
	var field := BattlefieldRenderer.new()
	root.add_child(camera)
	root.add_child(sun)
	root.add_child(field)
	field.enable_environment()
	var terrain := []
	for y in 15:
		var row := []
		for x in 15:
			row.append(&"grass")
		terrain.append(row)
	field.setup(GridSystem.new(15, 15, terrain))
	var reserved := {}
	var focus := Vector3.ZERO
	for i in 3:
		var a := Animal.new()
		field.add_child(a)
		if not a.setup(["fox", "husky", "dog"][i], Vector2i(6+i, 8-i), field, reserved) or not a._idle_normal:
			quit(1)
			return
		a._wait = 60.0
		if i == 0:
			a.flip_h = true
			a._material.set_shader_parameter("flipped", true)
		if i == 1:
			focus = a.position
	camera.focus_position = focus + Vector3.UP * 0.29
	var lamp := OmniLight3D.new()
	root.add_child(lamp)
	lamp.light_color = Color("#ffb663")
	lamp.omni_range = 2.15
	lamp.light_energy = 0.0
	for i in 5:
		await process_frame
	camera.size = 1.86
	var hud := CanvasLayer.new()
	root.add_child(hud)
	var label := Label.new()
	hud.add_child(label)
	label.position = Vector2(52, 42)
	label.add_theme_font_size_override("font_size", 30)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color("#172230"))
	var test := args.has("check")
	for i in (14 if test else 14 * fps):
		var t := float(i) if test else float(i) / fps
		var progress := lerpf(0.28, 0.8, smoothstep(0.5, 7.5, t))
		var night := sun.night_amount_for_progress(progress)
		sun.apply_time(progress, night)
		field.atmosphere.set_night(night)
		lamp.light_energy = 2.0 * smoothstep(8.0, 9.0, t)
		lamp.position = focus + camera.global_basis.z * 0.68 + Vector3.UP * 0.34 + camera.global_basis.x * lerpf(-1.55, 1.55, smoothstep(9.0, 13.8, t))
		label.text = "晨光" if t < 2.5 else ("日照" if t < 5 else ("暮色" if t < 6.7 else ("夜间" if t < 8 else "夜间  ·  移动暖光")))
		if not await capture_frame():
			return
	if lamp.light_energy < 1.9 or sun.sun.light_energy > 0.01 or reserved.size() != 3:
		quit(1)
		return
	finish_recording()
