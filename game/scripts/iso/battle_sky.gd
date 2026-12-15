extends RefCounted
## 云和鸟都以战场 XZ 为坐标。相机只改变看到的天空，不改变地面的投影位置。

const Iso = preload("res://scripts/iso/iso_projection_3d.gd")
const TILE := Vector2i(256, 160)
const SOFT_TILE := TILE / 8
const ACROSS := Vector2(0.70710678, -0.70710678)
const ALONG := Vector2(0.70710678, 0.70710678)
const FORMATION := [
	Vector2(0.93, 0.0), Vector2(0.33, -0.74), Vector2(0.14, 0.66),
	Vector2(-0.28, -1.37), Vector2(-0.65, 1.25), Vector2(-1.02, -0.53),
]
static var _clouds: ImageTexture
static var _soft_clouds: PackedByteArray
var sun := Vector3.UP
var travel := Vector2.ZERO
var light := 1.0
var flock := Vector4.ZERO
var birds := PackedVector4Array()
var motion := Vector4.ZERO


## 用不同大小的云团合成一张循环厚度图。天空取原图，柔和的地面影子取较低层级。
static func clouds() -> ImageTexture:
	if _clouds != null:
		return _clouds
	var data := PackedByteArray()
	data.resize(TILE.x * TILE.y)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3581
	for bank: Vector3 in [Vector3(10, 23, 38), Vector3(99, 11, 21), Vector3(174, 43, 42),
			Vector3(63, 68, 33), Vector3(142, 91, 16), Vector3(241, 74, 18),
			Vector3(17, 128, 24), Vector3(97, 138, 39), Vector3(205, 117, 35)]:
		var center := Vector2(bank.x, bank.y)
		var width := bank.z
		_puff(data, center, Vector2(width, width * 0.40))
		for i in 14:
			var x := rng.randf_range(-0.93, 0.93)
			var r := width * rng.randf_range(0.22, 0.64) * (1.0 - 0.50 * absf(x))
			var offset := Vector2(x * width, r * rng.randf_range(-0.95, 0.18))
			_puff(data, center + offset, Vector2(r, r * rng.randf_range(0.81, 1.21)))
		for i in 5:
			var offset := Vector2(rng.randf_range(-1.1, 1.1), rng.randf_range(0.38, 0.61))
			_puff(data, center + offset * width, Vector2(width * rng.randf_range(0.11, 0.26), 2.9))
	var image := Image.create_from_data(TILE.x, TILE.y, false, Image.FORMAT_R8, data)
	image.generate_mipmaps()
	# 立绘共用第三级 32×20 的软影，纹理上传后无需从 GPU 回读。
	_soft_clouds = image.get_data().slice(image.get_mipmap_offset(3), image.get_mipmap_offset(4))
	_clouds = ImageTexture.create_from_image(image)
	return _clouds


## 同 battle_sky.gdshaderinc 的云高、朝向和循环采样。每名角色取一个柔和的整体受光值。
func portrait_shade(world: Vector3) -> float:
	if light <= 0.001 or _soft_clouds.is_empty():
		return 0.0
	var p := Vector2(world.x, world.z) + Vector2(motion.z, motion.w) * maxf(5.2 - world.y, 0.0) - travel
	var uv := Vector2(p.dot(ACROSS), p.dot(ALONG)) * 2.0 - Vector2(0.5, 0.5)
	var cell := uv.floor()
	var t := uv - cell
	var x := posmod(int(cell.x), SOFT_TILE.x)
	var next := (x + 1) % SOFT_TILE.x
	var row := posmod(int(cell.y), SOFT_TILE.y) * SOFT_TILE.x
	var below := (row + SOFT_TILE.x) % (SOFT_TILE.x * SOFT_TILE.y)
	var a := lerpf(_soft_clouds[row + x], _soft_clouds[row + next], t.x)
	var b := lerpf(_soft_clouds[below + x], _soft_clouds[below + next], t.x)
	return light * smoothstep(0.025, 0.60, lerpf(a, b, t.y) / 255.0)


static func _puff(data: PackedByteArray, center: Vector2, size: Vector2) -> void:
	for y in range(floori(center.y - size.y), ceili(center.y + size.y)):
		var row := posmod(y, TILE.y) * TILE.x
		var h := (y - center.y) / size.y
		for x in range(floori(center.x - size.x), ceili(center.x + size.x)):
			var u := (x - center.x) / size.x
			var index := row + posmod(x, TILE.x)
			data[index] = maxi(data[index], int(255.0 * (1.0 - u * u - h * h)))


func advance(delta: float, elapsed: float, grid: Vector2i, wind: Vector2, night: float, overcast: float) -> void:
	travel += wind * (delta * 0.48)
	# 日出日落时限制低角度投影的长度，避免太阳过地平线时阴影瞬移。
	var slope := Vector2(sun.x, sun.z) / maxf(0.8, sun.y)
	motion = Vector4(travel.x, travel.y, slope.x, slope.y)
	light = move_toward(light, (1.0 - night) * (1.0 - overcast), delta * 0.95)
	var center := Vector2(grid - Vector2i.ONE) * (Iso.GRID_STEP * 0.5)
	var reach := maxf(9.0, (grid.x + grid.y) * 0.25 + 2.0)
	var distance := elapsed * 1.36 + reach - 5.1
	var lap := floori(distance / (2.0 * reach))
	var heading := 1.0 if lap % 2 == 0 else -1.0
	var x := fposmod(distance, 2.0 * reach) - reach
	var path := center + ACROSS * (x * heading) + ALONG * (0.78 * sin(elapsed * 0.57) + 0.45 * heading)
	flock = Vector4(path.x, path.y, heading * smoothstep(0.0, 1.5, reach - absf(x)), light)
	if birds.is_empty():
		birds.resize(FORMATION.size())
	if light <= 0.3:
		return
	for i in FORMATION.size():
		var beat := elapsed * (10.4 + 0.39 * i) + 2.16 * i
		var glide := smoothstep(0.38, 0.84, sin(elapsed * 1.6 + 0.7 * i))
		var wing := lerpf(sin(beat), 0.18, glide)
		var offset: Vector2 = FORMATION[i]
		offset.y += 0.16 * sin(elapsed * 1.3 + i * 3.7)
		var world := ACROSS * (offset.x * heading) + ALONG * offset.y
		birds[i] = Vector4(world.x, world.y, wing, 1.0 - i * 0.056)


func bind(material: ShaderMaterial) -> void:
	material.set_shader_parameter("cloud_map", clouds())
	sync(material)


func sync(material: ShaderMaterial) -> void:
	material.set_shader_parameter("sky_motion", motion)
	material.set_shader_parameter("flock", flock)
	if light > 0.3 and not birds.is_empty():
		material.set_shader_parameter("birds", birds)
