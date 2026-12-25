extends "res://tools/record_game.gd"

const Iso = preload("res://scripts/iso/iso_projection_3d.gd")
const NAMES = ["烛台", "油灯", "冰晶", "红灯笼", "街灯", "幽蓝焰", "火盆", "翠焰坛", "日耀灯塔"]
const COLORS = ["#ffbf66", "#ffa542", "#56dcff", "#ff5130", "#ffcf60", "#448dff", "#ff8128", "#49ff88", "#ffb832"]
const LEVELS = ["弱光", "中光", "强光"]
const ENERGY = [0.8, 1.8, 3.2]
const RADIUS = [2.2, 3.6, 5.2]
const CENTER := Vector2i(14, 14)

func caption(layer: CanvasLayer, y: float, size: int, tint: Color) -> Label:
	var label := Label.new()
	layer.add_child(label)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.position.y = y
	label.size.x = 320
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_color_override("font_outline_color", Color("#101323"))
	label.add_theme_constant_override("outline_size", 7)
	return label

func _record(args: PackedStringArray) -> void:
	var camera := preload("res://scripts/iso/isometric_camera_3d.gd").new()
	var sun := preload("res://scripts/sunlight_system.gd").new()
	var field := preload("res://scripts/iso/battlefield_renderer.gd").new()
	root.add_child(camera)
	root.add_child(sun)
	root.add_child(field)
	field.enable_environment()
	var terrain := []
	for y in 29:
		var row := []
		for x in 29:
			var depth := x + y - 28
			var side := absi(x - y)
			var tile := &"plain" if absi(depth) <= 1 else &"grass"
			if depth <= -5 and depth >= -8:
				tile = &"water"
			elif (depth < -8 or side >= 11 or depth >= 9) and (x * 3 + y * 7) % 5 < 2:
				tile = &"forest"
			row.append(tile)
		terrain.append(row)
	field.setup(GridSystem.new(29, 29, terrain))
	sun.apply_time(0.0, 1.0)
	field.atmosphere.set_night(1.0)
	field.set_torch_night_amount(1.0)
	var focus := Iso.grid_to_world(CENTER, field.visual_top_level(14, 14))
	camera.focus_position = focus + Vector3.UP * 0.42
	var hud := CanvasLayer.new()
	root.add_child(hud)
	var title := caption(hud, 48, 34, Color("#ffe2a1"))
	title.size.x = root.get_visible_rect().size.x
	var detail := caption(hud, 102, 22, Color.WHITE)
	detail.size.x = title.size.x
	var labels := []
	for i in 3:
		labels.append(caption(hud, 0, 24, Color.WHITE))
	var weather_demo := args.has("weather")
	for shot in (3 if weather_demo else 4):
		var entries := []
		var compare := shot == 3
		title.text = "街灯  ·  三档对照" if compare else "夜间灯火  ·  " + LEVELS[shot]
		detail.text = "同款灯具    /    同一光色" if compare else "亮度 %.1f     /     范围 %.1f" % [ENERGY[shot], RADIUS[shot]]
		for i in 3:
			var index := 4 if compare else shot * 3 + i
			var grade := i if compare else shot
			var cell := CENTER + Vector2i(1, -1) * (3 if compare else 2) * (i - 1)
			entries.append({"cell": cell, "light_style": index + 1, "light_color": COLORS[index],
				"light_energy": ENERGY[grade], "light_range": RADIUS[grade]})
			labels[i].text = "%s  %.1f" % [LEVELS[i], ENERGY[i]] if compare else NAMES[index]
		field.set_torch_blocks(entries)
		if field._torch_lights.size() != 3:
			quit(1)
			return
		for wait_frame in 4:
			await process_frame
		if weather_demo:
			# 固定机位，三段天气都使用同一组灯具与照明配置。
			camera.size = 4.45
			for j in 3:
				labels[j].position = camera.unproject_position(Iso.grid_to_world(entries[j].cell, field.visual_top_level(14, 14))) + Vector2(-160, 76)
			var env: Node3D = field.atmosphere
			for stage in 3:
				print("[lights] group=", shot, " weather=", stage, " frame=", frame)
				title.text = ["晴夜", "强风", "雨夜"][stage] + "  ·  " + LEVELS[shot]
				detail.text = ["地面照明随灯光明暗变化", "火星随风向右飘散", "雨势渐强，露天火焰降低"][stage]
				env.set_weather("rain" if stage == 2 else "clear")
				env.direction = Vector2(1, -1).normalized()
				env.strength = [0.25, 3.8, 1.25][stage]
				if stage == 0 and shot > 0:
					env.advance(6.1) # 切组时让上一场雨的积水退去。
				if stage == 2:
					env.advance(1.0)
				if env.weather != ("rain" if stage == 2 else "clear"):
					quit(1)
					return
				var frames := fps * (4 if stage == 2 else 3)
				for i in frames:
					if args.has("check") and i % fps != fps / 2:
						await process_frame
					elif not await capture_frame():
						return
			continue
		var count := 2 if not args.is_empty() else fps * (5 if compare else 6)
		for i in count:
			var t := smoothstep(0.0, 1.0, float(i) / (count - 1))
			camera.size = lerpf(6.7, 6.0, t) if compare else lerpf(4.9, 4.15, t if shot != 1 else 1.0 - t)
			for j in 3:
				labels[j].position = camera.unproject_position(Iso.grid_to_world(entries[j].cell, field.visual_top_level(14, 14))) + Vector2(-160, 76)
			if not await capture_frame():
				return
	finish_recording()
