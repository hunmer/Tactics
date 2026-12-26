## 战场天气。推进降水、融雪、地面积水和雷声，按变化格更新积雪掩码。
extends RefCounted

const PuddleMap := preload("res://scripts/iso/battle_steps.gd").PuddleMap
const WeatherAudio = preload("res://scripts/iso/battle_weather_audio.gd")
const Modes := preload("res://scripts/story/cutscene_script.gd")
const DEFAULT_LEVEL := Modes.DEFAULT_WEATHER_LEVEL
const FADE_SECONDS := 2.0
# 三级沿用原来的雾量、沙量。高等级缩小增幅，保留焦点附近的对比度。
const LEVEL_AMOUNTS := [0.35, 0.65, 1.0, 1.2, 1.4]
var weather_audio: WeatherAudio
var flash := Vector2.ZERO
var weather := "clear"
var weather_level := DEFAULT_LEVEL
# x 为迷雾、y 为沙尘。目标天气立即生效，画面从当前混合值过渡。
var haze := Vector2.ZERO
var _haze_start := Vector2.ZERO
var _haze_target := Vector2.ZERO
var _fade_time := FADE_SECONDS
var precipitating: bool:
	get: return weather == "rain" or weather == "snow"
var has_sand: bool:
	get: return weather == "sandstorm" or haze.y > 0.0
var clear_amount: float:
	get: return maxf(0.0, 1.0 - (haze.x + haze.y))
var wetness := 0.0
var intensity := 0.0
var snow_cover := 0.0
var _weather_age := 0.0
var fall_time := 0.0
var _snow_mask: ImageTexture
var _snow_image: Image
var _snow_dirty := {}
var drips := {}
var shelter := {}
var puddle_heights := {}
var _field: Node3D
var _shared: Dictionary


func _init(field: Node3D, materials: Dictionary) -> void:
	_field = field
	_shared = materials


## 重建地形时保留天气进度和已注册的屋檐滴水源。
func reset_ground() -> void:
	puddle_heights.clear()
	_snow_mask = null
	shelter.clear()
	_snow_dirty.clear()
	_snow_image = null


func set_ground(cell: Vector2i, height: float) -> void:
	puddle_heights[cell] = height
	_mark_snow(cell)


func remove_ground(cell: Vector2i) -> void:
	if puddle_heights.erase(cell):
		_mark_snow(cell)


func advance(delta: float) -> void:
	if _fade_time < FADE_SECONDS:
		_fade_time = minf(_fade_time + delta, FADE_SECONDS)
		if _fade_time == FADE_SECONDS:
			haze = _haze_target
		else:
			haze = _haze_start.lerp(_haze_target, smoothstep(0.0, FADE_SECONDS, _fade_time))
	if precipitating or snow_cover > 0.0:
		_advance_weather(delta)
	if weather_audio != null and (precipitating or weather_audio.active):
		weather_audio.advance(weather, intensity, delta)
	if weather == "rain":
		_advance_lightning(delta)
	var target := 1.0 - smoothstep(0.0, 0.6, snow_cover) if weather == "rain" else 0.0
	if wetness != target:
		var was_wet := wetness > 0.0
		wetness = move_toward(wetness, target, delta / (2.0 if target > 0.0 else 6.0))
		if _shared.has("Puddles"):
			_shared.Puddles.set_shader_parameter("wetness", wetness)
			if was_wet != (wetness > 0.0):
				for region in _field._regions.values():
					if region.layers.has("Puddles"):
						region.layers.Puddles.visible = wetness > 0.0


func set_mode(mode: String, level: int) -> void:
	var next := mode if mode in Modes.WEATHERS else "clear"
	weather_level = clampi(level, 1, LEVEL_AMOUNTS.size()) if next in Modes.LEVELED_WEATHERS else DEFAULT_LEVEL
	var target := Vector2.ZERO
	if next == "fog":
		target.x = LEVEL_AMOUNTS[weather_level - 1]
	elif next == "sandstorm":
		target.y = LEVEL_AMOUNTS[weather_level - 1]
	# 调级或中途改天气时从当下浓度接续。重建地形和重复设置不重启过渡。
	if target != _haze_target:
		_haze_start = haze
		_haze_target = target
		_fade_time = 0.0 if haze != target else FADE_SECONDS
	if next != weather:
		if flash.y > 0.0:
			set_flash(Vector2.ZERO)
		weather = next
		_weather_age = 0.0
		fall_time = 0.0
		intensity = 0.32 if precipitating else 0.0


func wind_strength() -> float:
	var base := 1.7 if weather == "rain" else (1.2 if weather == "snow" else 1.0)
	return lerpf(1.0, base, clear_amount) - 0.35 * haze.x + 1.8 * haze.y


func sync_materials() -> void:
	_sync_storm()
	_sync_snow()


## 只有已接管的战场发声，预建候选与独立演出视口保持静音。
func enable_weather_audio() -> void:
	if weather_audio == null:
		weather_audio = WeatherAudio.new()
		_field.add_child(weather_audio)


func set_flash(value: Vector2) -> void:
	flash = value
	_field.weather_material.set_shader_parameter("lightning", value)
	_field.valley.set_shader_parameter("lightning", value)
	for label in ["Puddles", "Falls"]:
		if _shared.has(label):
			_shared[label].set_shader_parameter("flash", value.y)
	_field.water.set_parameter(&"flash", value.y)


## 每两波阵雨只在一处强降雨峰值附近闪一次。按时间跨点触发，重建不重播。
func _advance_lightning(delta: float) -> void:
	const PERIOD := 2.0 * TAU / 0.62
	var cycle := floorf(_weather_age / PERIOD)
	var distance := fposmod(0.27 + cycle * 0.618, 1.0)
	var age := _weather_age - cycle * PERIOD - (3.9 + distance * 2.0)
	if age >= 0.0 and age < 0.54:
		var fade := 1.0 - smoothstep(0.02, 0.54, age)
		set_flash(Vector2(0.14 + 0.72 * fposmod(0.83 + cycle * 0.39, 1.0), fade * fade))
	elif flash.y > 0.0:
		set_flash(Vector2.ZERO)
	var delay := 0.8 + 1.25 * distance
	if weather_audio != null and age >= delay and age - delta < delay:
		weather_audio.roll(distance)


func bind_snow(material: ShaderMaterial) -> void:
	material.set_shader_parameter("snow_cover", snow_cover if _snow_mask != null else 0.0)
	if _snow_mask != null:
		material.set_shader_parameter("snow_cells", _snow_mask)
		material.set_shader_parameter("basins", PuddleMap.texture())


func set_drip(cell: Vector2i, source: Vector3, width: float) -> bool:
	if width == 0.0:
		if not drips.erase(cell):
			return false
	else:
		drips[cell] = Color(source.x, source.y, source.z, width)
	_mark_snow(cell)
	return true


func _mark_snow(cell: Vector2i) -> void:
	if _snow_image != null:
		_snow_dirty[cell] = true
		_snow_dirty[cell + Vector2i(_field.direction.normalized().round())] = true


func _write_snow(cell: Vector2i, upwind: Vector2i) -> void:
	shelter.erase(cell)
	if not puddle_heights.has(cell):
		_snow_image.set_pixelv(cell, Color.BLACK)
		return
	var neighbor := cell - upwind
	var lee: bool = neighbor != cell and (drips.has(neighbor) or puddle_heights.get(neighbor, -INF) > puddle_heights[cell])
	if lee:
		shelter[cell] = true
	_snow_image.set_pixelv(cell, Color(1.0, 1.0 if lee else 0.0, 0.0))


func flush_snow() -> void:
	if _snow_mask == null:
		if snow_cover > 0.0 and not puddle_heights.is_empty():
			_sync_snow()
		return
	if _snow_dirty.is_empty():
		return
	var upwind := Vector2i(_field.direction.normalized().round())
	for cell: Vector2i in _snow_dirty:
		if Rect2i(Vector2i.ZERO, _field._grid_size).has_point(cell):
			_write_snow(cell, upwind)
	_snow_dirty.clear()
	_snow_mask.update(_snow_image)


func _sync_snow() -> void:
	# 首次积雪建立共享掩码，此后只改变化格和其下风邻格。
	var bind := _snow_mask == null and snow_cover > 0.0 and not puddle_heights.is_empty()
	if bind:
		_snow_image = Image.create(_field._grid_size.x, _field._grid_size.y, false, Image.FORMAT_RG8)
		var upwind := Vector2i(_field.direction.normalized().round())
		for cell: Vector2i in puddle_heights:
			_write_snow(cell, upwind)
		_snow_mask = ImageTexture.create_from_image(_snow_image)
	for texture in _field.grounds:
		if bind:
			bind_snow(_field.grounds[texture])
		else:
			_field.grounds[texture].set_shader_parameter("snow_cover", snow_cover if _snow_mask != null else 0.0)
	for material in _field.vegetation.canopies.values():
		material.set_shader_parameter("snow_cover", snow_cover)
	for key in _field.roofs:
		_field.roofs[key].set_shader_parameter("snow_cover", snow_cover)
	_field.valley.set_shader_parameter("snow_cover", snow_cover)
	if _shared.has("Grass"):
		_shared.Grass.set_shader_parameter("snow_cover", snow_cover)


func overcast() -> float:
	var clouds := 0.58 + intensity * 0.42 if precipitating else 0.0
	return maxf(clouds, minf(1.0, 0.82 * haze.x + 0.9 * haze.y))


func _sync_storm(update_sky := true) -> void:
	if _shared.has("Weather"):
		var material: ShaderMaterial = _shared.Weather
		material.set_shader_parameter("intensity", intensity)
		material.set_shader_parameter("fall_time", fall_time)
	if not update_sky:
		return
	if _shared.has("Puddles"):
		_shared.Puddles.set_shader_parameter("intensity", intensity)
	if _field.sky != null:
		sync_sky()


func sync_sky() -> void:
	_field.valley.set_shader_parameter("overcast", overcast())
	_field.weather_material.set_shader_parameter("rain_amount", intensity if weather == "rain" else 0.0)
	_field.weather_material.set_shader_parameter("snow_amount", intensity if weather == "snow" else 0.0)
	var base := 0.33 + intensity * 0.22 if precipitating else 0.22
	_field.sky.fog_density = maxf(base, 0.22 + 0.42 * haze.x + 0.50 * haze.y)


func _advance_weather(delta: float) -> void:
	var previous_cover := snow_cover
	if precipitating:
		# 对强度曲线积分，变速不跳帧，积雪量不依赖渲染帧率。
		var previous_intensity := intensity
		var start := _weather_age * 0.62
		_weather_age += delta
		var phase := _weather_age * 0.62
		intensity = 0.66 - 0.34 * cos(phase)
		var amount := 0.66 * delta - (0.34 / 0.62) * (sin(phase) - sin(start))
		if weather == "snow":
			fall_time += 0.42 * delta + 1.45 * amount
			snow_cover = minf(1.0, snow_cover + amount / 8.0)
		else:
			fall_time += 0.72 * delta + 0.6 * amount
		_sync_storm(roundi(previous_intensity * 100) != roundi(intensity * 100))
	if weather != "snow":
		snow_cover = maxf(0.0, snow_cover - delta / (4.0 if weather == "rain" else 12.0))
	# 慢变材质按 1/255 更新，首帧和消融结束强制同步。
	if snow_cover == previous_cover:
		return
	if previous_cover == 0.0 or snow_cover in [0.0, 1.0] or roundi(snow_cover * 255) != roundi(previous_cover * 255):
		_sync_snow()
