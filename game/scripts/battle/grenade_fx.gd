## Leira PixelFX grenade。弹体的运动已烘在图集中，先还原逐帧锚点，再投到实际两格之间。
extends Sprite3D

const FPS := 30.0
const RELEASE := 9
const IMPACT := 49
const END := 127
# 每三帧采样弹体中心，最后一项为落点。爆炸帧沿用落点，保留原始烟尘漂移。
const PIVOTS := [
	Vector2(20, 99), Vector2(36, 89), Vector2(51, 89), Vector2(66, 99),
	Vector2(81, 116), Vector2(101, 138), Vector2(118, 162), Vector2(133, 149),
	Vector2(145, 154), Vector2(158, 164), Vector2(169, 167), Vector2(180, 165),
	Vector2(187, 163), Vector2(191, 162), Vector2(194, 162), Vector2(196, 163),
	Vector2(196, 164), Vector2(196, 170)
]

func ignite(origin: Vector3, speed: float) -> void:
	texture = load("res://assets/fx/grenade/grenade.png")
	hframes = 10
	vframes = 13
	centered = false
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	no_depth_test = true
	render_priority = Material.RENDER_PRIORITY_MAX
	texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	pixel_size = 0.016
	hold(0.0, origin)
	_sound("fuse", speed)


func hold(progress: float, grip: Vector3) -> void:
	_pose(progress * RELEASE, grip, grip)


func launch(landing: Vector3, speed: float) -> void:
	var origin := global_position
	var timeline := create_tween().set_speed_scale(speed)
	timeline.tween_callback(_sound.bind("throw", speed))
	timeline.tween_method(_pose.bind(origin, landing), float(RELEASE), float(IMPACT), (IMPACT - RELEASE) / FPS)
	await timeline.finished
	_sound("blast", speed)


func dissipate(speed: float) -> void:
	var tail := create_tween().set_speed_scale(speed)
	tail.tween_method(func(f: float): frame = mini(int(f), END - 1), float(IMPACT), float(END), (END - IMPACT) / FPS)
	await tail.finished
	queue_free()


func _pose(f: float, origin: Vector3, landing: Vector3) -> void:
	frame = int(f)
	var i := frame / 3
	var pivot: Vector2 = PIVOTS[i].lerp(PIVOTS[i + 1], (frame % 3) / 3.0)
	if frame >= IMPACT:
		pivot = PIVOTS.back()
	offset = Vector2(-pivot.x, pivot.y - 200)
	var t := clampf((f - RELEASE) / 30.0, 0.0, 1.0)
	var bounce := clampf((f - 39.0) / 10.0, 0.0, 1.0)
	global_position = origin.lerp(landing, t) + Vector3.UP * (6.4 * t * (1.0 - t) + 0.14 * sin(PI * bounce))


func _sound(cue: String, speed: float) -> void:
	var player := AudioStreamPlayer.new()
	player.bus = &"Effects"
	player.stream = load("res://assets/audio/sfx/tactics/grenade_%s.ogg" % cue)
	# 爆炸与受击语音同帧，给短促的人声留出余量。
	if cue == "blast":
		player.volume_db = -6.0
	player.pitch_scale = speed
	add_child(player)
	player.play()
