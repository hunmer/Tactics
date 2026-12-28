## Pixel-space equipment overlay. Keep combat stats, source atlas and its normal map intact.
extends Sprite3D

const Seed = preload("res://scripts/studio/seed_content_pack.gd")
const Resolver = preload("res://scripts/studio/seed_content_resolver.gd")
static var _media := {}
var _fx: Sprite3D
var _last_frame := -1
var _audio: AudioStreamPlayer

const BY_TYPE := {
	"sword": "iron_sword", "lance": "iron_lance", "axe": "battle_axe",
	"bow": "longbow", "staff": "magic_staff", "anima": "magic_staff", "dark": "magic_staff",
}
const IMPACT := {"axe_sweep": 10, "hammer_slam": 10, "bow_shoot": 12,
	"staff_cast": 10, "greatsword_cleave": 3, "shield_bash": 10}
static var _defaults: Dictionary = {}
static var _mounted_tracks := {}
const MOUNT_IMPACT := 10
var equipment: Dictionary
var impact := 6
var _cache := {}
var _last_key := ""

static func weapon_id(unit: Dictionary) -> String:
	var job := StringName(unit.get(&"classId", &""))
	var weapon := WeaponData.unit_weapon(unit)
	var explicit := String(weapon.get("assetId", weapon.get("id", "")))
	if explicit.begins_with("weapon_") and explicit.is_valid_identifier():
		return explicit.trim_prefix("weapon_")
	var kind := String(weapon.get(&"type", ProfessionData.get_profession(job).get(&"weaponType", "")))
	if job == &"assassin" and kind == "sword":
		return "dagger"
	return BY_TYPE.get(kind, "")


static func resolve(unit: Dictionary, chapter: Dictionary) -> Dictionary:
	if not WeaponData.form_allows(unit, WeaponData.active_type(unit)):
		return {}
	var id := weapon_id(unit)
	if id.is_empty():
		return {}
	var snapshot: Dictionary = chapter.get("user_assets", {})
	var descriptor: Dictionary = snapshot.get("weapon_" + id, {})
	if _defaults.is_empty():
		var path := Seed.readable_path("weapons/catalog.json")
		if not path.is_empty():
			_defaults = JSON.parse_string(FileAccess.get_file_as_string(path))
	var appearance := String(descriptor.get("weapon", {}).get("appearance", ""))
	if _defaults.has(appearance):
		id = appearance
		descriptor = snapshot.get("weapon_" + id, {})
	var image: Image
	if descriptor.get("kind") == "weapon":
		var loaded := StudioUnitVisual.load_blob_image(chapter.get("studio_asset_root", ""),
			descriptor.get("sha256", ""), chapter.get("studio_blob_root", ""))
		if loaded.get("ok", false):
			image = loaded.image
	if image == null:
		if not _defaults.has(id):
			return {}
		descriptor = _defaults.get(id, {})
		var source := Seed.readable_path("weapons/" + id + ".webp")
		if source.is_empty():
			return {}
		image = Image.new()
		if image.load_webp_from_buffer(FileAccess.get_file_as_bytes(source)) != OK:
			return {}
	var spec: Dictionary = descriptor.get("weapon", {})
	var action := String(spec.get("action", ""))
	var look := FreeCharacterSheet.look_for_unit(unit)
	var track := attack_track(spec, look)
	if track.get("bakedFrames", []).size() != 16 or spec.get("pivot", []).size() != 2:
		return {}
	return {"id": id, "action": action, "kind": String(WeaponData.active_type(unit)), "tracks": spec.tracks, "image": image, "track": track, "look": String(look),
		"cue": spec.get("cue", _defaults.get(id, {}).get("weapon", {}).get("cue", {})),
		"pivot": Vector2(spec.pivot[0], spec.pivot[1])}


## 职业套装采用主角身体。部分近战动作的原装角色有独立手位和挥击时序。
static func attack_track(spec: Dictionary, look: StringName) -> Dictionary:
	var action := String(spec.get("action", ""))
	var tracks: Dictionary = spec.get("tracks", {})
	if look != &"hero" and not String(look).contains("@") and FreeCharacterSheet.layered(look):
		return tracks.get(action + "_cast", tracks.get(action, {}))
	return tracks.get(action, {})


func mounted_action(mount: String) -> String:
	if mount.is_empty():
		return ""
	var kind := String(equipment.get("kind", ""))
	if mount.begins_with("horse") and kind in ["sword", "lance"]:
		return "horse_" + kind
	return "wyvern_lance" if mount.begins_with("wyvern") and kind == "lance" else ""


func mounted_track(action: String) -> Dictionary:
	var custom: Dictionary = equipment.get("tracks", {}).get(action, {})
	if custom.get("bakedFrames", []).size() == 16:
		return custom
	if _mounted_tracks.is_empty():
		var path := Seed.readable_path("weapons/mounted.json")
		if not path.is_empty():
			_mounted_tracks = JSON.parse_string(FileAccess.get_file_as_string(path))
	return _mounted_tracks.get(action, {})


# 六帧兵种图的前手握点，统一换算到向右的 64px 武器坐标。
const ARCHER_GRIPS := {
	"unit_crossbowman": [Vector2i(37, 49), Vector2i(30, 49), Vector2i(42, 47), Vector2i(56, 46), Vector2i(55, 46), Vector2i(54, 46)],
	"unit_elf_archer": [Vector2i(39, 48), Vector2i(35, 48), Vector2i(44, 45), Vector2i(53, 45), Vector2i(52, 44), Vector2i(52, 44)],
}
var attack_facing := CharacterSheet.FOOT_ATTACK_FACING
var bow_columns: Array[int] = []


func bind_archer(asset: String) -> void:
	if equipment.action != "bow_shoot" or not ARCHER_GRIPS.has(asset):
		return
	var crossbow := asset == "unit_crossbowman"
	if crossbow:
		attack_facing = CharacterSheet.Facing.LEFT
	# 跳过弓弩手的跃起出拳，举弓、稳住前手、松弦后收弓。
	bow_columns = [0, 0, 0, 2, 3, 3, 3, 3, 4, 5, 5, 5, 3, 2, 0, 0]
	if crossbow:
		bow_columns[3] = 0
		bow_columns[13] = 0
	var poses: Array = equipment.track.bakedFrames.duplicate(true)
	for i in bow_columns.size():
		var hand: Vector2i = ARCHER_GRIPS[asset][bow_columns[i]]
		poses[i].x = hand.x
		poses[i].y = hand.y
		poses[i].rot = 0 if bow_columns[i] >= 3 else poses[i].rot
	# 目录轨迹由所有单位共享，不能原地修改。
	equipment.track = {"bakedFrames": poses, "archer": true}


func setup(data: Dictionary, actor: Sprite3D) -> void:
	equipment = data
	impact = clampi(int(data.cue.get("frame", IMPACT.get(data.action, 6))), 1, 14)
	name = "HeldWeapon"
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	render_priority = 1
	shaded = actor.shaded
	actor.add_child(self)


func sync(actor: Sprite3D, pose: StringName, frame: int, mount := "", idle := "", direction := 0, face_left := false) -> void:
	if pose != &"attack":
		_last_frame = -1
		if _fx != null:
			_fx.hide()
	visible = pose in [&"idle", &"run", &"attack"] and actor.texture != null
	if not visible:
		return
	# 武器握点和遮罩仍以 64px 为基准，只缩放遮挡采样，不修改角色纹理。
	pixel_size = actor.pixel_size * actor.texture.get_width() / 64.0
	offset = actor.offset * (actor.pixel_size / pixel_size)
	flip_h = actor.flip_h
	modulate = actor.modulate
	var attacking := pose == &"attack"
	var mounted := attacking and not mount.is_empty()
	# 侧身待机原图朝左，背向时左右手互换；遮罩与武器一同镜像。
	var action := mounted_action(mount) if mounted else ""
	var ride_track := mounted_track(action) if not action.is_empty() else {}
	if attacking:
		# 从角色还原屏幕朝向，握点轨迹和特效各按自己的原图判断镜像。
		var source := CharacterSheet.MOUNT_ATTACK_FACING if mounted else attack_facing
		var dx := -source if actor.flip_h else source
		var track_facing := CharacterSheet.Facing.RIGHT if ride_track.is_empty() else CharacterSheet.Facing.LEFT
		flip_h = CharacterSheet.needs_flip(dx, track_facing)
		if not equipment.cue.is_empty():
			_sync_cue(frame, mount, ride_track, CharacterSheet.needs_flip(dx, CharacterSheet.FX_FACING))
	elif idle in ["idle_sw", "idle_back"] or (idle in ["ride", "gallop"] and direction > 4):
		flip_h = not actor.flip_h
	var region := (actor.texture as AtlasTexture).region if actor.texture is AtlasTexture else Rect2()
	var use_far_hand := face_left and float(equipment.track.bakedFrames[0].x) < 32.0
	var key := "%s:%s:%s:%d:%s:%d" % [pose, idle, use_far_hand, frame if attacking or not idle.is_empty() else 0, region.position, actor.texture.get_instance_id()]
	if idle == "back":
		key += ":%d" % direction
	if key == _last_key:
		return
	_last_key = key
	if not _cache.has(key):
		var body := CharacterSheet.frame_mask(actor.texture)
		if body != null and body.get_size() == Vector2i(128, 128):
			body.resize(64, 64, Image.INTERPOLATE_NEAREST)
		if body == null or body.get_size() != Vector2i(64, 64):
			visible = false
			return
		var grip := Vector2.ZERO
		if flip_h != actor.flip_h:
			body.flip_x()
		var data := equipment
		if not ride_track.is_empty():
			data = equipment.duplicate()
			data.track = ride_track
			data.shaft_scale = 0.6 if action.ends_with("_lance") else 1.0
		elif mounted:
			grip = _mounted_grip(frame, mount)
		elif idle in ["ride", "gallop"]:
			var column := int(region.position.x / 128)
			grip = _rider_grip(mount, direction, column, idle == "gallop", pose == &"run")
			if pose == &"run" and not mount.begins_with("horse"):
				# 飞行帧的骑手比地面待机高 6～10 个武器像素。
				grip.y -= [6, 6, 7, 8, 9, 9, 10, 10, 10, 10, 8, 7][column]
		if idle == "back":
			_cache[key] = ImageTexture.create_from_image(_back_layer(equipment, body, direction, not mount.is_empty()))
		else:
			_cache[key] = ImageTexture.create_from_image(render_layer(data, body, frame, attacking, grip, idle, use_far_hand))
	texture = _cache[key]


# 64px 待机图中左右两只手的中心。职业装共用主角骨架，原装角色有独立手位。
const IDLE_HANDS := {
	"hero": Vector4i(25, 49, 39, 48),
	"best_friend": Vector4i(24, 49, 37, 49),
	"elf_companion": Vector4i(28, 50, 40, 49),
	"knight_officer": Vector4i(25, 49, 37, 48),
	"mercenary": Vector4i(26, 51, 39, 49),
	"pegasus": Vector4i(25, 50, 39, 48),
	"priest": Vector4i(24, 50, 38, 49),
	"hierarch": Vector4i(26, 49, 40, 48),
	"emperor": Vector4i(26, 49, 39, 49),
	"ash_berserker": Vector4i(24, 50, 39, 49),
	"young_crusader": Vector4i(27, 50, 40, 48),
	"thief": Vector4i(25, 50, 38, 49),
	"imperial_friend": Vector4i(26, 49, 40, 49),
	"mystery_merchant": Vector4i(26, 50, 38, 49),
	"veteran_shieldbearer": Vector4i(24, 49, 39, 48),
	"hero_brother": Vector4i(26, 49, 40, 48),
}
const IDLE_SWAY := [0, -1, -1, 0, 1, 0]


# 坐骑图集八向、每向十二帧。左侧三向已镜像到右侧坐标。
const HORSE_WALK_Y := [
	[0,1,1,0,1,0,1,1,1,1,1,1], [0,0,0,-1,-1,-1,-1,0,0,-1,-1,-1],
	[0,-1,-1,-1,-2,-2,-1,0,0,-1,-2,-2], [0,0,1,0,-1,-1,0,1,1,0,-1,-1],
	[0,0,0,0,-1,0,1,0,0,0,-1,0],
]
const HORSE_GALLOP_Y := [
	[0,0,0,1,1,1,3,3,1,-1,-2,-2], [0,0,1,2,2,2,4,4,3,1,0,-1],
	[0,1,1,2,2,4,4,4,4,1,0,0], [0,0,0,1,0,1,2,3,1,0,0,0],
	[0,1,1,2,3,5,6,7,6,3,0,-1],
]


static func preview_layer(data: Dictionary, texture: Texture2D, frame: int, mount: String) -> Image:
	var body := CharacterSheet.frame_mask(texture)
	if mount.is_empty():
		return render_layer(data, body, frame, false, Vector2.ZERO, "idle_front")
	body.resize(64, 64, Image.INTERPOLATE_NEAREST)
	return render_layer(data, body, frame, false, _rider_grip(mount, 1, frame, false, false), "ride")


static func _rider_grip(mount: String, direction: int, frame: int, gallop: bool, moving: bool) -> Vector2:
	var side := mini(direction, 8 - direction)
	if mount == "pegasus":
		var seat: Vector2 = [Vector2(23, 30), Vector2(34, 30), Vector2(37, 30), Vector2(38, 28), Vector2(24, 29)][side]
		return seat + Vector2(0, preload("res://scripts/characters/riding_frames.gd").PEGASUS_BOB[frame])
	if mount.begins_with("horse"):
		if gallop:
			var hand: Vector2 = [Vector2(26, 29), Vector2(39, 28), Vector2(39, 30), Vector2(40, 28), Vector2(25, 26)][side]
			return hand + Vector2(0, HORSE_GALLOP_Y[side][frame])
		var seat: Vector2 = [Vector2(25, 32), Vector2(34, 31), Vector2(38, 32), Vector2(38, 29), Vector2(25, 30)][side]
		return seat + Vector2(0, HORSE_WALK_Y[side][frame] if moving else 0)
	var grip: Vector2 = [Vector2(25, 36), Vector2(34, 31), Vector2(39, 33), Vector2(39, 30), Vector2(25, 31)][side]
	if side == 1 and frame == 5:
		grip.y -= 1
	elif side >= 3:
		grip.y += [0, 0, -1, -1, -1, -1, 0, 1, 1, 1, 1, 1][frame]
	return grip


static func idle_grip(look: String, back: bool, far: bool, frame: int) -> Vector2:
	var hands: Vector4i = IDLE_HANDS.get(look, IDLE_HANDS.hero)
	if look.contains("@"):
		hands = Vector4i(25, 50, 39, 49)
	if back:
		hands = Vector4i(24, 49, 37, 51)
	var point := Vector2(hands.z, hands.w) if far else Vector2(hands.x, hands.y)
	var sway: int = IDLE_SWAY[frame % IDLE_SWAY.size()]
	return point + Vector2(sway if not far and not back else 0, sway)


# 帝国重骑的人马共用 64px 原帧。按未镜像的手位和枪尖角度定位，背面由披风遮挡。
# 移动帧以头盔顶端为纵向基准，跟随骑手起伏。
const CAVALRY_LANCE := {
	"cavalry_run_left": Vector3(26, 20, -48),
	"cavalry_run_se": Vector3(37, 19, 48),
	"cavalry_run_ne": Vector3(41, 17, 34),
	"cavalry_run_down": Vector3(25, 20, -20),
	"cavalry_run_up": Vector3(41, 20, 20),
	"cavalry_walk_left": Vector3(29, 21, -48),
	"cavalry_walk_se": Vector3(34, 18, 48),
	"cavalry_walk_ne": Vector3(39, 18, 34),
	"cavalry_walk_down": Vector3(25, 22, -20),
	"cavalry_walk_up": Vector3(41, 21, 20),
	"cavalry_idle_left": Vector3(29, 37, -48),
	"cavalry_idle_se": Vector3(35, 38, 48),
	"cavalry_idle_ne": Vector3(39, 34, 34),
	"cavalry_idle_down": Vector3(25, 37, -20),
	"cavalry_idle_up": Vector3(41, 35, 20),
}


## Inverse nearest-neighbour sampling matches the editor's canvas transform.
## Mask only opaque actor pixels, so a glove never cuts a hole in empty space.
static func render_layer(data: Dictionary, body: Image, frame: int, attacking: bool, grip := Vector2.ZERO, idle := "", use_far_hand := false) -> Image:
	# 角色仍按 64 像素采样，给越过角色格的枪尖和刀刃留出空间。
	const PAD := 32
	var layer := Image.create(64 + 2 * PAD, 64 + 2 * PAD, false, Image.FORMAT_RGBA8)
	var sample := frame if attacking else 0
	var tf: Dictionary = data.track.bakedFrames[sample]
	if not tf.get("visible", true):
		return layer
	var pos := Vector2(tf.x, tf.y)
	var factor := float(tf.scale)
	if CAVALRY_LANCE.has(idle):
		var hand: Vector3 = CAVALRY_LANCE[idle]
		if not idle.begins_with("cavalry_idle_"):
			hand.y += body.get_used_rect().position.y
		var placement := Transform2D(deg_to_rad(hand.z), Vector2.ONE * factor, 0, Vector2(hand.x, hand.y))
		return _draw_weapon(layer, data, body, placement, idle.ends_with("_up"), {}, true)
	var angle := float(tf.rot)
	var behind: bool = tf.zOrder == "behind"
	var tracked := not idle.is_empty()
	if tracked:
		var far := use_far_hand or pos.x >= 32
		var sway: int = IDLE_SWAY[frame % IDLE_SWAY.size()]
		match idle:
			"ride", "gallop":
				pos = grip
				factor *= 0.70
			"idle_front", "idle_back":
				pos = Vector2(41 if far else 23, 49 + sway)
				behind = behind or idle == "idle_back"
			"idle_sw":
				pos = Vector2(39 if far else 25, 50 + sway)
			_:
				pos = idle_grip(data.look, idle == "idle_ne", far, frame)
				behind = behind or (idle == "idle_ne" and not far)
		angle += sway * 3.0
	elif grip != Vector2.ZERO:
		pos = grip
		factor *= 0.70
	elif not attacking:
		# Original idle/run sprites are shorter and stand at y=63 instead of y=60.
		factor *= 0.86
		pos = Vector2(32, 63) + (pos - Vector2(29, 60)) * 0.86
		if use_far_hand:
			pos.x = 64.0 - pos.x
	# 前端遮罩坐标是角色格绝对像素，待机时随握点平移，保持手指覆盖握柄。
	var mask := {}
	var shift := Vector2i(pos - Vector2(tf.x, tf.y)) if tracked else Vector2i.ZERO
	for pair in data.track.get("masks", {}).get(str(sample), []):
		mask[Vector2i(pair[0], pair[1]) + shift] = true
	var axes := Vector2(-1 if tf.flipX else 1, -1 if tf.flipY else 1) * factor
	axes.x *= float(data.get("shaft_scale", 1.0))
	# 换手后将朝外的武器绕握点水平翻转，保持手指遮罩和已朝前的长枪不变。
	if use_far_hand and float(tf.rot) < 0.0:
		angle = -angle
		axes.x = -axes.x
	if absf(factor) < 0.01:
		return layer
	var transform := Transform2D(deg_to_rad(angle), axes, 0, pos)
	var archer := attacking and bool(data.track.get("archer", false))
	if archer and frame >= 4 and frame < int(data.cue.get("frame", 8)):
		# 扣箭时弓弦逐帧拉向脸侧，松弦帧交给飞行箭矢。
		var hand := Vector2i(pos) + Vector2i(PAD, PAD)
		var draw := mini(20, 11 + (frame - 4) * 3)
		var nock := hand - Vector2i(draw, 2)
		for tip_y in [1, data.image.get_height() - 2]:
			var tip := Vector2i(transform * (Vector2(1, tip_y) - Vector2(data.pivot))) + Vector2i(PAD, PAD)
			var steps := maxi(absi(tip.x - nock.x), absi(tip.y - nock.y))
			for step in steps:
				layer.set_pixelv(Vector2i(Vector2(nock).lerp(tip, float(step) / steps)), Color("b3a486"))
		layer.fill_rect(Rect2i(nock, Vector2i(26, 1)), Color("d5b580"))
		layer.fill_rect(Rect2i(nock + Vector2i(24, -1), Vector2i(2, 3)), Color("c5cbd0"))
	return _draw_weapon(layer, data, body, transform, behind, mask, archer or (not tracked and (not attacking or grip != Vector2.ZERO)))


# 方向 0 朝镜头，4 背向镜头。以武器中心贴背，避免长枪与短剑因握点不同而悬空。
static func _back_layer(data: Dictionary, body: Image, direction: int, riding: bool) -> Image:
	var side := mini(direction, 8 - direction)
	var sign_x := -1.0 if direction > 4 else 1.0
	var y := 28.0 if riding else 43.0
	var center := Vector2(32.0 - sign_x * [4, 6, 8, 5, 0][side], y)
	var angle: float = -sign_x * [52, 40, 22, 32, 48][side]
	var scale_factor := 0.76 if riding else 1.0
	var transform := Transform2D(deg_to_rad(angle), Vector2.ONE * scale_factor, 0, center)
	transform.origin += transform.basis_xform(Vector2(data.pivot) - Vector2(data.image.get_size()) * 0.5)
	var layer := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	return _draw_weapon(layer, data, body, transform, side <= 2, {}, false)


static func _draw_weapon(layer: Image, data: Dictionary, body: Image, placement: Transform2D, behind: bool, mask: Dictionary, cover_grip: bool) -> Image:
	const PAD := 32
	var transform := placement.affine_inverse()
	var source: Image = data.image
	var bounds := Rect2i(Vector2i.ZERO, source.get_size())
	var area := (placement * Rect2(-Vector2(data.pivot), source.get_size())).abs().grow(1)
	var body_bounds := Rect2i(Vector2i.ZERO, body.get_size())
	for y in range(maxi(-PAD, floori(area.position.y)), mini(64 + PAD, ceili(area.end.y))):
		for x in range(maxi(-PAD, floori(area.position.x)), mini(64 + PAD, ceili(area.end.x))):
			var pixel := Vector2i(x, y)
			var local := Vector2i((transform * Vector2(x + 0.5, y + 0.5) + Vector2(data.pivot)).floor())
			if not bounds.has_point(local):
				continue
			var covered := placement.origin.distance_squared_to(Vector2(pixel)) <= 4.0 if cover_grip else mask.has(pixel)
			if (behind or covered) and body_bounds.has_point(pixel) and body.get_pixel(x, y).a > 0.5:
				continue
			layer.set_pixel(x + PAD, y + PAD, source.get_pixelv(local))
	return layer


static func _mounted_grip(frame: int, mount: String) -> Vector2:
	var rise := clampf(minf(frame - 2, 12 - frame) / 3.0, 0.0, 1.0)
	return Vector2(36, 34).lerp(Vector2(31, 31), rise) if mount.begins_with("horse") or mount == "pegasus" else Vector2(39, 34).lerp(Vector2(36, 31), rise)


static func _cue_audio(sound: String) -> AudioStream:
	if not sound.is_valid_identifier():
		return null
	var path := "res://assets/weapons/sounds/" + sound + ".wav"
	if not _media.has(path):
		_media[path] = Resolver.load_audio(path)
	return _media[path]


static func _cue_texture(effect: String) -> Texture2D:
	if not effect.replace("-", "_").is_valid_identifier():
		return null
	var path := "res://assets/weapons/fx/" + effect + ".png"
	if not _media.has(path):
		_media[path] = Resolver.load_texture(path)
	return _media[path]


func prepare_cue() -> void:
	_cue_texture(equipment.cue.get("effect", ""))
	var sound := String(equipment.cue.get("sound", ""))
	_cue_audio(sound)
	if sound == "spellpulse":
		_cue_audio("manarise")


func _play_sound(sound: String, volume: float) -> void:
	if volume <= 0:
		return
	var stream := _cue_audio(sound)
	if stream == null:
		return
	if _audio == null:
		_audio = AudioStreamPlayer.new()
		_audio.bus = &"Effects"
		add_child(_audio)
	_audio.stream = stream
	_audio.volume_db = linear_to_db(volume)
	_audio.play()


func _sync_cue(frame: int, mount: String, ride_track: Dictionary, fx_flip: bool) -> void:
	var cue: Dictionary = equipment.cue
	# Tween 可能跨帧，命中停顿时又会重复同步同一帧。
	var hit := impact if ride_track.is_empty() else MOUNT_IMPACT
	var at := clampi(int(cue.get("soundFrame", impact)) + hit - impact, 0, 15)
	var sound := String(cue.get("sound", ""))
	var volume := clampf(float(cue.get("volume", 80)) / 100.0, 0, 1)
	if _last_frame < at and frame >= at:
		_play_sound(sound, volume)
	elif sound == "spellpulse" and _last_frame < maxi(0, at - 4) and frame >= maxi(0, at - 4):
		_play_sound("manarise", volume * 0.55)
	_last_frame = maxi(_last_frame, frame)
	var phase := frame - hit + 2
	var effect := String(cue.get("effect", ""))
	if phase < 0 or phase >= 6 or not effect.replace("-", "_").is_valid_identifier():
		if _fx != null:
			_fx.hide()
		return
	if _fx == null:
		var strip := _cue_texture(effect)
		if strip == null:
			return
		_fx = Sprite3D.new()
		_fx.name = "WeaponFX"
		_fx.texture = strip
		_fx.hframes = 6
		_fx.billboard = billboard
		_fx.texture_filter = texture_filter
		_fx.render_priority = 2
		add_child(_fx)
	var index := mini(frame, hit)
	var pose: Dictionary = equipment.track.bakedFrames[index] if ride_track.is_empty() else ride_track.bakedFrames[index]
	if not ride_track.is_empty():
		mount = ""
	var grip := Vector2(pose.x, pose.y) if mount.is_empty() else _mounted_grip(index, mount)
	var bow: bool = equipment.action == "bow_shoot"
	var angle := deg_to_rad(float(pose.rot) - (0.0 if bow else 90.0))
	var reach := 2.0 if bow else (float(equipment.pivot.y) - 1.0) * float(pose.scale)
	var tip := grip + Vector2.from_angle(angle) * reach * (1.0 if mount.is_empty() else 0.7)
	# 骑战专用轨迹向左，特效和偏移以向右出手为基准。武器尖端仍跟随轨迹。
	var delta := tip - Vector2(32, 32)
	var factor := clampf(float(cue.scale) / 100.0, 0.1, 3.0)
	var tip_offset := Vector2(-delta.x if flip_h else delta.x, -delta.y)
	_fx.offset = (offset + tip_offset + Vector2(-cue.x if fx_flip else cue.x, -cue.y)) / factor
	_fx.pixel_size = pixel_size * factor
	_fx.flip_h = fx_flip
	_fx.frame = phase
	_fx.modulate = modulate
	_fx.show()
