extends SceneTree

const Water := preload("res://scripts/iso/battle_water.gd")
const Field = preload("res://scripts/iso/battle_environment.gd")
var failures := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _initialize() -> void:
	call_deferred("_run")


func _check_turn_clock(battle: Node) -> void:
	# 使用实际预览场景，直接推进显示时钟，不等待真实时间。
	battle.turn = TurnManager.new()
	battle.add_child(battle.turn)
	battle.chapter.time_of_day = 23
	battle._set_lighting_turn(1)
	battle._process(15)
	check(is_zero_approx(battle._lighting_progress), "未设置每轮小时数时每 15 秒走一小时")
	battle.chapter.hours_per_turn = 0
	battle._set_lighting_turn(1)
	battle.turn.restore_state(&"player", 2)
	battle._process(120)
	check(is_equal_approx(battle._lighting_progress * 24, 23), "固定深夜不受回合或实时时间影响")
	battle.chapter.hours_per_turn = 0.5
	battle._set_lighting_turn(2)
	battle.turn.restore_state(&"player", 3)
	battle._process(0.5)
	check(is_equal_approx(battle._lighting_progress * 24, 23.75), "换轮前半秒向前推进半个时段")
	battle._process(0.5)
	battle._process(120)
	check(is_zero_approx(battle._lighting_progress), "换轮一秒跨过午夜，静置不再前进")


func _check_surface_steps(renderer: Node) -> void:
	renderer.setup(GridSystem.new(3, 1, [[&"snow", &"sand", &"water"]]))
	var field: Field = renderer.atmosphere
	var terrain: Node = renderer._terrain_3d
	var runner := UnitSprite3D.new()
	root.add_child(runner)
	runner.unit = {"moveType": &"foot"}
	runner._pose = CharacterSheet.POSE_RUN
	field.units = {"runner": runner}
	var snow := Field.Iso.grid_to_world(Vector2i.ZERO, 1)
	runner.position = snow - Vector3.RIGHT * 0.2
	field.advance(0.05)
	check(field.steps._clippings.is_empty(), "雪地站立无颗粒")
	runner.position = snow
	field.advance(0.05)
	check(field.steps._clippings.size() == 5 and field.steps._clippings[0].kind == &"snow", "踏雪扬起白色雪粉")
	check(field.steps._tracks.size() == 1 and field.layers.Tracks.multimesh.visible_instance_count == 1, "雪面落印")
	var first: Transform3D = field.steps._tracks[0].transform
	check(first.origin.z > 0 and is_equal_approx(first.origin.y, snow.y + 0.005), "右脚贴合雪面")
	var lift: float = field.steps._clippings[0].velocity.y
	runner.position.x += Field.Iso.GRID_STEP
	field.advance(0.18)
	check(field.steps._clippings.size() == 10 and field.steps._clippings.back().kind == &"sand", "跨地形保留雪粉并扬沙")
	check(field.steps._clippings[5].velocity.y < lift, "沙尘比雪粉贴地")
	check(field.steps._tracks.size() == 2 and field.steps._tracks[1].transform.origin.z < 0, "跨地形左右脚交替")
	field.advance(0.5)
	check(field.steps._clippings.is_empty(), "沙雪颗粒消退")
	runner.position.x += Field.Iso.GRID_STEP
	field.advance(0.18)
	check(terrain.active_water_ripple_count() == 1, "水面只产生一圈脚步涟漪")
	var ripple: Dictionary = terrain._water_ripples[0]
	check(is_equal_approx(ripple.position.y, snow.y - Field.Iso.LEVEL_HEIGHT * 0.5 + 0.004), "涟漪贴合水面")
	runner.unit.moveType = &"flying"
	runner.position.x -= Field.Iso.GRID_STEP
	field.advance(0.18)
	check(field.steps._clippings.is_empty(), "飞过沙地不扬尘")
	runner.position.x += Field.Iso.GRID_STEP
	field.advance(0.18)
	check(terrain.active_water_ripple_count() == 2 and terrain._water_ripples.back().strength < ripple.strength, "掠水产生淡波纹")
	terrain._advance_water_ripples(1.1)
	check(terrain.active_water_ripple_count() == 0, "水波消退")
	runner.position = snow
	field.advance(0.05)
	check(terrain.active_water_ripple_count() == 0 and field.steps._clippings.is_empty(), "瞬移不触发地形脚步")
	check(field.steps._tracks.size() == 2, "水面、飞行和瞬移不留脚印")
	field.advance(2.0)
	check(field.steps._tracks.size() == 1 and field.steps._tracks[0].transform == first, "沙地足迹先消退")
	field.advance(2.0)
	check(field.steps._tracks.is_empty() and field.layers.Tracks.multimesh.visible_instance_count == 0, "雪地足迹完全回收")
	runner.unit.moveType = &"foot"
	runner.strolling = true
	runner.position.z += 0.32
	field.advance(0.3)
	check(field.steps._tracks.size() == 1 and field.steps._clippings.is_empty(), "慢走留痕而不扬雪")
	var turn: Transform3D = field.steps._tracks[0].transform
	check(turn.basis.y == Vector3.BACK and turn.origin.z + Field.Steps.SOLE_SIZE.y * 0.5 <= Field.Iso.GRID_STEP * 0.5 + 0.0001,
		"转向后鞋尖顺着行进方向且不越出地块")
	field.steps._leave_track("second", Vector2i.ZERO, snow, Vector3.RIGHT, &"snow")
	check(field.steps._tracks.back().transform.origin.z > 0, "不同角色各自交替落脚")
	for i in Field.Steps.MAX_TRACKS:
		field.steps._leave_track("second", Vector2i.ZERO, snow, Vector3.RIGHT, &"snow")
	field.advance(0.01)
	check(field.steps._tracks.size() == Field.Steps.MAX_TRACKS and field.layers.Tracks.multimesh.visible_instance_count == Field.Steps.MAX_TRACKS,
		"超出脚印预算时复用批次")
	renderer.rebuild_all()
	check(field.steps._tracks.is_empty() and not field.layers.has("Tracks"), "重建清理脚印")
	runner.free()


func _check_puddle_steps(renderer: Node) -> void:
	renderer.setup(GridSystem.new(5, 1, [[&"plain", &"plain", &"village", &"plain", &"village"]]))
	var field: Field = renderer.atmosphere
	var terrain: Node = renderer._terrain_3d
	var runner := UnitSprite3D.new()
	root.add_child(runner)
	runner.unit = {"moveType": &"foot"}
	runner._pose = CharacterSheet.POSE_RUN
	field.units = {"splasher": runner}
	field.set_weather("rain")
	var dry := Field.Iso.grid_to_world(Vector2i(2, 0), 1)
	var wet := Field.Iso.grid_to_world(Vector2i(3, 0), 1)
	var next := Field.Iso.grid_to_world(Vector2i(4, 0), 1)
	runner.position = dry - Vector3.RIGHT * 0.2
	field.advance(2.0)
	var material: ShaderMaterial = field.layers.Puddles.material_override
	check(material.get_shader_parameter("basins") == Field.PuddleMap.texture(), "水面和脚步共用高度图")
	check(Field.PuddleMap.depth(dry, 1.0) == 0.0 and Field.PuddleMap.depth(wet, 1.0) == 1.0, "晴雨地表采样")
	runner.position = dry
	field.advance(0.05)
	check(terrain.active_water_ripple_count() == 0 and field.steps._clippings.is_empty(), "雨中干地不溅水")
	runner.position = wet
	field.advance(0.18)
	check(terrain.active_water_ripple_count() == 1 and terrain._water_ripples[0].kind == &"puddle", "跑入积水出现一圈涟漪")
	check(field.steps._clippings.size() == 5 and field.steps._clippings[0].kind == &"puddle", "水珠替代草屑")
	runner.position.x += 0.05
	field.advance(0.01)
	check(terrain.active_water_ripple_count() == 1 and field.steps._clippings.size() == 5, "按步距触发，短距离不叠加")
	field.advance(0.75)
	terrain._advance_water_ripples(0.75)
	check(terrain.active_water_ripple_count() == 0 and field.steps._clippings.is_empty(), "短涟漪和水珠回收")
	runner.strolling = true
	runner.position = next
	field.advance(0.65)
	check(terrain.active_water_ripple_count() == 1 and field.steps._clippings.is_empty(), "慢走只产生涟漪")
	terrain._advance_water_ripples(0.75)
	runner.strolling = false
	runner.unit.moveType = &"flying"
	runner.position = wet
	field.advance(0.18)
	check(terrain.active_water_ripple_count() == 0 and field.steps._clippings.is_empty(), "飞过积水不溅水")
	runner.unit.moveType = &"foot"
	runner.position = next + Vector3.UP * Field.Iso.LEVEL_HEIGHT
	field.advance(0.18)
	check(terrain.active_water_ripple_count() == 0 and field.steps._clippings.is_empty(), "上层不触发下层积水")
	field.set_weather("clear")
	field.advance(6.0)
	runner.position = next
	field.advance(0.05)
	runner.position.x -= 0.2
	field.advance(0.05)
	check(terrain.active_water_ripple_count() == 0 and field.steps._clippings.is_empty(), "退水后不再触发")
	runner.free()


func _check_storm(renderer: Node) -> void:
	renderer.setup(GridSystem.new(3, 1, [[&"plain", &"grass", &"water"]]))
	var field: Field = renderer.atmosphere
	field.set_weather("rain")
	var drizzle := field.intensity
	field.advance(5.0)
	var peak := field.intensity
	check(peak > 0.99 and peak > drizzle, "小雨渐强")
	check(field.layers.Puddles.material_override.get_shader_parameter("intensity") == peak, "雨势同步水洼")
	field.advance(5.0)
	check(field.intensity < 0.35 and field.wetness == 1.0, "阵雨减弱仍保留水洼")
	field.set_weather("snow")
	field.advance(5.0)
	var cover := field.snow_cover
	var time := field.climate.fall_time
	var split := Field.new()
	split.set_weather("snow")
	for i in 100:
		split.advance(0.05)
	check(is_equal_approx(split.snow_cover, cover) and split.climate.fall_time.is_equal_approx(time), "分帧不改变雪量和飘落进度")
	split.free()
	check(cover > 0.0 and cover < 1.0 and field.intensity > 0.99, "暴雪逐步堆积")
	renderer.rebuild_all()
	check(field.snow_cover == cover and field.layers.Weather.material_override.get_shader_parameter("fall_time") == time,
		"重建不重置雪量与风雪进度")
	var grass: ShaderMaterial = field.ground(renderer._surface_texture(&"grass", &"top"))
	check(grass.get_shader_parameter("snow_cells") == field.climate._snow_mask and field.climate._snow_mask.get_size() == Vector2(3, 1),
		"重建后重新绑定地图掩码")
	check(not field.climate.puddle_heights.has(Vector2i(2, 0)), "河面不参与积雪")
	field.advance(10.0)
	check(field.snow_cover == 1.0 and grass.get_shader_parameter("snow_cover") == 1.0, "积雪上限")
	var runner := Node3D.new()
	root.add_child(runner)
	field.units = {"snow_runner": runner}
	var step := Field.Iso.grid_to_world(Vector2i(1, 0), 1)
	runner.position = step - Vector3.RIGHT * 0.2
	field.advance(0.05)
	runner.position = step
	field.advance(0.05)
	check(field.steps._tracks.size() == 1 and field.steps._clippings[0].kind == &"snow", "积雪草地踩出脚印和雪粉")
	runner.free()
	field.set_weather("rain")
	field.advance(1.0)
	check(field.snow_cover == 0.75 and field.wetness == 0.0, "厚雪先融化再积水")
	field.advance(3.0)
	check(field.snow_cover == 0.0 and field.wetness > 0.0 and field.steps._tracks.is_empty(), "雨中雪融足迹消退")
	field.set_weather("snow")
	field.advance(15.0)
	field.set_weather("clear")
	field.advance(6.0)
	check(field.snow_cover == 0.5 and field.intensity == 0.0 and not field.layers.has("Weather"), "放晴后积雪逐步消融")
	field.advance(6.0)
	check(field.snow_cover == 0.0 and grass.get_shader_parameter("snow_cover") == 0.0, "消融完成恢复原地表")


func _check_weather_audio(renderer: Node) -> void:
	var field: Field = renderer.atmosphere
	check(field.weather_audio == null, "独立地图不播放环境声")
	field.enable_weather_audio()
	var sound := field.weather_audio
	check(sound.get_child_count() == 0, "晴天不加载天气音效")
	field.set_weather("rain")
	field.advance(0.4)
	var quiet := sound.rain.volume_linear
	field.advance(4.1)
	check(sound.rain.playing and sound.rain.stream.loop and sound.rain.volume_linear > quiet, "雨势增强时循环声变响")
	check(field.climate.flash.y > 0.8 and not sound.thunder.playing, "先闪电、后雷声")
	var phase: Vector3 = field.layers.Glints.material_override.get_shader_parameter("flow")
	renderer.rebuild_all()
	check(is_equal_approx(field.layers.Puddles.material_override.get_shader_parameter("flash"), field.climate.flash.y), "重建保留水中闪光")
	var surface: ShaderMaterial = field.layers.Glints.material_override
	check(surface.get_shader_parameter("flow") == phase and is_equal_approx(surface.get_shader_parameter("flash"), field.climate.flash.y),
		"地形重建保留河面波纹相位和闪电反光")
	field.set_weather("snow")
	check(field.climate.flash == Vector2.ZERO and field.weather_material.get_shader_parameter("lightning") == Vector2.ZERO, "切雪立即撤销闪光")
	check(surface.get_shader_parameter("flash") == 0.0, "切雪撤销河面闪光")
	field.advance(0.1)
	check(sound.rain.playing and sound.winter.playing and sound.winter.stream.loop, "雨雪交叉淡化")
	field.advance(1.9)
	check(not sound.rain.playing and not sound.thunder.playing, "转雪取消待播雷声")
	field.set_weather("rain")
	field.advance(4.5)
	field.set_weather("rain")
	field.advance(0.7)
	check(field.climate.flash == Vector2.ZERO and not sound.thunder.playing, "闪光已退，雷声尚在传播")
	field.advance(0.5)
	check(sound.thunder.playing and not sound.thunder.stream.loop, "同天气重设不打断延迟雷声")
	check(sound.get_child_count() == 3 and sound.rain.bus == &"Effects" and sound.winter.bus == &"Effects"
		and sound.thunder.bus == &"Effects", "三路声音复用播放器且遵循音效设置")
	field.set_weather("clear")
	field.advance(2.0)
	check(not sound.active and not sound.thunder.playing and not sound.rain.playing and not sound.winter.playing, "放晴后停播")


func _check_fog(renderer: Node, camera: Camera3D) -> void:
	var field: Field = renderer.atmosphere
	var sky := Environment.new()
	field.use_sky(sky)
	field.set_night(0.0)
	field.update_haze(camera)
	var clear_density := sky.fog_density
	var clear_end := sky.fog_depth_end
	var overlay := field.weather_material
	check(overlay.shader.get_shader_uniform_list().any(func(u): return u.name == "fog_view"), "天气着色器包含雾层视角")
	field.set_weather("rain")
	field.advance(4.5)
	var rain_material: ShaderMaterial = field.layers.Weather.material_override
	field.set_weather("fog")
	check(field.layers.has("Weather") and field.climate.flash == Vector2.ZERO, "转雾立即撤销闪电，保留淡出中的雨滴")
	field.advance(Field.Weather.FADE_SECONDS)
	check(not field.layers.has("Weather") and field._drop_indices.is_empty() and not field.materials.has(rain_material),
		"转雾完成后释放降水批次")
	field.update_haze(camera)
	check(field.weather == "fog" and sky.fog_density > clear_density
		and sky.fog_depth_begin > camera.presentation_distance and sky.fog_depth_end < clear_end, "迷雾加深远景，保留焦点")
	check(field._view._weather_overlay.visible and overlay.get_shader_parameter("fog_amount") == 1.0 and overlay.get_shader_parameter("rain_amount") == 0.0
		and overlay.get_shader_parameter("cloud_map") == field.valley.get_shader_parameter("cloud_map"), "迷雾复用云图并清除雨幕")
	var day_color: Color = overlay.get_shader_parameter("fog_color")
	var view: Vector4 = overlay.get_shader_parameter("fog_view")
	field.set_night(1.0)
	field.advance(6.0)
	field.update_haze(camera)
	check(overlay.get_shader_parameter("fog_color") == sky.fog_light_color and sky.fog_light_color != day_color
		and overlay.get_shader_parameter("fog_view") != view, "夜雾随昼夜变色并继续随风移动")
	check(field.intensity == 0.0 and field.climate.fall_time == Vector2.ZERO and field.wetness == 0.0
		and not field.weather_audio.active, "雾中积水退干，不再推进降水和雷雨声")
	field.set_weather("snow")
	field.advance(2.0)
	var cover := field.snow_cover
	check(overlay.get_shader_parameter("fog_amount") == 0.0 and field.layers.has("Weather"), "雾转雪恢复降水")
	field.set_weather("fog")
	renderer.rebuild_all()
	field.advance(Field.Weather.FADE_SECONDS)
	check(field.snow_cover < cover and overlay.get_shader_parameter("snow_amount") == 0.0
		and not field.layers.has("Weather") and not field.layers.Dust.visible, "重建后保持雾天，残雪继续消融")
	field.set_weather("clear")
	field.set_night(0.0)
	field.advance(Field.Weather.FADE_SECONDS)
	field.update_haze(camera)
	check(not field._view._weather_overlay.visible and overlay.get_shader_parameter("fog_amount") == 0.0 and sky.fog_density == clear_density
		and sky.fog_depth_end == clear_end and field.layers.Dust.visible, "放晴恢复原雾距和微尘")


func _check_sandstorm(renderer: Node, camera: Camera3D) -> void:
	var field: Field = renderer.atmosphere
	var overlay := field.weather_material
	var clear_color := field.sky.fog_light_color
	var clear_density := field.sky.fog_density
	field.set_weather("rain")
	field.advance(4.5)
	field.set_weather("sandstorm")
	field.advance(6.0)
	field.update_haze(camera)
	check(field.weather == "sandstorm" and field.layers.has("Sandstorm") and not field.layers.has("Weather")
		and field._drop_indices.is_empty() and field.climate.flash == Vector2.ZERO, "雨转沙尘暴只保留飞沙批次")
	check(field.wetness == 0.0 and field.snow_cover == 0.0 and not field.weather_audio.active
		and field.climate.fall_time == Vector2.ZERO, "沙尘暴中地面退干，停止降水与雷雨声")
	var sand: MultiMeshInstance3D = field.layers.Sandstorm
	var material := sand.material_override as ShaderMaterial
	check(sand.visible and sand.multimesh.instance_count == field.drops.size()
		and material.shader.get_shader_uniform_list().any(func(u): return u.name == "wind"), "普通地形也有随风飞沙")
	check(overlay.shader.get_shader_uniform_list().any(func(u): return u.name == "sand_amount")
		and overlay.get_shader_parameter("sand_amount") == 1.0 and overlay.get_shader_parameter("fog_amount") == 0.0
		and field.sky.fog_density > clear_density and field.sky.fog_light_color.r > field.sky.fog_light_color.b
		and field.sky.fog_depth_begin > camera.presentation_distance, "暖色沙墙在焦点后方加深")
	var view: Vector2 = overlay.get_shader_parameter("sand_origin")
	field.set_weather("sandstorm")
	field.set_night(1.0)
	field.advance(0.5)
	field.update_haze(camera)
	check(field.layers.Sandstorm == sand and material.get_shader_parameter("night") == 1.0
		and overlay.get_shader_parameter("sand_color").is_equal_approx(field.sky.fog_light_color), "重复切换复用批次，夜间沙尘同步变暗")
	check(field.strength > 1.7 and material.get_shader_parameter("wind") == field.wind
		and overlay.get_shader_parameter("sand_wind") == field.wind and overlay.get_shader_parameter("sand_origin") != view,
		"沙墙与飞沙共用阵风，入夜后继续移动")
	field.set_reduced_effects(true)
	check(not sand.visible and field._view._weather_overlay.visible, "低画质保留沙墙，隐藏细沙")
	field.set_reduced_effects(false)
	field.set_night(0.0)
	field.set_weather("fog")
	field.advance(1.0)
	check(overlay.get_shader_parameter("fog_amount") == 0.5 and overlay.get_shader_parameter("sand_amount") == 0.5
		and material.get_shader_parameter("sand_amount") == 0.5 and field.layers.Sandstorm == sand, "沙墙与飞沙同步淡出，同时起雾")
	field.advance(1.0)
	check(not is_instance_valid(sand) and not field.materials.has(material) and overlay.get_shader_parameter("sand_amount") == 0.0
		and overlay.get_shader_parameter("fog_amount") == 1.0 and field.sky.fog_light_color == clear_color, "转雾回收飞沙并恢复冷色")
	field.set_weather("sandstorm")
	renderer.rebuild_all()
	check(field.layers.has("Sandstorm") and not field.layers.Dust.visible, "重建地形保留飞沙")
	field.advance(Field.Weather.FADE_SECONDS)
	field.set_weather("clear")
	field.advance(Field.Weather.FADE_SECONDS)
	check(not field.layers.has("Sandstorm") and field.strength == 1.0 and field.sky.fog_density == clear_density
		and field.sky.fog_light_color == clear_color and not field._view._weather_overlay.visible, "放晴恢复风力与远景")


func _check_weather_levels(renderer: Node, camera: Camera3D) -> void:
	var field: Field = renderer.atmosphere
	var overlay := field.weather_material
	for mode in ["fog", "sandstorm"]:
		var param := "fog_amount" if mode == "fog" else "sand_amount"
		field.set_weather(mode)
		check(field.weather_level == 3 and overlay.get_shader_parameter(param) == 0.0, mode + " 默认三级，从晴天开始")
		field.advance(1.0)
		check(field.layers.Dust.visible and field.layers.Dust.material_override.get_shader_parameter("clear_amount") == 0.5,
			mode + " 起雾、扬沙时微尘逐渐淡出")
		field.set_weather("clear")
		check(overlay.get_shader_parameter(param) == 0.5 and field._view._weather_overlay.visible, mode + " 中途放晴不跳变")
		field.advance(1.0)
		check(overlay.get_shader_parameter(param) == 0.25, mode + " 从当前浓度消散")
		field.set_weather(mode, 5)
		field.advance(0.5)
		var partial: float = overlay.get_shader_parameter(param)
		renderer.rebuild_all()
		field.set_weather(mode, 5)
		check(field.weather_level == 5 and partial > 0.25 and overlay.get_shader_parameter(param) == partial, mode + " 重建与重复设置保留进度")
		field.advance(1.5)
		var peak: float = overlay.get_shader_parameter(param)
		check(is_equal_approx(peak, 1.4), mode + " 反向切换仍在两秒内完成")
		var previous := 0.0
		var density := 0.0
		var strength := 1.0
		for level in range(1, 6):
			field.set_weather(mode, level)
			field.advance(1.0)
			var middle: float = overlay.get_shader_parameter(param)
			field.advance(1.0)
			field.update_haze(camera)
			var amount: float = overlay.get_shader_parameter(param)
			check(field.weather_level == level and amount > previous and field.sky.fog_density > density
				and field.sky.fog_depth_begin > camera.presentation_distance
				and is_equal_approx(middle, (amount + (peak if level == 1 else previous)) * 0.5), "%s %d 级浓度与雾距" % [mode, level])
			if mode == "sandstorm":
				check(field.strength > strength and field.layers.Sandstorm.material_override.get_shader_parameter(param) == amount, "飞沙随等级增多，风力增强")
			else:
				check(field.strength < strength, "随雾量增加风速下降")
			previous = amount
			density = field.sky.fog_density
			strength = field.strength
		field.set_weather("clear")
		field.advance(2.0)
		check(field.climate.haze == Vector2.ZERO and not field._view._weather_overlay.visible
			and not field.layers.has("Sandstorm"), mode + " 消散结束无残留")


func _check_precipitation_levels(renderer: Node) -> void:
	var field: Field = renderer.atmosphere
	var overlay := field.weather_material
	var clear_density := field.sky.fog_density
	for mode in ["rain", "snow"]:
		var player := field.weather_audio.rain if mode == "rain" else field.weather_audio.winter
		var param := "rain_amount" if mode == "rain" else "snow_amount"
		for level: int in [1, 2, 3, 4, 5, 1]:
			var before := field.intensity
			var rising := level > field.weather_level or field.weather == "clear"
			field.set_weather(mode, level)
			check(field.intensity == before and field.weather_level == level, "%s 调至 %d 级不跳变" % [mode, level])
			var batch: MultiMeshInstance3D = field.layers.Weather
			var previous := before
			for tick in 8:
				field.advance(0.25)
				check(field.intensity > previous if rising else field.intensity < previous, "%s 调级中不受阵雨起伏干扰" % mode)
				previous = field.intensity
			check(field.layers.Weather == batch and batch.material_override.get_shader_parameter("intensity") == previous
				and overlay.get_shader_parameter(param) == previous and player.playing, mode + " 复用粒子，远景和降水量同步")
		field.set_weather(mode, 5)
		field.advance(1.0)
		var middle := field.intensity
		var gain := player.volume_linear
		field.set_weather("clear")
		check(field.intensity == middle and field.layers.has("Weather"), mode + " 增强中途停止保留降水")
		field.advance(1.0)
		check(is_equal_approx(field.intensity, middle * 0.5) and player.volume_linear > 0.0 and player.volume_linear < gain
			and field._view._weather_overlay.visible and field.sky.fog_density > clear_density, mode + " 停止时画面和声音逐渐减弱")
		var phase := field.climate.fall_time
		renderer.rebuild_all()
		field.set_weather("clear")
		check(field.layers.Weather.material_override.get_shader_parameter("fall_time") == phase,
			mode + " 淡出中重建保留粒子和相位")
		field.advance(1.0)
		check(field.intensity == 0.0 and overlay.get_shader_parameter(param) == 0.0 and not field._view._weather_overlay.visible
			and not field.layers.has("Weather") and field._drop_indices.is_empty() and not player.playing
			and field.sky.fog_density == clear_density and field.strength == 1.0, mode + " 两秒后降水完全停止")
	field.set_weather("rain", 5)
	field.advance(2.0)
	var drops: MultiMeshInstance3D = field.layers.Weather
	var rain := field.intensity
	field.set_weather("snow", 5)
	field.advance(1.0)
	check(field.layers.Weather == drops and drops.material_override.get_shader_parameter("snow_fraction") == 0.5
		and is_equal_approx(field.climate.rain, rain * 0.5) and is_equal_approx(field.climate.snow, rain * 0.5)
		and field.layers.Puddles.material_override.get_shader_parameter("intensity") == field.climate.rain,
		"雨转雪共用批次，雨雪同时出现，水面只响应雨滴")
	field.set_weather("rain", 1)
	field.advance(2.0)
	check(field.climate.snow == 0.0 and field.climate.rain > 0.0 and field.layers.Weather == drops, "雨雪交替中反向切回小雨")
	field.set_weather("clear")
	field.advance(12.0)


func _check_river_course() -> void:
	var points: Array[Vector3] = []
	var banks := PackedByteArray([11, 10, 6, 5, 13, 15])
	var styles := PackedColorArray()
	for cell in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(2, 1), Vector2i(2, 2), Vector2i(0, 2)]:
		points.append(Field.Iso.grid_to_world(cell))
		styles.append(Color(0, 1, 1, 0.56))
	var size := Vector2i(3, 3)
	var bend := Water.RiverCourse.bake(size, points, banks, styles)
	check(bend.get_pixel(1, 0).r > 0.5 and bend.get_pixel(2, 1).g > 0.5, "平水河道顺弯转向")
	var corner := bend.get_pixel(2, 0)
	check(corner.r > 0.3 and corner.g > 0.3, "弯角保留两个方向的流动")
	var pool := bend.get_pixel(0, 2)
	check(pool.r == 0 and pool.g == 0 and pool.a == 1 and bend.get_pixel(1, 1).a == 0, "孤立水格不造急流，陆地不参与混色")
	points.reverse()
	banks.reverse()
	check(bend.get_data() == Water.RiverCourse.bake(size, points, banks, styles).get_data(), "单格重建改变实例顺序仍保持流向")
	points[1].y = Field.Iso.LEVEL_HEIGHT
	points[2].y = Field.Iso.LEVEL_HEIGHT
	var drop := Water.RiverCourse.bake(size, points, banks, styles)
	check(drop.get_pixel(2, 1).g < 0 and drop.get_pixel(1, 0).r < 0, "水位落差优先于平水段默认流向")
	points.clear()
	banks.clear()
	styles.clear()
	for y in 3:
		for x in 8:
			points.append(Field.Iso.grid_to_world(Vector2i(x, y)))
			banks.append([2, 0, 8][y])
			styles.append(Color(0, 1, 1, 0.56))
	var wide := Water.RiverCourse.bake(Vector2i(8, 3), points, banks, styles)
	var center := wide.get_pixel(4, 1)
	check(center.r > 0.5 and center.g == 0 and center.b > wide.get_pixel(4, 0).b, "宽河河心顺岸流动，深于两侧")


func _check_falls(renderer: Node) -> void:
	var field: Field = renderer.atmosphere
	check(not field.layers.has("Falls"), "平水不创建瀑布批次")
	var layout := preload("res://scripts/core/block_layout.gd").create(3, 3)
	var rows := []
	for y in 3:
		rows.append([&"water", &"water", &"plain"])
		for x in 3:
			layout.cells[y * 3 + x].z = [4, 1, 0][y]
	renderer.set_block_layout(layout)
	renderer.setup(GridSystem.new(3, 3, rows))
	var layer: MultiMeshInstance3D = field.layers.Falls
	check(layer.multimesh.instance_count == 4 and layer.multimesh.mesh.get_surface_count() == 1,
		"两级两格宽水帘只绘制四条共边，陆地和同高水面不生瀑布")
	check(layer.material_override.render_priority > field.layers.Glints.material_override.render_priority,
		"下游白沫绘制在波光上方")
	var water: Array[Vector3] = []
	for cell in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1)]:
		water.append(Field.Iso.grid_to_world(cell, 4 if cell.y == 0 else 1))
	var edges: Array[Vector2i] = [Vector2i(0, 1), Vector2i(2, 3)]
	check(Water.RiverFalls.joins(water, edges) == [Vector2(0, 1), Vector2(1, 0)], "并排瀑布只在外沿收口")
	water[3].y -= Field.Iso.LEVEL_HEIGHT
	check(Water.RiverFalls.joins(water, edges) == [Vector2.ZERO, Vector2.ZERO], "不同落点各自接入低处水面")
	for side: Vector2i in Water.RiverCourse.SIDES:
		var high := Field.Iso.grid_to_world(Vector2i.ONE, 3.5)
		var low := Field.Iso.grid_to_world(Vector2i.ONE + side, -0.5)
		var edge := Water.RiverFalls.transform_for(high, low)
		var half := Vector3(side.x, 0, side.y) * Field.Iso.GRID_STEP * 0.5
		check(edge.origin.is_equal_approx(high + half) and (edge * Vector3.DOWN).is_equal_approx(low - half),
			"四向水帘精确对齐上下水位")
	field.set_night(1.0)
	field.climate.set_flash(Vector2(0.1, 0.6))
	check(layer.visible and layer.material_override.get_shader_parameter("night") == 1.0
		and is_equal_approx(layer.material_override.get_shader_parameter("flash"), 0.6), "夜间瀑布保留并响应闪电")
	renderer.set_block_layout({})
	renderer.rebuild_all()
	check(not field.layers.has("Falls"), "抹平地形后回收瀑布")


func _check_edge_blend(renderer: Node) -> void:
	var settings := root.get_node("Settings")
	var saved: bool = settings.tile_edge_blend
	settings.tile_edge_blend = false
	var field: Field = renderer.atmosphere
	var terrain: Node = renderer._terrain_3d
	renderer.setup(GridSystem.new(5, 1, [[&"plain", &"sand", &"snow", &"water", &"mountain"]]))
	var grass := field.ground(renderer._surface_texture(&"grass", &"top"))
	var chunk: Node = terrain.get_child(0)
	check(grass.shader.get_shader_uniform_list().any(func(u): return u.name == "blend_edges"), "地表着色器包含融边开关")
	check(field.edge_blend == null and not grass.get_shader_parameter("blend_edges"), "关闭时不生成融边图集")
	settings.tile_edge_blend = true
	var lookup: Texture2D = grass.get_shader_parameter("blend_cells")
	check(grass.get_shader_parameter("blend_edges") and terrain.get_child(0) == chunk, "开启方块融边即时生效且不重建地形")
	var cells := lookup.get_image()
	check(cells.get_pixel(0, 0).a == 3 and cells.get_pixel(1, 0).a == 1 and cells.get_pixel(2, 0).a == 2,
		"跨分块的草、沙、雪保留各自着色")
	check(cells.get_pixel(1, 0).b == cells.get_pixel(2, 0).b and cells.get_pixel(3, 0).b == 0.0
		and cells.get_pixel(4, 0).b > cells.get_pixel(2, 0).b, "同高顶面可混合，保留水岸和高差")
	var source := Image.create(16, 16, false, Image.FORMAT_RGB8)
	source.fill(Color.ORANGE)
	renderer.set_custom_assets([{"x": 2, "y": 0, "layer": "tile", "visual": {"texture": ImageTexture.create_from_image(source)}}])
	renderer.refresh_cell(2, 0, false)
	# headless 的 ImageTexture.update 不更新读回副本，增量更新检查上传源图和材质绑定。
	var tile := field.edge_blend.cells.get_pixel(2, 0)
	var atlas: Image = field.edge_blend._tiles
	check(tile.a == -1.0 and atlas.get_pixel(int(tile.r), int(tile.g)).r > 0.95, "同高替换后融边使用自定义顶面")
	check(grass.get_shader_parameter("blend_cells") == lookup
		and grass.get_shader_parameter("blend_tiles") == field.edge_blend.tile_texture, "增量更新复用材质绑定")
	terrain.set_column_hidden(Vector2i(2, 0), true)
	terrain.flush()
	check(field.edge_blend.cells.get_pixel(2, 0).b == 0.0, "临时隐藏的柱子不参与融边")
	renderer.setup(GridSystem.new(3, 1, [[&"sand", &"plain", &"plain"]]))
	var resized: Image = grass.get_shader_parameter("blend_cells").get_image()
	check(resized.get_width() == 3 and resized.get_pixel(2, 0).a == -1.0, "换图后按新尺寸和当前偏好绑定融边")
	renderer.set_custom_assets([])
	_check_rounded_banks(renderer)
	settings.tile_edge_blend = false
	check(field.edge_blend == null and grass.get_shader_parameter("blend_tiles") == null, "关闭融边释放绑定")
	check(not grass.get_shader_parameter("round_corners") and not field._shared.Cliffs.get_shader_parameter("round_corners")
		and not field.layers.Glints.material_override.get_shader_parameter("round_corners"), "关闭后岸线、地面和岩壁同时恢复方角")
	settings.tile_edge_blend = saved


func _check_rounded_banks(renderer: Node) -> void:
	renderer.setup(GridSystem.new(4, 3, [
		[&"plain", &"plain", &"plain", &"plain"],
		[&"plain", &"plain", &"water", &"plain"],
		[&"plain", &"water", &"water", &"plain"],
	]))
	var field: Field = renderer.atmosphere
	var terrain: Node = renderer._terrain_3d
	var corners := field.edge_blend.corners
	check(corners.get_size() == Vector2i(5, 4) and corners.get_pixel(0, 0).r == 1.0
		and corners.get_pixel(4, 0).r == -1.0 and corners.get_pixel(4, 3).g == -1.0
		and corners.get_pixel(0, 3).g == -1.0, "地图四个外角向内收拢")
	check(corners.get_pixel(2, 1).r == 1.0 and corners.get_pixel(2, 2).r == -1.0
		and corners.get_pixel(3, 2).r == 0.0 and corners.get_pixel(1, 1).r == 0.0, "跨分块河湾凹凸互补，直岸和内部不弯曲")
	check(corners.get_pixel(1, 3).r == -1.0 and corners.get_pixel(3, 3).r == 1.0
		and corners.get_pixel(2, 3).r == 0.0, "河口两岸朝各自陆地收拢，河心保持平直")
	for material: ShaderMaterial in [field._shared.Cliffs, field._shared.Puddles, field.layers.Glints.material_override,
			field.water._bases.values()[0], field.ground(renderer._surface_texture(&"grass", &"top"))]:
		check(material.get_shader_parameter("round_corners") and material.get_shader_parameter("corner_map")
			== field.edge_blend.corner_texture, "岸边各层共用同一份圆角位置")
	var pos := Vector2i(1, 1)
	var blocks: Array = terrain._cells[pos].blocks.duplicate(true)
	blocks.back().stair = {"axis": Vector2i.RIGHT, "up": true, "down": false}
	terrain.set_cell(pos, blocks, 2.0)
	terrain.flush()
	check(corners.get_pixel(2, 2).r == 0.0, "同高度换成楼梯后转角恢复平直")
	renderer.refresh_cell(1, 1, false)
	check(corners.get_pixel(2, 2).r == -1.0, "移除楼梯后恢复圆角")


func _check_water_tiles(renderer: Node) -> void:
	renderer.set_torch_blocks([])
	var adapter := preload("res://scripts/assets/user_asset_visual_adapter.gd").new()
	var source := Image.create(16, 16, false, Image.FORMAT_RGB8)
	source.fill(Color.GREEN)
	var params := {"speed": 0.5, "amplitude": 1.25, "opacity": 0.7}
	var green := adapter.build_visual({"id": "pond", "kind": "terrain", "render": {"water": params}}, source)
	source.fill(Color.ORANGE)
	var amber := adapter.build_visual({"id": "ford", "kind": "terrain"}, source)
	renderer.set_custom_assets([
		{"x": 1, "y": 0, "layer": "tile", "visual": green},
		{"x": 2, "y": 0, "layer": "tile", "visual": green},
		{"x": 4, "y": 0, "layer": "tile", "visual": amber},
	])
	renderer.setup(GridSystem.new(6, 1, [[&"plain", &"water", &"water", &"water", &"water", &"plain"]]))
	var layer: MultiMeshInstance3D = renderer.atmosphere.layers.Glints
	check(layer.multimesh.instance_count == 4 and layer.multimesh.use_colors, "不同水面共用一批，独立记录岸线")
	var course: Image = layer.material_override.get_shader_parameter("river_course").get_image()
	check(course.get_pixel(2, 0).b > course.get_pixel(1, 0).b, "河心比岸边深")
	check(course.get_pixel(2, 0).a == 2 and course.get_pixel(3, 0).a == 1 and course.get_pixel(4, 0).a == 3,
		"图集序号区分自定义、默认和陆地")
	var settings: Image = layer.material_override.get_shader_parameter("water_settings").get_image()
	check(settings.get_pixel(0, 0).a == 0 and settings.get_pixel(1, 0).r == 0.5 and settings.get_pixel(3, 0).r == 1.0,
		"流速插值排除岸边陆地")
	var tiles := Water.WaterTiles.new()
	var shores := []
	for x in range(1, 5):
		var surface: Dictionary = renderer.cell_blocks_snapshot(Vector2i(x, 0)).back()
		shores.append(surface.shore_edges)
		tiles.add(surface)
	check(shores == [1, 0, 0, 4], "默认和自定义水格只在临陆方向生成岸浪")
	check(tiles.styles[0].is_equal_approx(Color(1, 0.5, 1.25, 0.7)) and tiles.styles[0] == tiles.styles[1],
		"同素材复用顶面和水面参数")
	check(tiles.styles[2].is_equal_approx(Color(0, 1, 1, 0.56)) and tiles.styles[3].is_equal_approx(Color(2, 1, 1, 0.78)),
		"无配置素材与内建水格分别回退")
	var atlas: Image = layer.material_override.get_shader_parameter("water_tiles").get_image()
	var size := Water.WaterTiles.SIZE
	check(atlas.get_size() == Vector2i.ONE * size * 2 and atlas.get_pixel(0, 0).g > 0.95
		and atlas.get_pixel(size, 0).r > 0.95, "相邻顶面颜色独立")
	tiles.add({"water_top": source,
		"water": {"speed": -3, "amplitude": "bad", "opacity": 2}})
	check(tiles.styles[4] == Color(3, 0, 1, 1), "非法参数限幅或回退")
	renderer.set_custom_assets([])
	renderer.rebuild_all()
	check(renderer.atmosphere.layers.Glints.material_override.get_shader_parameter("water_tiles") == null,
		"移除覆盖后不再分配水面图集")
	check(renderer.atmosphere.layers.Glints.material_override.get_shader_parameter("water_settings") == null,
		"单一水面不分配混合参数图")


func _check_reflections(renderer: Node) -> void:
	var field: Field = renderer.atmosphere
	var water: ShaderMaterial = field.layers.Glints.material_override
	var atlas: Texture2D = water.get_shader_parameter("bank_atlas")
	var lookup: Texture2D = water.get_shader_parameter("bank_sources")
	var data: Image = field.water.surfaces[Vector2i.ZERO].reflections._sources
	check(lookup.get_width() == field.water.surfaces[Vector2i.ZERO].reflections.STRIDE and lookup.get_height() == 1, "只为水格分配倒影数据")
	check(data.get_pixel(2, 0).a > 0.0 and data.get_pixel(3, 0).r > 0.0, "近岸树木记录图集序号和显示尺寸")
	renderer.set_torch_blocks([{"x": 1, "y": 0, "light_color": Color(0.9, 0.4, 0.15), "light_energy": 1.2}])
	check(data.get_pixel(1, 0).is_equal_approx(Color(0.9, 0.4, 0.15, 1.2)), "火光倒影取自场景灯色和能量")
	renderer.set_torch_blocks([])
	check(data.get_pixel(0, 0).a == 0.0 and data.get_pixel(2, 0).a > 0.0, "移除火把清空火光并保留树影")
	check(water.get_shader_parameter("bank_atlas") == atlas and water.get_shader_parameter("bank_sources") == lookup,
		"火把增删不重建岸边图集和查找纹理")


func _check_roof(renderer: Node) -> void:
	var field: Field = renderer.atmosphere
	var terrain: Node = renderer._terrain_3d
	var tower := Vector2i(3, 3)
	var entry: Dictionary = terrain.get_prop_block_occlusion_data(tower)[0]
	var roof: ShaderMaterial = entry.multimesh.mesh.material
	check(field.climate.drips.has(tower) and field.climate.drips[tower].a > 0.0, "瞭望塔两侧屋檐提供滴水源")
	check(field.climate.drips.values().any(func(source: Color) -> bool: return source.a < 0.0), "树冠提供独立叶尖滴水源")
	check(field.weather_audio != null and field.roofs.size() == 1, "主战场接入天气声音和建筑材质")
	check(not roof.get_shader_parameter("lit") and roof.get_shader_parameter("facade") is Texture2D, "瞭望塔直接使用四向立面")
	field.set_weather("snow")
	field.advance(15.0)
	check(field.climate.shelter.has(tower + Vector2i.RIGHT), "常风向下塔后形成背风积雪区")
	var lee := Field.Iso.grid_to_world(tower + Vector2i.RIGHT)
	var edge := lee + Vector3.RIGHT * Field.Iso.GRID_STEP * 0.5
	check(Field.PuddleMap.snow_line(lee, true) < Field.PuddleMap.snow_line(lee)
		and is_equal_approx(Field.PuddleMap.snow_line(edge, true), Field.PuddleMap.snow_line(edge)),
		"背风格更早积雪，格边雪线连续")
	terrain.set_prop_fade_hold(tower, 0.45)
	var proxy: Sprite3D = terrain._prop_fades[tower].sprites[0]
	check(roof.get_shader_parameter("snow_cover") == 1.0 and proxy.material_override.get_shader_parameter("snow_cover") == 1.0,
		"瞭望塔遮挡淡化时保留积雪")
	var depth: Vector3 = roof.get_shader_parameter("depth_offset")
	# 贴图允许横向偏心，沿视线的水平分量才是应扣除的深度偏移。
	var offset: Vector3 = entry.center - depth - entry.anchor
	check(depth.length() > 0.0 and absf(offset.x * depth.x + offset.z * depth.z) < 0.00001
		and proxy.material_override.get_shader_parameter("depth_offset") == depth,
		"塔楼与淡化代理扣除相同的避穿插偏移，投影立面经过地基中心")
	terrain.clear_prop_fade_hold(tower)
	terrain.advance_prop_fades(1.0)
	field.set_weather("clear")
	field.advance(12.0)
	check(roof.get_shader_parameter("snow_cover") == 0.0 and field.valley.get_shader_parameter("snow_cover") == 0.0,
		"远景和屋顶同步融雪")


func _near_edge(field: Field) -> PackedFloat32Array:
	return field.focus_material.get_shader_parameter("near_edge")


func _check_foreground(field: Field, camera: Camera3D) -> void:
	var original: float = camera.get("zoom")
	camera.set("zoom", 0.5)
	field.update_haze(camera)
	var wide: float = field.focus_material.get_shader_parameter("near_lod")
	var start := _near_edge(field)[0]
	camera.set("zoom", 4.0)
	field.update_haze(camera)
	var edge := _near_edge(field)[0]
	check(_near_edge(field).size() == 64 and edge < start and edge >= 0.64
		and field.focus_material.get_shader_parameter("near_lod") > wide, "放大时前景加深，画面中心仍清晰")
	var unit := Node3D.new()
	root.add_child(unit)
	unit.position = camera.get("focus_position") - camera.global_basis.y * camera.size * 0.36
	field.units = {"near": unit}
	field.advance(0.0)
	field.update_haze(camera)
	check(_near_edge(field)[32] > 0.86 and _near_edge(field)[0] == edge, "前景角色脚下保持清晰，两侧继续虚化")
	unit.position = camera.get("focus_position")
	field.advance(0.0)
	field.update_haze(camera)
	check(_near_edge(field)[32] == edge, "角色离开后恢复虚化")
	unit.free()
	field.units.clear()
	var cursor := Node2D.new()
	root.add_child(cursor)
	field.focus_cursor = cursor
	cursor.position = camera.get_viewport().get_visible_rect().size * Vector2(0.5, 0.88)
	field.update_haze(camera)
	check(_near_edge(field)[32] > 0.88, "光标选中的前景格保持清晰")
	cursor.visible = false
	field.update_haze(camera)
	check(_near_edge(field)[32] == edge, "隐藏光标后不残留清晰带")
	cursor.free()
	camera.set("zoom", original)
	field.update_haze(camera)


func _check_portrait_cloud(battle: Node) -> void:
	var field: Field = battle.renderer.atmosphere
	var air := field.air
	var actor: UnitSprite3D = battle._unit_sprites.values()[0]
	var pos := actor.portrait.global_position
	var start := air.travel
	var hp_color := actor._hp_bar.modulate
	var shade := 0.0
	var sunlit := 1.0
	var dark := Color.WHITE
	var bright := Color.BLACK
	for i in 32:
		air.travel = start + air.ACROSS * (i * 0.5)
		field.advance(0.0)
		var sample := air.portrait_shade(pos)
		if sample > shade:
			shade = sample
			dark = actor._portrait_tint(0.5)
		if sample < sunlit:
			sunlit = sample
			bright = actor._portrait_tint(0.5)
		var repeat := pos - Vector3(air.ACROSS.x, 0.0, air.ACROSS.y) * 16.0
		check(absf(air.portrait_shade(repeat) - sample) < 0.0001, "立绘跨云图边界连续")
	check(shade > 0.8 and sunlit < 0.1 and dark.r < bright.r and dark.r >= bright.r * 0.83
		and dark.b > dark.r and dark.a == 0.5, "云影保留立绘透明度和亮度下限")
	var hp := int(actor.unit.hp)
	var max_hp := EquipmentData.capacity_hp(actor.unit)
	actor.unit.hp = floori(max_hp / 4.0)
	actor._refresh_hp_bar()
	actor._process(0.0)
	var normal := actor.portrait.modulate
	actor._process(0.8)
	var red := actor.portrait.modulate
	check(red.g < normal.g * 0.35 and red.b < normal.b * 0.35 and red.r == normal.r
		and red.a == normal.a and actor._hp_bar.modulate == hp_color, "低血量半周期泛红，保留透明度和血条颜色")
	actor._process(0.8)
	check(actor.portrait.modulate.is_equal_approx(normal), "低血量呼吸一周期恢复原色")
	actor._process(0.8)
	actor.set_attack_preview(true)
	actor._process(0.0)
	check(actor.portrait.modulate.r > actor.portrait.modulate.g and actor._hp_bar.modulate == hp_color,
		"云下攻击预览仍为红色，血条不受云影影响")
	check(is_equal_approx(actor.portrait.modulate.g, normal.g * 0.52), "攻击预览优先于低血量呼吸")
	actor.set_attack_preview(false)
	check(actor.portrait.modulate.is_equal_approx(red), "关闭预览恢复低血量呼吸")
	actor.unit.hp = floori(max_hp / 4.0) + 1
	actor._refresh_hp_bar()
	actor._process(0.8)
	check(actor.portrait.modulate.is_equal_approx(normal), "回血超过四分之一后停止泛红")
	actor.unit.hp = hp
	actor._refresh_hp_bar()
	air.travel = start
	field.advance(0.0)


func _check_sunbeams(field: Field) -> void:
	var land := {}
	for x in 12:
		for y in 6:
			land[Vector2i(x, y)] = 0.0
	var sites := Field.Lighting._sun_sites(land)
	check(sites.size() == 2 and sites == Field.Lighting._sun_sites(land), "每个区块一束斜光，重建保持落点")
	for spot in sites.values():
		check(spot.radius == 1.0, "优先将光斑落在内部平地")
	var cell := Vector2i(2, 2)
	land[cell + Vector2i.ONE] = 1.0
	check(Field.Lighting._sun_radius(land, cell) < Field.Iso.GRID_STEP * 0.5, "斜坡处收窄光斑")
	land.erase(cell + Vector2i.ONE)
	check(Field.Lighting._sun_radius(land, cell) < Field.Iso.GRID_STEP * 0.5, "岸边光斑不越界")
	var rays: MultiMesh = field.layers.Rays.multimesh
	check(rays.use_custom_data and rays.mesh.get_surface_count() == 1 and rays.mesh.surface_get_array_len(0) == 8,
		"林间斜光与地面光斑共用一个网格表面")
	var layer := field.layers.Rays as MultiMeshInstance3D
	field.set_weather("snow")
	field.advance(2.0)
	check(not layer.visible, "飘雪关闭日光束")
	field.set_weather("clear")
	field.advance(2.0)
	check(layer.visible and field.layers.Rays.multimesh == rays, "放晴复用斜光落点")


func _check_sky(battle: Node) -> void:
	var field: Field = battle.renderer.atmosphere
	var air := field.air
	var camera: Camera3D = battle.board.camera
	_check_sunbeams(field)
	battle.set_lighting_cycle_progress(0.5)
	field.advance(1.2)
	var cloud_map: Texture2D = field.valley.get_shader_parameter("cloud_map")
	check(cloud_map.get_size() == Vector2(256, 160) and cloud_map.get_image().has_mipmaps(), "云层和柔影复用多级厚度图")
	check(air.light == 1.0 and air.birds.size() == 6 and is_zero_approx(air.motion.z), "正午直射，六只鸟共用航线")
	_check_portrait_cloud(battle)
	var previous := air.travel
	var pose := air.birds.duplicate()
	field.advance(0.16)
	check((air.travel - previous).normalized().is_equal_approx(field.wind.normalized()), "云团顺风平移")
	var changed := false
	var staggered := false
	for i in air.birds.size():
		# 相邻个体可能同时滑翔，整群不应同相或静止。
		changed = changed or air.birds[i].z != pose[i].z
		staggered = staggered or air.birds[i].z != air.birds[0].z
	check(changed and staggered, "鸟群错相振翅")
	battle.set_lighting_cycle_progress(0.39)
	field.advance(0.1)
	check(air.motion.z > 0.0 and air.motion.w > 0.0, "斜射时太阳高度驱动投影偏移")
	var ground: ShaderMaterial = field.grounds.values()[0]
	var receivers := [field.valley, ground, field.layers.Grass.material_override, field.layers.Glints.material_override,
		field.layers.Rays.material_override, field.layers.Dust.material_override]
	receivers.append_array(field.vegetation.canopies.values())
	receivers.append_array(field.roofs.values())
	for material: ShaderMaterial in receivers:
		check(material.get_shader_parameter("cloud_map") == cloud_map
			and material.get_shader_parameter("sky_motion") == air.motion
			and material.get_shader_parameter("flock") == air.flock
			and material.get_shader_parameter("birds") == air.birds, "天空、草地、水面、树冠、建筑和地形共用投影")
	field.update_haze(camera)
	var view: Vector4 = field.valley.get_shader_parameter("sky_view")
	var flock := air.flock
	var motion := air.motion
	camera.rotate_step(1, false)
	field.update_haze(camera)
	check(view != field.valley.get_shader_parameter("sky_view") and ground.get_shader_parameter("sky_motion") == motion
		and ground.get_shader_parameter("flock") == flock, "相机旋转切换天空视角，地面轨迹不漂移")
	camera.rotate_step(-1, false)
	field.update_haze(camera)
	field.set_weather("rain")
	field.advance(4.8)
	check(air.light < 0.3 and not field.layers.Rays.visible, "暴雨时鸟群、鸟影、斜光一同退场")
	field.set_weather("clear")
	battle.set_lighting_cycle_progress(0.0)
	field.advance(1.2)
	check(air.light == 0.0 and ground.get_shader_parameter("flock").w == 0.0, "入夜关闭直射投影")
	var stream: ShaderMaterial = field.layers.Glints.material_override
	var flow: Vector3 = stream.get_shader_parameter("flow")
	field.advance(0.5)
	var after: Vector3 = stream.get_shader_parameter("flow")
	check(is_equal_approx(after.z - flow.z, 0.5) and Vector2(after.x, after.y).is_equal_approx(air.travel),
		"夜间停止日光投影后水流和风纹继续推进")
	for material: ShaderMaterial in receivers:
		check(material.get_shader_parameter("flock").w == 0.0, "夜间无残留投影")
	battle.set_lighting_cycle_progress(0.5)
	field.advance(6.0)
	check(air.light == 1.0 and field.valley.get_shader_parameter("cloud_map") == cloud_map, "放晴后复用云场")
	for material: ShaderMaterial in receivers:
		check(material.get_shader_parameter("sky_motion") == air.motion and material.get_shader_parameter("flock") == air.flock,
			"日出后所有投影跟上当前云层")


func _check_streaming(camera: Camera3D) -> void:
	const Stream = preload("res://scripts/iso/battlefield_stream.gd")
	var map := []
	var layout := preload("res://scripts/core/block_layout.gd").create(224, 224)
	for y in 224:
		var row := []
		row.resize(224)
		row.fill(&"plain")
		if y == 83:
			row.fill(&"water")
			for x in 88:
				layout.cells[y * 224 + x].z = 2
		map.append(row)
	map[84][88] = &"forest"
	var renderer := BattlefieldRenderer.new()
	root.add_child(renderer)
	camera.focus_position = Field.Iso.grid_to_world(Vector2i(84, 83))
	var stream := Stream.new({"width": 224, "height": 224}, UserAssetVisualAdapter.new(), camera)
	renderer.stream = stream
	renderer.set_custom_props([{"x": 88, "y": 84, "texture": "res://tiles/trees/broadleaf_tree.png"}])
	renderer.set_block_layout(layout)
	renderer.enable_environment()
	renderer.setup(GridSystem.new(224, 224, map))
	var field: Field = renderer.atmosphere
	field.set_weather("snow")
	field.advance(1.0)
	var center := Vector2i(10, 10)
	var region: Field.Region = field._regions[center]
	var water: Node = region.layers.Glints
	var weather: Node = region.layers.Weather
	var lookup: Texture2D = water.material_override.get_shader_parameter("bank_sources")
	var mask := field.climate._snow_mask
	check(field.water.surfaces[center].points.size() == 8 and region.layers.Falls.multimesh.instance_count == 1
		and not field._regions[center + Vector2i.RIGHT].layers.has("Falls"), "块边水帘仅在高侧生成一次")
	check(region.layers.Cliffs.multimesh.instance_count == 16, "只在河道两侧生成岩壁")
	check(field.water.surfaces[center].reflections._sources.get_pixel(7 * Water.Reflections.STRIDE + 2, 0).a > 0.0,
		"相邻块树木可投影")
	camera.focus_position = Field.Iso.grid_to_world(Vector2i(100, 83))
	stream.advance(renderer)
	var added: Field.Region = field._regions[Vector2i(12, 10)]
	check(added.layers.Weather.material_override == weather.material_override
		and added.layers.Weather.material_override.get_shader_parameter("fall_time") == field.climate.fall_time,
		"新增区块立即沿用当前雪势和降水相位")
	check(field.climate._snow_mask == mask and field.climate._snow_image.get_pixel(100, 84).r == 1.0, "移动只补新格积雪")
	check(field._regions[center].layers.Glints == water and field._regions[center].layers.Weather == weather
		and water.material_override.get_shader_parameter("bank_sources") == lookup, "保留区块复用水面、降水和倒影")
	renderer.set_custom_props([])
	renderer.refresh_cell(88, 84, false)
	stream.advance(renderer)
	check(region.layers.Glints == water and field.water.surfaces[center].reflections._sources.get_pixel(7 * Water.Reflections.STRIDE + 2, 0).a == 0.0,
		"树木移除只刷新相邻水块倒影")
	camera.focus_position = Field.Iso.grid_to_world(Vector2i(202, 203))
	for i in 16:
		stream.advance(renderer)
	check(not is_instance_valid(weather) and not is_instance_valid(water) and not field._regions.has(center)
		and not field.water.surfaces.has(center)
		and not field._drop_indices.has(Vector2i(84, 84)) and field.climate._snow_image.get_pixel(84, 84).r == 0.0,
		"远离后回收水面、降水、积雪和格索引")
	check(field._regions.size() == stream._loaded.size(), "环境区块跟随地形回收")
	field.set_weather("sandstorm")
	field.advance(1.0)
	var far_region: Field.Region = field._regions[Vector2i(25, 25)]
	var sand: MultiMeshInstance3D = far_region.layers.Sandstorm
	var sand_material := sand.material_override
	camera.focus_position = Field.Iso.grid_to_world(Vector2i(84, 83))
	stream.advance(renderer)
	check(field._regions[center].layers.Sandstorm.material_override == sand_material
		and field._regions[center].layers.Weather.material_override == field._regions[Vector2i(25, 25)].layers.Weather.material_override,
		"过渡中新加载区块同时复用飞沙和残雪材质")
	field.advance(1.0)
	check(not field._regions[center].layers.has("Weather") and field._drop_indices.is_empty(), "沙尘暴下所有区块回收降水索引")
	field.set_weather("snow")
	check(field._regions[center].layers.has("Sandstorm") and field._regions[center].layers.has("Weather"), "雪花出现时保留消散中的飞沙")
	field.advance(2.0)
	check(not is_instance_valid(sand) and not field._regions[center].layers.has("Sandstorm")
		and field._regions[center].layers.has("Weather"), "切回降雪回收所有区块的飞沙")
	renderer.free()


func _run() -> void:
	var fps := root.get_node("FpsDisplay")
	fps._since = Time.get_ticks_usec() - 300000
	fps._process(0.0)
	var label: Label = fps._label
	check(label.anchor_right == 1.0 and label.anchor_top == 0.0 and label.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and label.text.trim_suffix(" FPS").is_valid_int(), "右上角显示实时 FPS 且不拦截鼠标")
	check(Field.choose_landscape({&"sand": 4}, 12, "") == "desert", "沙海阈值")
	check(Field.choose_landscape({&"snow": 6, &"sand": 4}, 12, "") == "alpine", "雪地优先")
	check(Field.choose_landscape({&"wall": 1, &"village": 1}, 10, "") == "town", "城镇地形合计")
	check(Field.choose_landscape({&"sand": 10}, 10, "forest") == "forest", "地图指定远景")
	check(Field.choose_landscape({}, 0, "invalid") == "forest", "空地图回退")
	var field := Field.new()
	root.add_child(field)
	field.advance(0.0)
	var first := field.wind
	field.advance(1.0)
	check(field.wind.length() > first.length() and first.normalized().is_equal_approx(field.direction), "阵风")
	field.strength = 0
	field.advance(0.5)
	check(field.wind.is_zero_approx(), "静风")
	for i in 10:
		field.steps._scatter(Vector3.ZERO, Vector3.RIGHT)
	field.advance(0.0)
	var debris: MultiMesh = field.layers.Clippings.multimesh
	check(debris.visible_instance_count == Field.Steps.MAX_CLIPPINGS, "多人同时经过时草屑不超过批次上限")
	field.advance(0.4)
	check(debris.visible_instance_count == 8, "短抛物线先落地，保留各簇飞得最高的一片")
	field.advance(0.1)
	check(debris.visible_instance_count == 0 and field.steps._clippings.is_empty(), "飞散结束后批次清空")
	var renderer := preload("res://scripts/iso/battlefield_renderer.gd").new()
	var camera := preload("res://scripts/iso/isometric_camera_3d.gd").new()
	root.add_child(camera)
	camera.make_current()
	root.add_child(renderer)
	renderer.enable_environment()
	renderer.setup(GridSystem.new(3, 2, [[&"forest", &"plain", &"water"], [&"forest", &"grass", &"fort"]]))
	var cliffs: MultiMesh = renderer.atmosphere.layers.Cliffs.multimesh
	check(cliffs.instance_count == 10, "3×2 地图只生成十段外壁")
	# headless 虚拟渲染器对 MultiMesh 读回恒为单位变换，直接校验写入的变换。
	for side in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		var base := Field.Iso.grid_to_world(Vector2i(3, 4), -1)
		var edge := Field.cliff_transform(base, side)
		var outward := Vector3(side.x, 0, side.y)
		check(edge.basis.z == outward and edge.basis.determinant() > 0.99, "岩壁法线向外")
		check((edge * Vector3(0, 2, 0)).is_equal_approx(base + outward * Field.Iso.GRID_STEP * 0.5), "岩壁上沿贴合地基")
	var shadow_batches := 0
	for node in renderer._terrain_3d.find_children("*", "MultiMeshInstance3D", true, false):
		if node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			shadow_batches += 1
	check(shadow_batches == 2, "两类树投影，石头不额外投影")
	var trees: Dictionary = renderer.atmosphere.vegetation.canopies
	check(trees.size() == 2, "森林树冠材质不应用于石头")
	renderer.rebuild_all()
	check(trees.size() == 2, "重建复用树材质")
	check(renderer.atmosphere.get_node("Grass").multimesh.instance_count == 8, "草地密度及重建")
	check(renderer.atmosphere.layers.Leaves.multimesh.instance_count == 2, "树冠落叶")
	check(renderer.atmosphere.layers.Dust.multimesh.instance_count == 1, "微尘采样")
	check(not renderer.atmosphere.grounds.is_empty(), "不透明柱体云影")
	for surface in [&"grass", &"sparse_grass", &"rock"]:
		var mat: ShaderMaterial = renderer.atmosphere.ground(renderer._surface_texture(surface, &"top"))
		check((mat.get_shader_parameter("meadow") == true) == (surface != &"rock"), "草地材质隔离 " + String(surface))
	_check_reflections(renderer)
	renderer.set_torch_blocks([{"x": 1, "y": 0}])
	renderer.set_torch_night_amount(1.0)
	var torch: OmniLight3D = renderer._torch_lights[0]
	check(torch.light_energy > 0.0 and torch.has_node("Glow"), "火把局部光晕")
	check(torch.get_node("Glow").material_override.get_shader_parameter("energy") == torch.light_energy, "光晕随火光亮度")
	var found_brazier := false
	for node in renderer._terrain_3d.find_children("*", "MultiMeshInstance3D", true, false):
		if node.multimesh.mesh is QuadMesh and node.multimesh.mesh.material == renderer.atmosphere.lighting.brazier:
			found_brazier = true
	check(found_brazier, "火把批次使用动态火盆")
	for style in range(1, 10):
		renderer.set_torch_blocks([{"x": 1, "y": 0, "light_style": style, "light_energy": 1.8}])
		var lamp: OmniLight3D = renderer._torch_lights[0]
		var halo: ShaderMaterial = lamp.get_node("Glow").material_override
		check(halo.shader == preload("res://shaders/lamp_glow.gdshader") and halo.get_shader_parameter("style") == style, "灯具光晕与火星 %d" % style)
		var animated := false
		for batch in renderer._terrain_3d.find_children("*", "MultiMeshInstance3D", true, false):
			var mesh: Mesh = batch.multimesh.mesh
			if mesh is QuadMesh and mesh.material is ShaderMaterial and mesh.material.shader == preload("res://shaders/map_lamp.gdshader"):
				animated = mesh.material.get_shader_parameter("style") == style
				if animated:
					break
		check(animated, "灯具动态材质 %d" % style)
		renderer.set_torch_night_amount(0.0)
		check(is_zero_approx(halo.get_shader_parameter("energy")), "白天关闭光晕和火星")
		renderer.set_torch_night_amount(1.0)
		var env: Field = renderer.atmosphere
		var initial := lamp.light_energy
		check(initial > 0.0 and initial <= 1.8, "夜间灯光不超过配置上限")
		env.advance(0.37)
		check(not is_equal_approx(initial, lamp.light_energy) and is_equal_approx(halo.get_shader_parameter("energy"), lamp.light_energy), "地面与光晕同步呼吸 %d" % style)
		var clear_energy := lamp.light_energy
		env.set_weather("rain")
		# 用相同的火焰动画相位比较天气对亮度的影响。
		env.elapsed -= 2.0
		env.advance(2.0)
		var exposed := style == 1 or style >= 6
		check((lamp.light_energy < clear_energy) == exposed and (halo.get_shader_parameter("damping") > 0.0) == exposed, "降雨只压低露天火焰 %d" % style)
		env.set_weather("clear")
		env.elapsed -= 6.0
		env.advance(6.0)
		env.strength = 4.0
		env.advance(0.0)
		check(is_equal_approx(lamp.light_energy, clear_energy) and halo.get_shader_parameter("wind") == env.wind and env.wind.length() > 1.5, "雨停恢复与强风传递 %d" % style)
		env.strength = 1.0
	renderer.set_torch_blocks([{"x": 1, "y": 0}])
	renderer.atmosphere.set_night(1.0)
	check(renderer.atmosphere.lighting.brazier.get_shader_parameter("night") == 1.0, "夜间火盆明暗")
	check(not renderer.atmosphere.layers.Rays.visible and renderer.atmosphere.layers.Glints.visible, "午夜关闭日光束，保留月光")
	check(renderer.atmosphere.layers.Fireflies.visible, "夜间萤火")
	renderer.atmosphere.set_night(0.0)
	check(not renderer.atmosphere.layers.Fireflies.visible, "白天隐藏萤火")
	check(renderer.atmosphere.layers.Rays.visible, "日出恢复光束")
	var field_rain: Field = renderer.atmosphere
	check(not field_rain.layers.Puddles.visible, "晴天无积水")
	check(field_rain.layers.Puddles.multimesh.instance_count == 4, "水面和堡垒不积水")
	field_rain.set_weather("rain")
	field_rain.advance(1.0)
	check(field_rain.layers.Puddles.visible and is_equal_approx(field_rain.wetness, 0.5), "雨中逐渐积水")
	renderer.rebuild_all()
	var puddles: MultiMeshInstance3D = field_rain.layers.Puddles
	check(puddles.visible and puddles.material_override.get_shader_parameter("wetness") == 0.5, "重建保留积水")
	check(puddles.material_override.get_shader_parameter("raining") == true, "雨滴波纹")
	field_rain.advance(2.0)
	check(field_rain.wetness == 1.0, "积水上限")
	var precipitation: MultiMeshInstance3D = field_rain.layers.Weather
	var weather_mesh := precipitation.multimesh.mesh as ArrayMesh
	check(precipitation.multimesh.use_custom_data and field_rain._drop_indices.size() == 6, "滴水复用降水实例")
	check(weather_mesh.get_surface_count() == 1 and weather_mesh.surface_get_array_len(0) == 12
		and weather_mesh.surface_get_array_index_len(0) == 18, "每格三张降水面片共用一个表面")
	var water := Vector2i(2, 0)
	var water_top := Field.Iso.grid_to_world(water, renderer.visual_top_level(water.x, water.y) - 0.5)
	check(field_rain.drops.has(water_top), "雨滴落点贴合河面")
	for weather in ["rain", "snow"]:
		renderer.atmosphere.set_weather(weather)
		field_rain.advance(2.0)
		check(renderer.atmosphere.strength > 1.0 and renderer.atmosphere.layers.Weather.multimesh.instance_count == 6, weather)
		check(field_rain.layers.Weather == precipitation and precipitation.multimesh.mesh == weather_mesh, "雨雪切换复用批次")
		check(precipitation.material_override.get_shader_parameter("snow_fraction") == (1.0 if weather == "snow" else 0.0), "切换降水形态")
	field_rain.set_night(1.0)
	check(precipitation.material_override.get_shader_parameter("night") == 1.0, "降水亮度跟随昼夜")
	field_rain.set_night(0.0)
	var weather_material := precipitation.material_override
	renderer.atmosphere.set_weather("clear")
	field_rain.advance(2.0)
	check(field_rain._drop_indices.is_empty(), "放晴后回收降水格索引")
	check(not field_rain.materials.has(weather_material), "放晴后不再更新降水风场")
	field_rain.advance(1.0)
	check(puddles.visible and puddles.material_override.get_shader_parameter("raining") == false, "雨停后保留静水")
	field_rain.advance(3.0)
	check(not puddles.visible and field_rain.wetness == 0.0, "放晴后退干")
	check(not renderer.atmosphere.layers.has("Weather") and renderer.atmosphere.layers.Rays.visible, "放晴")
	var walker := Node3D.new()
	root.add_child(walker)
	var patch: Field.Steps.GrassPatch = renderer.atmosphere.steps._ground_grass[Vector2i(1, 1)][0]
	walker.position = patch.anchor - Vector3.RIGHT * 0.45
	renderer.atmosphere.units = {"walker": walker}
	renderer.atmosphere.advance(0.1)
	check(patch.response().is_zero_approx(), "出现时不压草")
	walker.position = patch.anchor + Vector3.RIGHT * 0.45
	renderer.atmosphere.advance(0.1)
	check(patch.response().z > 0.99, "快速经过也拨开路径中间的草")
	check(renderer.atmosphere.steps._clippings.size() == 3, "地表草跑动只触发一簇草屑")
	check(renderer.atmosphere.steps._clippings[1].velocity.x < 0.0, "向后扬起草屑")
	walker.position = Vector3(1,0,2)
	renderer.atmosphere.advance(0.1)
	check(patch.response().z > 0.0 and patch.response().z < 1.0, "身后草丛逐渐复位")
	renderer.atmosphere.advance(0.17)
	check(patch.response().z < 0.0, "离开后草叶反向回弹")
	renderer.atmosphere.advance(0.14)
	check(patch.response().is_zero_approx() and renderer.atmosphere.steps._pressed.is_empty(), "回弹后归零")
	renderer.atmosphere.impact({"target_id":"walker", "damage":5, "hit":false})
	check(renderer.atmosphere.pulse.is_zero_approx(), "闪避不影响风场")
	renderer.atmosphere.impact({"target_id":"walker", "damage":5})
	check(renderer.atmosphere.pulse == Vector3(1,2,1), "命中产生冲击")
	renderer.atmosphere.advance(0.8)
	check(renderer.atmosphere.pulse.z == 0.0, "冲击消散")
	check(renderer.atmosphere.layers.Clippings.multimesh.visible_instance_count == 0, "落地后隐藏草屑")
	walker.free()
	var sky := Environment.new()
	field.use_sky(sky)
	var layer_count := field.get_child_count()
	field.use_sky(sky)
	check(field.get_child_count() == layer_count, "重复绑定天空复用远景与景深层")
	var valley_layer := field.get_node("Valley") as CanvasLayer
	var focus_layer := field.get_node("LandscapeFocus") as CanvasLayer
	field.set_indoors(true)
	check(not valley_layer.visible and not focus_layer.visible, "室内隐藏远景、景深与天气叠层")
	field.set_indoors(false)
	check(valley_layer.visible and focus_layer.visible, "返回室外恢复叠层")
	_check_foreground(field, camera)
	field.update_haze(camera)
	check(sky.fog_enabled and sky.fog_depth_begin > camera.presentation_distance, "远景雾在焦点后开始")
	check(sky.background_mode == Environment.BG_CANVAS and sky.background_canvas_max_layer == -2, "远景仅位于三维战场之后")
	field.set_night(1.0)
	field.set_weather("rain")
	field.advance(2.0)
	check(field.valley.get_shader_parameter("night") == 1.0 and field.valley.get_shader_parameter("overcast") > 0.5, "雨夜远景")
	var wide: float = field.focus_material.get_shader_parameter("max_blur_lod")
	camera.presentation_distance = 7
	field.update_haze(camera)
	check(field.valley.get_shader_parameter("view_offset").y > 0.0, "交战时降低远景地平线")
	check(field.focus_material.get_shader_parameter("max_blur_lod") > wide, "近景加深移轴虚化")
	check(renderer.atmosphere.layers.Rays.multimesh.instance_count == 1, "林间斜光")
	check(renderer.atmosphere.layers.Glints.multimesh.instance_count == 1, "仅水面生成波光")
	var water_layer: MultiMeshInstance3D = renderer.atmosphere.layers.Glints
	check(water_layer.multimesh.use_custom_data and water_layer.material_override.render_priority > 0,
		"岸线随水面批次传入，波光固定绘制在透明水面上方")
	check(water_layer.material_override.get_shader_parameter("wave_map") == Field.PuddleMap.texture(),
		"波纹复用水洼高度图")
	check(Water.shore_flags(0) == Color(0, 0, 0, 0) and Water.shore_flags(5) == Color(1, 0, 1, 0)
		and Water.shore_flags(10) == Color(0, 1, 0, 1), "只在陆地接壤的方向生成岸浪")
	camera.presentation_distance = 64.0
	var rig := preload("res://scripts/battle/immersive_camera.gd").new()
	root.add_child(rig)
	rig.setup(camera)
	var original_fov := camera.fov
	var sprites := {&"a": Node3D.new(), &"b": Node3D.new()}
	root.add_child(sprites.a)
	root.add_child(sprites.b)
	sprites.b.position = Vector3.RIGHT
	await rig.begin({&"attacker_id": &"a", &"primary_target_id": &"b", &"impacts": []}, sprites, 4.0)
	check(camera.projection == Camera3D.PROJECTION_PERSPECTIVE and is_equal_approx(camera.fov, 28.0), "透视取景")
	await rig.end()
	check(camera.projection == Camera3D.PROJECTION_ORTHOGONAL and camera.fov == original_fov, "恢复战术相机")
	camera.toggle_map_projection()
	var original_view := camera.global_transform
	var map_fov := camera.fov
	await rig.begin({&"attacker_id": &"a", &"primary_target_id": &"b", &"impacts": []}, sprites, 4.0)
	await rig.end()
	check(camera.projection == Camera3D.PROJECTION_PERSPECTIVE and camera.fov == map_fov
		and camera.global_transform.is_equal_approx(original_view), "交战后恢复玩家选择的透视视角")
	camera.toggle_map_projection()
	for sprite in sprites.values():
		sprite.free()
	rig.queue_free()
	await process_frame
	check(renderer.atmosphere.layers.Fireflies.multimesh.instance_count == 2, "夜林萤火")
	_check_surface_steps(renderer)
	_check_puddle_steps(renderer)
	_check_storm(renderer)
	_check_weather_audio(renderer)
	_check_fog(renderer, camera)
	_check_sandstorm(renderer, camera)
	_check_weather_levels(renderer, camera)
	_check_precipitation_levels(renderer)
	_check_edge_blend(renderer)
	_check_river_course()
	_check_water_tiles(renderer)
	_check_falls(renderer)
	renderer.free()
	_check_streaming(camera)
	camera.free()
	field.free()
	var demo: Node = load("res://tests/LuminaGlade.tscn").instantiate()
	root.add_child(demo)
	await process_frame
	check(demo.ready_for_capture, "测试地图加载和战场接入")
	var board_camera: Camera3D = demo.battle.board.camera
	var terrain: Node = demo.battle.renderer
	var cell := Vector2i(7, 6)
	var pos := Field.Iso.grid_to_world(cell, terrain.visual_top_level(cell.x, cell.y))
	var screen := board_camera.unproject_position(pos)
	check(terrain.pick_cell(screen, root.get_visible_rect().size) == cell, "测试图投影拾取")
	var switch_view := InputEventKey.new()
	switch_view.pressed = true
	switch_view.keycode = KEY_V
	demo.battle._controls.handle_key_input(switch_view)
	check(board_camera.projection == Camera3D.PROJECTION_PERSPECTIVE
		and terrain.pick_cell(board_camera.unproject_position(pos), root.get_visible_rect().size) == cell, "战场 V 切换后选格")
	demo.battle._controls.handle_studio_preview_input(switch_view)
	check(board_camera.projection == Camera3D.PROJECTION_ORTHOGONAL
		and board_camera.unproject_position(pos).distance_to(screen) < 0.01, "地图预览 V 还原正交投影")
	check(terrain.atmosphere.layers.Cliffs.multimesh.instance_count == 56, "林间渡口完整外缘")
	_check_roof(terrain)
	_check_sky(demo.battle)
	var tower_before: Dictionary = terrain._terrain_3d.get_prop_block_occlusion_data(Vector2i(3, 3))[0]
	var facade: Texture2D = tower_before.multimesh.mesh.material.get_shader_parameter("facade")
	var original_grass: Node = terrain.atmosphere.layers.Grass
	var river: ShaderMaterial = terrain.atmosphere.layers.Glints.material_override
	var original_atlas: Texture2D = river.get_shader_parameter("bank_atlas")
	board_camera.rotate_step(1, false)
	demo.battle._sync_building_view()
	terrain._terrain_3d.flush()
	var rotated: Dictionary = terrain._terrain_3d.get_prop_block_occlusion_data(Vector2i(3, 3))[0]
	var rotated_facade: Texture2D = rotated.multimesh.mesh.material.get_shader_parameter("facade")
	check(rotated_facade != null and rotated_facade != facade, "转向后瞭望塔立面切至对应帧")
	check(terrain.atmosphere.layers.Glints.material_override == river and river.get_shader_parameter("bank_atlas") != original_atlas,
		"转向时更新建筑倒影，保留水面批次")
	check(terrain.atmosphere.layers.Grass == original_grass, "转向只更新建筑，不重建草丛")
	check(terrain.pick_cell(board_camera.unproject_position(pos), root.get_visible_rect().size) == cell, "转向后选格")
	for theme in ["desert", "alpine", "town"]:
		demo.show_variant(theme)
		if theme == "alpine":
			check(not terrain.atmosphere.layers.has("Leaves"), "覆雪松树无彩色落叶")
		if theme in ["alpine", "desert"]:
			var surface := &"snow" if theme == "alpine" else &"sand"
			var material: ShaderMaterial = terrain.atmosphere.ground(terrain._surface_texture(surface, &"top"))
			check(material.get_shader_parameter("drift") == (2 if theme == 'alpine' else 1), "沙雪表层")
		check(terrain.atmosphere.landscape == theme, "预览地形自动匹配 " + theme)
		var expected := Field.LANDSCAPES.find(theme)
		check(terrain.atmosphere.valley.get_shader_parameter("landscape") == expected, "背景主题同步")
		check(terrain.atmosphere.layers.Cliffs.material_override.get_shader_parameter("landscape") == expected, "岩壁主题同步")
	_check_turn_clock(demo.battle)
	demo.queue_free()
	await process_frame
	print("battle_environment failures=", failures)
	quit(1 if failures else 0)
