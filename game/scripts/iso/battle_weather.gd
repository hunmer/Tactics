## 战场天气。推进降水、融雪、地面积水和雷声，按变化格更新积雪掩码。
extends RefCounted

const PuddleMap := preload("res://scripts/iso/battle_steps.gd").PuddleMap
const WeatherAudio = preload("res://scripts/iso/battle_weather_audio.gd")
const Modes := preload("res://scripts/story/cutscene_script.gd")
const DEFAULT_LEVEL := Modes.DEFAULT_WEATHER_LEVEL
const FADE_SECONDS := 2.0
const WAVE_SPEED := 0.62
const STORM_THRESHOLD := 0.7
# 三级沿用原有浓度。高等级缩小增幅，保留焦点附近的对比度。
const LEVEL_AMOUNTS := [0.35, 0.65, 1.0, 1.2, 1.4]
var weather_audio: WeatherAudio
var flash := Vector2.ZERO
var weather := "clear"
var weather_level := DEFAULT_LEVEL
# 实际显示的雾、沙、雨、雪。目标天气立即更新，画面从当前混合值接续。
var amounts := Vector4.ZERO
var _start := Vector4.ZERO
var _target := Vector4.ZERO
var _fade_time := FADE_SECONDS
var haze: Vector2:
	get: return Vector2(amounts.x, amounts.y)
var rain: float:
	get: return amounts.z
var snow: float:
	get: return amounts.w
var intensity: float:
	get: return rain + snow
var precipitating: bool:
	get: return weather == "rain" or weather == "snow" or intensity > 0.0
var storm: bool:
	get: return weather == "rain" and rain > STORM_THRESHOLD
var has_sand: bool:
	get: return weather == "sandstorm" or haze.y > 0.0
var cloud_cover: float:
	get: return minf(1.0, intensity / 0.32)
var clear_amount: float:
	get: return maxf(0.0, 1.0 - (amounts.x + amounts.y + cloud_cover))
var wetness := 0.0
var snow_cover := 0.0
var _wave_age := FADE_SECONDS
var _rain_age := 0.0
# 雨丝和雪花各自积分，互转时仍沿原来的轨迹下落。
var fall_time := Vector2.ZERO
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
	if _fade_time < FADE_SECONDS or precipitating or snow_cover > 0.0:
		_advance_weather(delta)
	if weather_audio != null and (precipitating or weather_audio.active):
		weather_audio.advance(rain, snow, storm, delta)
	if weather == "rain":
		_rain_age += delta
		_advance_lightning(delta)
	var target := minf(1.0, rain / 0.32) * (1.0 - smoothstep(0.0, 0.6, snow_cover)) if weather == "rain" else 0.0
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
	var grade := clampi(level, 1, LEVEL_AMOUNTS.size()) if next in Modes.LEVELED_WEATHERS else DEFAULT_LEVEL
	if next == weather and grade == weather_level:
		return
	if next != weather:
		if flash.y > 0.0:
			set_flash(Vector2.ZERO)
		weather = next
		_wave_age = FADE_SECONDS
		_rain_age = 0.0
	weather_level = grade
	_start = amounts
	_target = Vector4.ZERO
	var amount: float = LEVEL_AMOUNTS[grade - 1]
	match weather:
		"fog": _target.x = amount
		"sandstorm": _target.y = amount
		"rain": _target.z = _wave_intensity()
		"snow": _target.w = _wave_intensity()
	_fade_time = 0.0 if amounts != _target else FADE_SECONDS


func wind_strength() -> float:
	return 1.0 + 0.7 * rain + 0.2 * snow - 0.35 * amounts.x + 1.8 * amounts.y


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
	const PERIOD := 2.0 * TAU / WAVE_SPEED
	var cycle := floorf(_rain_age / PERIOD)
	var distance := fposmod(0.27 + cycle * 0.618, 1.0)
	var age := _rain_age - cycle * PERIOD - (3.9 + distance * 2.0)
	if storm and age >= 0.0 and age < 0.54:
		var fade := 1.0 - smoothstep(0.02, 0.54, age)
		set_flash(Vector2(0.14 + 0.72 * fposmod(0.83 + cycle * 0.39, 1.0), fade * fade))
	elif flash.y > 0.0:
		set_flash(Vector2.ZERO)
	var delay := 0.8 + 1.25 * distance
	if weather_audio != null and storm and age >= delay and age - delta < delay:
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
	return minf(1.0, 0.58 * cloud_cover + intensity * 0.42 + 0.82 * amounts.x + 0.9 * amounts.y)


func bind_drops() -> void:
	if _shared.has("Weather"):
		var material: ShaderMaterial = _shared.Weather
		material.set_shader_parameter("intensity", intensity)
		material.set_shader_parameter("snow_fraction", snow / intensity if intensity > 0.0 else 0.0)
		material.set_shader_parameter("fall_time", fall_time)
	if _shared.has("Puddles"):
		_shared.Puddles.set_shader_parameter("raining", rain > 0.0)
		_shared.Puddles.set_shader_parameter("intensity", rain)


func _sync_storm() -> void:
	bind_drops()
	if _field.sky != null:
		sync_sky()


func sync_sky() -> void:
	_field.valley.set_shader_parameter("overcast", overcast())
	_field.weather_material.set_shader_parameter("rain_amount", rain)
	_field.weather_material.set_shader_parameter("snow_amount", snow)
	_field.sky.fog_density = 0.22 + 0.11 * cloud_cover + intensity * 0.22 + 0.42 * amounts.x + 0.50 * amounts.y


func _wave_intensity() -> float:
	return LEVEL_AMOUNTS[weather_level - 1] * (0.66 - 0.34 * cos(_wave_age * WAVE_SPEED))


## smoothstep 的积分。大步长跨过渐变终点时，只对过渡中的时段使用这条曲线。
static func _fade_integral(seconds: float) -> float:
	var t := seconds / FADE_SECONDS
	return FADE_SECONDS * t * t * t * (1.0 - 0.5 * t)


func _advance_amounts(delta: float) -> Vector2:
	var volume := Vector2.ZERO
	if _fade_time < FADE_SECONDS:
		var before := _fade_time
		_fade_time = minf(FADE_SECONDS, before + delta)
		var span := _fade_time - before
		var weight := _fade_integral(_fade_time) - _fade_integral(before)
		var total := _start * (span - weight) + _target * weight
		volume = Vector2(total.z, total.w)
		amounts = _target if _fade_time == FADE_SECONDS else _start.lerp(_target, smoothstep(0.0, FADE_SECONDS, _fade_time))
		delta -= span
	# 调级时暂停阵雨起伏，避免升档时反而变小。过渡结束后按原相位接续。
	if _fade_time == FADE_SECONDS and delta > 0.0 and (weather == "rain" or weather == "snow"):
		var phase := _wave_age * WAVE_SPEED
		_wave_age += delta
		var wave := 0.66 * delta - (0.34 / WAVE_SPEED) * (sin(_wave_age * WAVE_SPEED) - sin(phase))
		var amount: float = LEVEL_AMOUNTS[weather_level - 1] * wave
		if weather == "snow":
			amounts.w = _wave_intensity()
			volume.y += amount
		else:
			amounts.z = _wave_intensity()
			volume.x += amount
	return volume


func _advance_weather(delta: float) -> void:
	var previous_cover := snow_cover
	if _fade_time < FADE_SECONDS or precipitating:
		var volume := _advance_amounts(delta)
		fall_time.x = fall_time.x + 0.72 * delta + 0.6 * volume.x if rain > 0.0 else 0.0
		fall_time.y = fall_time.y + 0.42 * delta + 1.45 * volume.y if snow > 0.0 else 0.0
		if weather == "snow":
			snow_cover = minf(1.0, snow_cover + volume.y / 8.0)
		_sync_storm()
	if weather != "snow":
		snow_cover = maxf(0.0, snow_cover - delta / (4.0 if weather == "rain" else 12.0))
	# 慢变材质按 1/255 更新，首帧和消融结束强制同步。
	if snow_cover == previous_cover:
		return
	if previous_cover == 0.0 or snow_cover in [0.0, 1.0] or roundi(snow_cover * 255) != roundi(previous_cover * 255):
		_sync_snow()
