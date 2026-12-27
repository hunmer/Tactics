extends SceneTree

const Riding = preload("res://scripts/characters/riding_frames.gd")
const Wardrobe = preload("res://ui/srpg/wardrobe_dialog.gd")
var failed := false


func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true


func _initialize() -> void:
	call_deferred("_run")


func _check_attacks(actor: String) -> void:
	for strike: String in ["horse_sword", "horse_lance", "wyvern_lance"]:
		var mount := "horse09" if strike.begins_with("horse") else "wyvern03"
		var key := actor + "_" + strike
		var rider := Riding._layer(key)
		if rider == null or rider.get_size() != Vector2i(2048, 128):
			check(false, "骑战帧条缺失或尺寸错误 " + key)
			continue
		var expected := Riding._layer("special_" + mount).get_region(Rect2i(0, 0, 2048, 128))
		expected.blend_rect(rider, Rect2i(0, 0, 2048, 128), Vector2i.ZERO)
		for i in 16:
			var rect := Rect2i(i * 128, 0, 128, 128)
			var frame := Riding.special_frame(actor, mount, Riding.Special.ATTACK, i, strike)
			check(rider.get_region(rect).get_used_rect().has_area(), "骑手空帧 %s %d" % [key, i])
			check(frame != null and frame.get_image().get_data() == expected.get_region(rect).get_data(),
				"骑战合成 %s %d" % [key, i])
		var dressed := Riding._special_strip(actor + "@paladin", mount, Riding.Special.ATTACK, strike)
		check(dressed != null and dressed.get_data() == expected.get_data(), "职业装攻击重复叠层 " + key)


func _run() -> void:
	var actors: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/riding_frames.json")).actors
	check(actors.has("hero"), "缺少主角")
	check(Riding.selected({classId = "knight", mountId = "horse"}) == "", "NPC 职业误匹配")
	check(Riding.selected({characterId = "hero", mountId = "ship"}) == "", "无效坐骑")
	var pegasus := Riding._layer("pegasus")
	for gait in [2, 3]:
		for facing in 8:
			var strip := Riding.compose("hero@pegasusKnight", gait, facing, "pegasus")
			var y: int = ((gait - 2) * 8 + facing) * 384
			var mount := pegasus.get_region(Rect2i(0, y, 1536, 128))
			var mask := pegasus.get_region(Rect2i(0, y + 128, 1536, 128))
			var original := strip.get_data()
			check(original != mount.get_data(), "天马骑士应可见")
			# 侧向上拍首帧的近翼穿过骑手肩部，不能只遮腿。
			if gait == 3 and facing in [2, 6]:
				check(mask.get_pixel(64, 50).a > 0 and strip.get_pixel(64, 50) == mount.get_pixel(64, 50), "近翼上拍应遮住骑手肩部")
			strip.blit_rect_mask(mount, mask, Rect2i(0, 0, 1536, 128), Vector2i.ZERO)
			check(original == strip.get_data(), "天马前景被骑士覆盖")
	for actor in actors:
		check(Riding.selected({characterId = actor, mountId = "wyvern"}) == "wyvern", actor)
		var registered: String = FreeCharacterSheet.character_entry(actor).name_cn
		check(Riding.selected({name = registered, mountId = "horse"}) == "horse", "旧关卡 " + actor)
		for part in ["_head", "_outfit"]:
			var layer := Riding._layer(actor + part)
			check(layer != null and layer.get_size() == Vector2i(1536, 4096), actor + part)
		for gait in 4:
			for facing in 8:
				var image := Riding.compose(actor, gait, facing)
				if image == null:
					quit(1)
					return
				for i in 12:
					check(image.get_region(Rect2i(i * 128, 0, 128, 128)).get_used_rect().has_area(), actor)
				if gait == 3 and facing in [3, 5]:
					var atlas := Riding._layer("wyvern")
					var y := (8 + facing) * 384
					for row in 128:
						for x in 1536:
							if atlas.get_pixel(x, y + row + 128).a > 0 or atlas.get_pixel(x, y + row + 256).a > 0:
								if image.get_pixel(x, row) != atlas.get_pixel(x, y + row):
									check(false, actor + " 飞行遮挡错误")
									quit(1)
									return
	for actor in actors:
		_check_attacks(actor)
		for mount in ["horse", "wyvern"]:
			for action in Riding.Special.values():
				var strip := Riding._special_strip(actor, mount, action)
				check(strip != null and strip.get_size() == Vector2i(2048, 128), "专属动作 " + actor)
	for mount in Riding.MOUNTS.slice(1):
		var first := Riding.special_frame("hero", mount, Riding.Special.ATTACK, 0)
		var peak := Riding.special_frame("hero", mount, Riding.Special.ATTACK, 6)
		check(first.get_image().get_data() != peak.get_image().get_data(), "扬蹄或咆哮 " + mount)
	for job in FreeCharacterSheet.Outfits.JOBS:
		var layer := Riding._layer("special_job_" + job + "_outfit")
		check(layer != null and layer.get_size() == Vector2i(2048, 1024), "专属骑乘服装 " + job)
	for i in 8:
		check(Riding.direction(Vector2.DOWN.rotated(-i * PI / 4.0)) == i, "八方向错误")
	var loader := preload("res://scripts/core/battlefield_loader.gd")
	var world := loader.load_battlefield_inline({
		"rows": ["...", "..."],
		"playerUnits": [{"class": "swordsman", "name": "主角", "mountId": "horse", "x": 0, "y": 0}],
		"enemyUnits": [{"class": "archer", "x": 2, "y": 1}],
	})
	if not world.ok:
		push_error(str(world))
		quit(1)
		return
	var hero: Dictionary = world.chapter.playerUnits[0]
	check(Riding.selected(hero) == "horse", "战场未保留坐骑")
	var dialog := Wardrobe.new()
	root.add_child(dialog)
	var saved := []
	dialog.open([hero], hero.id, hero.id, func(members): saved.append_array(members))
	check(not dialog.mounts.disabled and dialog.mounts.selected == 1, "坐骑菜单初始值")
	check(dialog.mounts.item_count == 12 and dialog.outfits.item_count == 19, "原版和全部定稿均可用")
	dialog._advance_ride()
	check(dialog.preview.texture == Riding.frame("hero", 0, 1, 1), "坐骑动态预览")
	dialog._dismount.pressed.emit()
	check(dialog.mounts.selected == 0 and dialog._ride_timer.is_stopped() and not dialog.members[0].has("mountId"), "卸下坐骑")
	dialog._previous_mount.pressed.emit()
	check(dialog.mounts.selected == dialog.mounts.item_count - 1, "徒步向前切到末尾坐骑")
	dialog._next_mount.pressed.emit()
	check(dialog.mounts.selected == 1, "坐骑循环切换")
	for id in Riding.MOUNTS.slice(3):
		var gait := 0 if Riding.is_horse(id) else 2
		dialog._select_mount(Riding.MOUNTS.find(id))
		check(dialog.preview.texture == Riding.frame("hero", gait, 1, 0, id), "坐骑选择 " + id)
		check(dialog.preview.texture != Riding.frame("hero", gait, 1, 0), "变体缓存隔离 " + id)
		for g in [gait, gait + 1]:
			for facing in 8:
				var image := Riding.compose("hero@paladin", g, facing, id)
				check(image != null, "坐骑资源 " + id)
				if image != null:
					for i in 12:
						check(image.get_region(Rect2i(i * 128, 0, 128, 128)).get_used_rect().has_area(), id)
	for i in range(1, dialog.outfits.item_count):
		dialog._dress(i)
		var job: String = dialog.outfits.get_item_metadata(i)
		var worn := Riding.frame("hero@" + job, 2, 1, 0, "wyvern08")
		check(worn != null and dialog.preview.texture == worn, "骑乘换装 " + job)
		check(worn.get_image().get_data() != Riding.frame("hero", 2, 1, 0, "wyvern08").get_image().get_data(), "骑乘原装未替换 " + job)
	dialog._dress(0)
	dialog._select_mount(2)
	check(dialog.preview.texture == Riding.frame("hero", 2, 1, 0), "飞龙预览")
	dialog.confirmed.emit()
	check(saved[0].mountId == "wyvern" and hero.mountId == "horse", "换装应用及草稿隔离")
	dialog.free()
	await process_frame
	var sprite := UnitSprite3D.new()
	sprite.portrait = Sprite3D.new()
	sprite.add_child(sprite.portrait)
	sprite._character_id = &"hero"
	sprite._mount = "wyvern"
	var camera := Camera3D.new()
	for i in 8:
		var delta := Vector2.DOWN.rotated(-i * PI / 4.0)
		var facing := sprite._map_direction(camera, Vector3(delta.x, 0.0, delta.y))
		check(Riding.direction(facing) == i, "地图骑乘方向被压缩")
	camera.free()
	sprite._pose = CharacterSheet.POSE_RUN
	check(sprite._start_ride(Vector2(-1, -1)) and sprite._ride_gait == 3 and sprite._ride_direction == 5, "左后飞行")
	sprite._mount = "horse"
	check(sprite._start_ride(Vector2(1, -1)) and sprite._ride_gait == 1 and sprite._ride_direction == 3, "右后奔跑")
	sprite.strolling = true
	check(sprite._start_ride(Vector2.DOWN) and sprite._ride_gait == 0, "骑马慢行")
	sprite.free()
	print("骑乘图层与遮罩检查 ", actors.size(), " 人 ", actors.size() * 384, " 帧")
	quit(1 if failed else 0)
