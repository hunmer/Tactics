extends SceneTree

const Visual = preload("res://scripts/iso/weapon_visual.gd")
const Sheet = preload("res://scripts/characters/free_character_sheet.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _run() -> void:
	var paths = preload("res://scripts/studio/archive_paths.gd")
	var sync = preload("res://scripts/studio/studio_local_sync.gd").new(paths.source_path("game_data"))
	var loaded: Dictionary = sync.load_project(paths.BUILTIN_PROJECT_ID, "live")
	_check(loaded.ok, loaded.get("error", "Live campaign unavailable"))
	if not loaded.ok:
		quit(1)
		return
	var result: Dictionary = sync.load_level(loaded, "campaign/levels/1.json")
	_check(result.ok, result.get("error", "Live level unavailable"))
	if not result.ok:
		quit(1)
		return
	var chapter: Dictionary = result.chapter
	_check_grips(chapter.user_assets)
	_check_idle_mask()
	_check_mounted(chapter)
	_check_cavalry(chapter)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position.z = 5
	var board := IsoBoard.new()
	root.add_child(board)
	for prof: Dictionary in ProfessionData.PROFESSION_LIST:
		var unit := UnitFactory.create_random_unit(&"test", "Test", &"player", 1, Vector2i.ZERO, prof)
		unit.characterId = &"hero"
		unit.jobOutfit = true
		var map_sprite := UnitSprite3D.new()
		board.add_child(map_sprite)
		map_sprite.weapon_chapter = chapter
		map_sprite.setup(unit, board)
		var map_weapon := map_sprite._held
		_check(map_weapon != null and map_weapon.visible, "%s 开场持武器" % prof.id)
		for direction in 8:
			var facing := Vector3.BACK.rotated(Vector3.UP, board.camera.rotation.y + direction * PI / 4.0)
			map_sprite.set_pose(&"idle", facing)
			_check(map_weapon.visible and map_weapon.texture.get_image().get_used_rect().has_area(), "%s 地图朝向 %d" % [prof.id, direction])
			var held_texture := map_weapon.texture
			map_sprite.set_pose(&"run", facing)
			map_sprite._process(0.1)
			_check(map_weapon.visible and map_weapon.texture != held_texture and map_weapon.texture.get_image().get_used_rect().has_area()
				and map_weapon.flip_h == map_sprite.portrait.flip_h, "%s 移动背武器 %d" % [prof.id, direction])
			map_sprite.set_pose(&"idle", facing)
			_check(map_weapon.texture == held_texture, "%s 停步恢复持武器 %d" % [prof.id, direction])
		if prof.id == &"swordsman":
			board.camera.snap_to_angle(0)
			for facing in [Vector3.LEFT, Vector3.RIGHT]:
				map_sprite.set_pose(&"hurt", facing)
				map_sprite._process(0.08)
				_check(map_sprite.portrait.flip_h == (facing == Vector3.LEFT)
					and map_sprite._diagonal_cell == 14, "地图横向受击朝向攻击者 %s" % facing)
			board.camera.reset_rotation(false)
		for pose in [&"idle", &"run", &"hurt", &"attack", &"idle"]:
			map_sprite.set_pose(pose)
			map_sprite._process(0.0)
			_check(map_sprite._held == map_weapon and map_weapon.visible == (pose in [&"idle", &"run", &"attack"]), "%s map %s" % [prof.id, pose])
		var sprite := UnitSprite3D.new()
		root.add_child(sprite)
		var id := Visual.weapon_id(unit)
		var spec: Dictionary = chapter.user_assets.get("weapon_" + id, {}).get("weapon", {})
		_check(not spec.is_empty(), "%s implicit weapon dependency" % prof.id)
		sprite.copy_battle_visual(map_sprite)
		sprite.setup_stage(unit, camera, Vector3.RIGHT, chapter)
		var actor := sprite.portrait
		var layer := actor.get_node_or_null("HeldWeapon") as Sprite3D
		_check(layer != null and layer.texture != null, "%s idle weapon" % prof.id)
		if layer == null:
			sprite.free()
			map_sprite.free()
			continue
		_check(sprite._held.equipment.get("action") == spec.get("action"), "Live action for " + id)
		sprite.set_pose(&"idle")
		var first := layer.texture
		if not sprite.is_riding():
			for i in 7:
				sprite._pose_elapsed = (i + 0.1) / sprite._diagonal_clip.z
				sprite._process(0.0)
				var image := layer.texture.get_image()
				_check(actor.texture == Sheet.Outfits.frame(Sheet.look_for_unit(unit), "idle_se", i), "待机身体 %s %d" % [id, i])
				if i in [2, 4]:
					_check(image.get_data() != first.get_image().get_data(), "待机武器随动 %s %d" % [id, i])
				if i == 6:
					_check(first == layer.texture, "待机循环 " + id)
		var original := actor.pixel_size
		sprite.set_pose(&"attack")
		for i in 16:
			sprite.set_attack_frame(i)
			_check(is_equal_approx(actor.pixel_size, original) and is_equal_approx(layer.pixel_size, original)
				and actor.offset == Vector2(0, -3) and layer.offset == actor.offset, "%s 攻击比例与脚底对齐 %d" % [id, i])
			if i == sprite.attack_impact():
				_check(sprite._held._fx != null and sprite._held._fx.visible and not sprite._held._fx.flip_h and sprite._held._fx.frame == 2, "命中特效 " + id)
				_check(sprite._held._audio != null and sprite._held._audio.stream != null, "出手音效 " + id)
			var expected := Sheet.Outfits.frame(Sheet.look_for_unit(unit), spec.action, i)
			_check(actor.texture == expected and expected.get_image().get_used_rect().has_area(), "%s frame %d" % [prof.id, i])
			_check(not actor.flip_h and not layer.flip_h, "right-facing attack")
			_check(layer.visible and layer.texture.get_image().get_used_rect().has_area(), "%s weapon %d" % [prof.id, i])
		sprite._stage_visual_facing = Vector3.LEFT
		sprite.set_attack_frame(sprite.attack_impact())
		_check(actor.flip_h and layer.flip_h and sprite._held._fx.flip_h, "向左攻击时角色、武器和特效同步 " + id)
		sprite.set_pose(&"idle")
		if not sprite.is_riding():
			_check(actor.flip_h and layer.flip_h, "镜像收招 " + id)
			if float(sprite._held.equipment.track.bakedFrames[0].x) < 32.0:
				var shift := layer.texture.get_image().get_used_rect().position.x - first.get_image().get_used_rect().position.x
				_check(shift > 8, "右侧收招后武器应随镜像移至画面左手 " + id)
				if spec.action == "sword_slash":
					var blade := layer.texture.get_image()
					blade.flip_x()
					var grip := Visual.idle_grip(sprite._held.equipment.look, false, true, 0)
					var tip := blade.get_used_rect().position.y
					_check(blade.get_region(Rect2i(0, tip, blade.get_width(), 3)).get_used_rect().end.x < blade.get_width() / 2.0 + 32 - grip.x, "右侧待机剑尖朝左 " + id)
			else:
				_check(layer.texture == first, "已在目标手的武器保持原位 " + id)
		_check(is_equal_approx(actor.pixel_size, original) and actor.offset == Vector2.ZERO, "reset attack pose")
		sprite.free()
		_check(map_sprite._held == map_weapon and map_weapon.visible, "%s after stage" % prof.id)
		if prof.id == &"swordsman":
			unit.erase("weaponBag")
			unit.erase("equipment")
			unit.weapon = {"type": "bow"}
			map_sprite.update_state()
			_check(map_sprite._held.equipment.action == "bow_shoot" and map_sprite._held.visible, "地图待机换弓")
			_check(map_sprite.portrait.get_node("HeldWeapon") == map_sprite._held, "换武器清理旧图层")
		map_sprite.free()
	# 原外观切到 Studio 素材，保留装备类型和数值。直接跨过音效帧。
	var snapshot: Dictionary = chapter.user_assets.duplicate(true)
	var test_chapter := chapter.duplicate()
	test_chapter.user_assets = snapshot
	var weapon: Dictionary = snapshot.weapon_iron_sword.weapon
	var unit := {"weapon": {"type": "sword"}}
	var count := 0
	for key: String in snapshot:
		if not key.begins_with("weapon_studio_"):
			continue
		count += 1
		weapon.appearance = key.trim_prefix("weapon_")
		var data := Visual.resolve(unit, test_chapter)
		_check(data.get("id") == weapon.appearance, "实战外观 " + key)
		if data.is_empty():
			continue
		var actor := Sprite3D.new()
		root.add_child(actor)
		actor.texture = ImageTexture.create_from_image(Image.create(64, 64, false, Image.FORMAT_RGBA8))
		var held := Visual.new()
		held.setup(data, actor)
		held.sync(actor, &"attack", 0)
		held.sync(actor, &"attack", held.impact + 1)
		_check(held._fx != null and held._fx.visible and held._fx.frame == 3, "特效帧 " + key)
		_check(held._audio != null and held._audio.stream != null and held._audio.bus == &"Effects", "音效帧 " + key)
		held.sync(actor, &"idle", 0)
		_check(held._fx != null and not held._fx.visible, "收招清理 " + key)
		actor.free()
	_check(count == 27, "Studio 武器数量")
	board.free()
	camera.free()
	print("weapon_equip checks failed: ", failures)
	quit(1 if failures else 0)


## 握点附近必须存在角色像素，防止换装动作替换后武器悬空。
func _check_grips(assets: Dictionary) -> void:
	var looks: Array = Sheet.Outfits.JOBS.keys().map(func(job): return "hero@" + job)
	for actor in Sheet.registry().characters:
		looks.append(actor)
	for look in looks:
		for action in ["idle_se", "idle_ne"]:
			for i in 6:
				var body := Sheet.Outfits.frame(look, action, i).get_image()
				for far in [false, true]:
					var pos := Vector2i(Visual.idle_grip(look, action == "idle_ne", far, i))
					var patch := body.get_region(Rect2i(pos - Vector2i.ONE, Vector2i(2, 2)))
					_check(patch.get_used_rect().has_area(), "%s %s %d %s 握点悬空" % [look, action, i, pos])
	for actor in Sheet.registry().characters:
		for asset: Dictionary in assets.values():
			if asset.get("kind") != "weapon" or not asset.has("weapon"):
				continue
			var spec: Dictionary = asset.weapon
			var track := Visual.attack_track(spec, actor)
			for i in 16:
				var pose: Dictionary = track.bakedFrames[i]
				var tile := Sheet.Outfits.frame(actor, spec.action, i)
				var hand := Rect2i(int(pose.x) - 2, int(pose.y) - 2, 4, 4)
				var patch := tile.get_image().get_region(hand)
				_check(patch.get_used_rect().has_area(), "%s %s F%d 握点悬空" % [actor, asset.id, i])


func _check_idle_mask() -> void:
	var body := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	body.fill(Color.WHITE)
	var blade := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	blade.fill(Color.RED)
	var pose := {"x": 26, "y": 49, "rot": 0, "scale": 1, "flipX": false, "flipY": false, "zOrder": "front"}
	var data := {"image": blade, "pivot": Vector2(6, 6), "look": "hero",
		"track": {"bakedFrames": [pose], "masks": {"0": [[26, 49]]}}}
	# 第 4 帧握点 (26,50)，只遮住配置的像素，旧握点仍绘制武器。
	var front := Visual.render_layer(data, body, 4, false, Vector2.ZERO, "idle_se")
	_check(front.get_pixel(58, 82).a == 0 and front.get_pixel(58, 81) == Color.RED, "待机握点遮罩")
	var other := Visual.render_layer(data, body, 4, false, Vector2.ZERO, "idle_se", true)
	_check(other.get_used_rect() == Rect2i(65, 75, 12, 12) and other.get_pixel(71, 81).a == 0, "换手后握点和手指遮罩同步")
	pose.zOrder = "behind"
	body.set_pixel(26, 49, Color.TRANSPARENT)
	var back := Visual.render_layer(data, body, 4, false, Vector2.ZERO, "idle_se")
	_check(back.get_used_rect() == Rect2i(58, 81, 1, 1), "后层武器只透过角色透明像素")


func _check_cavalry(chapter: Dictionary) -> void:
	const Resolver := preload("res://scripts/studio/seed_content_resolver.gd")
	var atlas := AtlasTexture.new()
	atlas.atlas = Resolver.load_texture("res://assets/characters/unit_imperial_cavalry/sheet.webp")
	atlas.region = Rect2(0, 0, 64, 64)
	var actions := {}
	const STARTS := {"idle_down": 78, "idle_left": 84, "idle_up": 90, "idle_se": 30, "idle_ne": 96}
	for key in STARTS:
		var start: int = STARTS[key]
		actions[key] = {"frames": PackedInt32Array(range(start, start + 6)), "fps": 5}
	actions.run_left = {"frames": PackedInt32Array(range(48, 54) + range(150, 156)), "fps": 20}
	actions.walk_left = {"frames": PackedInt32Array(range(66, 72) + range(108, 114)), "fps": 12}
	var unit := UnitFactory.create_random_unit(&"cavalry", "帝国重骑", &"enemy", 1, Vector2i.ZERO, ProfessionData.get_profession(&"lancer"))
	unit.assetId = &"unit_imperial_cavalry"
	unit.weaponBag = []
	WeaponData.add_weapon(unit, &"ironLance")
	var actor := UnitSprite3D.new()
	var camera := Camera3D.new()
	root.add_child(camera)
	root.add_child(actor)
	camera.position.z = 5
	actor.set_studio_frame({"texture": atlas, "cols": 6, "frame_count": 186, "actions": actions})
	actor.setup_stage(unit, camera, Vector3.ZERO, chapter)
	for facing in [Vector3.LEFT, Vector3.RIGHT, Vector3.BACK, Vector3.FORWARD,
			Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, -1)]:
		actor.set_pose(&"idle", facing)
		for i in 6:
			actor._process(0.2)
			var held := actor._held
			var image := held.texture.get_image()
			var box := image.get_used_rect()
			_check(held.visible and held.flip_h == actor.portrait.flip_h and box.has_area()
				and box.position.y < 32 + 25, "帝国重骑待机枪尖应高于手部 %s %d" % [facing, i])
			if facing.z == 0:
				_check(box.position.x < 32 + 16 and image.get_pixel(32 + 29, 32 + 37).a == 0.0
					and image.get_region(Rect2i(32 + 24, 32 + 32, 4, 4)).get_used_rect().has_area(),
					"重骑侧身枪杆应从手中向前伸出")
	for walk in [false, true]:
		actor.strolling = walk
		for facing in [Vector3.LEFT, Vector3.RIGHT]:
			actor.set_pose(&"idle", facing)
			var idle := actor._held.texture.get_image().get_data()
			actor.set_pose(&"run", facing)
			for i in 12:
				var image := actor._held.texture.get_image()
				var y := actor.portrait.texture.get_image().get_used_rect().position.y + (21 if walk else 20)
				var x := 29 if walk else 26
				_check(actor._held.flip_h == actor.portrait.flip_h and image.get_pixel(32 + x, 32 + y).a == 0.0
					and image.get_region(Rect2i(32 + x - 5, 32 + y - 5, 4, 4)).get_used_rect().has_area(),
					"重骑移动枪杆随手起伏 %s %s %d" % [walk, facing, i])
				actor._process(1.0 / (12 if walk else 20))
			actor.set_pose(&"idle", facing)
			_check(actor._held.texture.get_image().get_data() == idle, "重骑停步恢复握点")
	actor.free()
	camera.free()


func _check_mounted(chapter: Dictionary) -> void:
	var rider := UnitFactory.create_random_unit(&"mounted", "主角", &"player", 1, Vector2i.ZERO, ProfessionData.get_profession(&"swordsman"))
	rider.characterId = &"hero"
	rider.weaponBag = []
	for id in WeaponData.WEAPONS:
		WeaponData.add_weapon(rider, id)
	for mount in ["horse09", "wyvern03"]:
		rider.mountId = mount
		for id in WeaponData.WEAPONS:
			var kind: StringName = WeaponData.WEAPONS[id].type
			var legal: bool = kind == &"lance" or (mount == "horse09" and kind == &"sword")
			_check(WeaponData.can_wield(rider, id) == legal, mount + " 初始武器/背包 " + String(id))
			_check(EquipmentData.can_equip(rider, id).ok == legal, mount + " 装备 " + String(id))
		for slot in rider.weaponBag.size():
			var id: StringName = rider.weaponBag[slot].id
			rider.weaponSlot = slot
			var legal := WeaponData.can_wield(rider, id)
			_check((WeaponData.remaining(rider) > 0) == legal, "指定背包槽遵守骑乘限制")
			if not legal:
				continue
			var held := Visual.new()
			held.equipment = Visual.resolve(rider, chapter)
			var action := held.mounted_action(mount)
			var expected := "wyvern_lance" if mount == "wyvern03" else "horse_" + String(WeaponData.WEAPONS[id].type)
			_check(action == expected, "按坐骑与武器类型选动作")
			var track := held.mounted_track(action)
			_check(track.get("bakedFrames", []).size() == 16, "骑乘轨迹帧数 " + expected)
			held.equipment.tracks = {action: track.duplicate(true)}
			held.equipment.tracks[action].bakedFrames[0].x = 11
			_check(held.mounted_track(action).bakedFrames[0].x == 11 and track.bakedFrames[0].x != 11, "编辑轨迹覆盖内置且不污染默认值")
			held.free()
			_check_mounted_size(rider, chapter)
		rider.erase("weaponSlot")
	_check(WeaponData.active_type(rider) == &"lance", "飞龙从背包选枪")
	rider.mountedMoveType = &"flying"
	_check(WeaponData.active_type(rider) == &"sword" and not WeaponData.can_wield(rider, &"ironLance"), "下龙恢复徒步授权")


func _check_mounted_size(rider: Dictionary, chapter: Dictionary) -> void:
	var sprite := UnitSprite3D.new()
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position.z = 5
	root.add_child(sprite)
	sprite.setup_stage(rider, camera, Vector3.RIGHT, chapter)
	sprite.set_pose(&"idle")
	var actor := sprite.portrait
	var idle_pixel := actor.pixel_size
	var idle := actor.texture.get_image().get_used_rect()
	if rider.mountId == "horse09":
		sprite.set_pose(&"run", Vector3.RIGHT)
		var start := sprite._held.texture.get_image().get_used_rect()
		sprite._process(0.31)
		var low := sprite._held.texture.get_image().get_used_rect()
		_check(start.has_area() and low.position.y == start.position.y + 4, "战马奔跑第七帧握点随骑手下移")
		sprite.set_pose(&"idle")
	sprite.set_pose(&"attack")
	var strike_pixel := actor.pixel_size
	var held := sprite._held
	var track := held.mounted_track(held.mounted_action(rider.mountId))
	for i in 16:
		sprite.set_attack_frame(i)
		_check(is_equal_approx(actor.pixel_size, strike_pixel), "攻击中倍率固定")
		_check((actor.offset * actor.pixel_size).is_equal_approx(sprite._held.offset * sprite._held.pixel_size), "骑手和武器偏移一致")
		# 避开手指遮罩，在握点向武器尖端延伸 6 像素处检查实际图层。
		var pose: Dictionary = track.bakedFrames[i]
		var blade := Vector2(pose.x, pose.y) + Vector2.UP.rotated(deg_to_rad(pose.rot)) * 6.0
		var sample := Rect2i(Vector2i(blade) + Vector2i(32, 32) - Vector2i.ONE, Vector2i(3, 3))
		_check(held.visible and held.flip_h == actor.flip_h and held.texture.get_image().get_region(sample).get_used_rect().has_area(),
			"骑战武器应从手中沿轨迹伸出 %s %d" % [held.mounted_action(rider.mountId), i])
		if i in [0, 15]:
			var rect := actor.texture.get_image().get_used_rect()
			var ratio := Vector2(rect.size) * strike_pixel / (Vector2(idle.size) * idle_pixel)
			_check(ratio.x > 0.87 and ratio.x < 1.13 and ratio.y > 0.87 and ratio.y < 1.13, "骑战体型 %s %s" % [rider.mountId, ratio])
			var feet := (rect.end.y - 64 - actor.offset.y) * strike_pixel / idle_pixel
			_check(absf(feet - (idle.end.y - 64)) < 3, "骑战落脚线 " + rider.mountId)
	for facing in [Vector3.LEFT, Vector3.RIGHT]:
		sprite._stage_visual_facing = facing
		sprite.set_attack_frame(sprite.attack_impact())
		var fx := sprite._held._fx
		_check(fx != null and fx.visible and fx.flip_h == (facing == Vector3.LEFT),
			"骑战特效沿出手方向 %s %s" % [rider.mountId, facing])
	sprite.set_pose(&"idle")
	_check(actor.offset == Vector2.ZERO and is_equal_approx(actor.pixel_size, idle_pixel), "收招还原待机尺寸")
	sprite.free()
	camera.free()
