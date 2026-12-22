extends SceneTree
## 暖石阶镇实图巡检。复用战场预建、寻路和角色移动动画，不开启回合或写入存档。
const Loader = preload("res://scripts/core/battlefield_loader.gd")
const Iso = preload("res://scripts/iso/iso_projection_3d.gd")
const PROJECT := "../game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/"
const MAP := PROJECT + "maps/86e0e023-6cde-4f50-81d9-b1de90179a4a/"
const WAYPOINTS := [
	Vector2i(8,14), Vector2i(8,10), Vector2i(5,10), Vector2i(5,6), Vector2i(3,6),
	Vector2i(3,5), Vector2i(5,5), Vector2i(7,5), Vector2i(7,6), Vector2i(10,6),
	Vector2i(10,1), Vector2i(8,1), Vector2i(8,2), Vector2i(8,1),
	Vector2i(10,1), Vector2i(10,6), Vector2i(10,10), Vector2i(9,10), Vector2i(9,13),
	Vector2i(13,13),
]
const FPS := 24
const FRAMES_PER_CELL := 9
var failed := false
var steps := 0
var finished := false


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL: " + message)


func _route(grid, unit: Dictionary) -> Array:
	var result := []
	var start: Vector2i = unit.position
	for goal in WAYPOINTS:
		var segment: Array = grid.find_path(start, goal, unit.moveType, 99)
		check(not segment.is_empty(), "无法抵达 %s" % goal)
		result.append_array(segment.slice(1))
		start = goal
	return result


func _sprites(r: BattlefieldRenderer) -> int:
	var count := 0
	for entry in r._building_visuals:
		for block in r.cell_blocks_snapshot(entry.cell):
			if block.get("building", false):
				count += 1
	return count


## 直接向分块提交后的三角面投射，防止只改移动插值、地形仍为平顶。
func _check_steps(r: BattlefieldRenderer) -> void:
	var terrain = r._terrain_3d
	var samples := 0
	for cell: Vector2i in r.stair_profiles:
		var profile: Dictionary = r.stair_profiles[cell]
		var chunk: Node3D = terrain._chunks[cell / terrain.CHUNK_SIZE]
		for i: int in [-1, 0, 1]:
			var rise := 1 if i < 0 and profile.up else (-1 if i > 0 and profile.down else 0)
			var level := r.stand_level(cell.x, cell.y) + rise / 3.0
			var xz := Vector2(cell) + Vector2(profile.axis) * (i / 3.0) + Vector2(0.01, 0.005)
			var origin := Iso.visual_to_world(xz, 10)
			var surface := -INF
			for node in chunk.get_children():
				if not node is MeshInstance3D or not node.mesh is ArrayMesh:
					continue
				var v: PackedVector3Array = node.mesh.get_faces()
				for t in range(0, v.size(), 3):
					var hit = Geometry3D.ray_intersects_triangle(origin, Vector3.DOWN, v[t], v[t + 1], v[t + 2])
					if hit != null:
						surface = maxf(surface, hit.y)
			check(absf(surface - level * Iso.LEVEL_HEIGHT) < 0.0001, "踏面 %s / %d 高度 %f" % [cell, i, surface])
			samples += 1
	check(samples == 72, "阶梯网格采样数量")


## “场景测试”使用自由漫步入口。相机在东侧，向北走上主阶时角色在屏幕上向右移动。
func _check_town_side(chapter: Dictionary) -> void:
	var town = load("res://scripts/scenes/campaign_town.gd").new()
	town.chapter = chapter.duplicate(true)
	town.chapter.mapType = "scene"
	town.studio_preview = true
	root.add_child(town)
	var camera: Camera3D = town.board.camera
	var original: float = camera.yaw_radians
	_check_town_zoom(town)
	var key := InputEventKey.new()
	key.pressed = true
	for code in [KEY_V, KEY_Z, KEY_X, KEY_V]:
		key.keycode = code
		var focus: Vector3 = camera.focus_position
		town._input(key)
		camera.advance(1.0)
		check(camera.focus_position.is_equal_approx(focus), "旋转和切换投影保持漫步焦点")
		if camera.street_view:
			var expected := 0.0 if code == KEY_Z else PI * 0.5
			check(absf(angle_difference(camera.yaw_radians, expected)) < 0.001, "街景侧视与手动旋转")
		if code == KEY_V and camera.map_perspective:
			check(camera.street_view and town._camera_relative_direction(Vector2i.RIGHT) == Vector2i.UP, "主阶在画面中朝右")
			_check_town_zoom(town)
			_check_town_stairs(town)
	check(not camera.map_perspective and is_equal_approx(camera.yaw_radians, original), "返回原正交方向")
	var wardrobe_key := InputEventKey.new()
	wardrobe_key.keycode = KEY_P
	wardrobe_key.pressed = true
	var guest: Dictionary = town._preview_members[0].duplicate(true)
	guest.merge({id = "test_guest", name = "测试访客", assetId = "custom_guest",
		characterId = "", classId = "knight", townLeader = false, townFollow = false}, true)
	town._preview_members.insert(1, guest)
	town._input(wardrobe_key)
	var dialog = town.get_node("Wardrobe")
	check(dialog.members.size() >= FreeCharacterSheet.character_ids().size(), "测试地图解锁角色")
	dialog.roles.select(1)
	dialog.roles.item_selected.emit(1)
	check(not dialog.mounts.disabled, "场景测试允许自定义角色选择坐骑")
	dialog._select_mount(2)
	check(dialog.preview.texture != null and dialog.mounts.selected == 2, "访客飞龙预览")
	dialog.leader.button_pressed = true
	dialog.get_ok_button().pressed.emit()
	check(town.actor._mount == "wyvern" and town._preview_members[1].assetId == "custom_guest", "访客骑乘并保留原素材")
	town.remove_child(dialog)
	dialog.free()
	var toggle := InputEventKey.new()
	toggle.keycode = KEY_G
	toggle.pressed = true
	town._input(toggle)
	check(not town.actor.is_riding() and town.hero.assetId == "custom_guest", "G 下坐骑并还原外观")
	town._input(toggle)
	check(town.actor._mount == "wyvern", "G 重新骑上已选飞龙")
	_check_flight(town)
	var roof: Vector2i = town.hero.position
	town._input(toggle)
	check(town.actor.rides_wyvern() and town.hero.position == roof, "屋顶禁止快捷键下坐骑")
	town._input(wardrobe_key)
	dialog = town.get_node("Wardrobe")
	check(dialog.mounts.selected == 2, "重开保留访客坐骑")
	dialog._select_mount(0)
	check(dialog.mounts.selected == 2 and dialog._dismount.disabled, "屋顶禁止卸下飞龙")
	dialog._select_mount(1)
	check(dialog.mounts.selected == 2, "屋顶禁止换战马")
	dialog.roles.select(0)
	dialog.roles.item_selected.emit(0)
	check(dialog.leader.disabled, "屋顶不能换成徒步队长")
	town.remove_child(dialog)
	dialog.free()
	var ground: Vector2i = town._preview_members[0].position
	town.grid.place_unit(town.hero, ground.x, ground.y)
	town.actor.update_state()
	town._input(wardrobe_key)
	dialog = town.get_node("Wardrobe")
	dialog._select_mount(0)
	check(dialog.mounts.selected == 0, "回到地面允许卸下坐骑")
	var pick: int = dialog.members.size() - 1
	dialog.roles.select(pick)
	dialog.roles.item_selected.emit(pick)
	check(dialog.outfits.item_count == FreeCharacterSheet.Outfits.JOBS.size() + 1, "测试地图解锁服装")
	dialog.outfits.item_selected.emit(1)
	dialog.leader.button_pressed = true
	dialog.get_ok_button().pressed.emit()
	check(town.hero.rosterId == dialog.members[pick].id and town.hero.jobOutfit and town._party_enabled, "换装与切换领队")
	check(town.grid.can_stand(town.hero.position.x, town.hero.position.y), "切回地面角色时安全落地")
	town.free()


func _check_flight(town: Node) -> void:
	var actor: UnitSprite3D = town.actor
	check(town._highest_roof > 2, "按建筑素材计算屋顶高度")
	check(not town._flight_cell(Vector2i(-1, 0)), "飞龙不能飞出边界")
	for roof: Vector2i in town._roofs:
		if not town.grid.is_building_cell(roof.x, roof.y):
			continue
		for direction: Vector2i in town.ADJACENT:
			var start := roof - direction
			if town._hover_cells.has(start) or not town._free_cell(start):
				continue
			town.grid.place_unit(town.hero, start.x, start.y)
			actor.update_state()
			check(town._walking_path(roof) == [start, roof], "飞龙可直接寻路到屋顶")
			var screen := Iso.world_to_screen(town.board.camera, Iso.grid_to_world(roof, town._roofs[roof]))
			town.walk_to_screen(screen)
			check(not town._route.is_empty() and town._roofs.has(town._route.back()), "点击屋顶可规划飞行路径")
			town.cancel_route()
			for step in [direction, -direction, direction]:
				var before := get_processed_tweens()
				if not town._start_step(step):
					check(false, "飞龙跨越建筑格")
					return
				for move: Tween in get_processed_tweens():
					if not before.has(move):
						move.custom_step(1.0)
				actor.set_pose(&"idle")
				if town.hero.position == roof:
					var ground := Iso.grid_to_world(roof, town.renderer.visual_top_level(roof.x, roof.y))
					check(actor.global_position.is_equal_approx(ground) and actor.camera_follow_position().is_equal_approx(ground), "飞越建筑不抬高角色和镜头")
					check(actor.portrait.no_depth_test and actor.portrait.render_priority == UnitSprite3D.FLIGHT_RENDER_PRIORITY, "飞龙绘制在建筑前")
					check(actor._ride_gait == 3, "屋顶悬停使用飞行动作")
				else:
					check(not actor.portrait.no_depth_test and actor.portrait.render_priority == 0, "离开建筑恢复深度测试")
					check(actor._ride_gait == 2, "离开建筑后恢复待机")
			return
	check(false, "没有找到可测试的屋顶")


func _check_town_zoom(town: Node) -> void:
	var board: IsoBoard = town.board
	var camera := board.camera
	var focus: Vector3 = camera.focus_position
	var start: float = camera.zoom
	var anchor := root.get_visible_rect().size * 0.6
	var wheel := InputEventMouseButton.new()
	wheel.position = anchor
	wheel.ctrl_pressed = true
	wheel.pressed = true
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	root.push_input(wheel, true)
	board._process(0.05)
	check(camera.zoom > start and camera.zoom < start / 0.9, "Ctrl + 滚轮向上平滑放大")
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	root.push_input(wheel, true)
	check(is_equal_approx(board._target_zoom, start / 0.9 / 1.1), "Ctrl + 滚轮向下缩小一次")
	var scroll := InputEventPanGesture.new()
	scroll.position = anchor
	scroll.delta = Vector2.DOWN
	root.push_input(scroll, true)
	check(board._target_zoom < start, "触摸板双指向下滚动缩小")
	var pinch := InputEventMagnifyGesture.new()
	pinch.position = anchor
	for scale in [2.0, 0.5]:
		pinch.factor = scale
		for i in 4:
			root.push_input(pinch, true)
		board._process(2.0)
		var limit := IsoBoard.ZOOM_MAX if scale > 1.0 else IsoBoard.ZOOM_MIN
		check(is_equal_approx(camera.zoom, limit), "双指缩放达到倍率边界 %s" % limit)
		check(camera.focus_position == focus and town._follow_actor, "跟随缩放不拖走角色焦点")
	pinch.factor = 2.0
	root.push_input(pinch, true)
	root.push_input(pinch, true)
	board._process(2.0)
	check(is_equal_approx(camera.zoom, start), "恢复城镇默认倍率")


func _check_town_stairs(town: Node) -> void:
	# 从出生点走过平地和两格主阶，立即加速折返，最后停步。
	var camera: Camera3D = town.board.camera
	var actor: UnitSprite3D = town.actor
	for direction in [Vector2i.RIGHT, Vector2i.LEFT]:
		for step in 3:
			var start := actor.global_position
			var before := get_processed_tweens()
			if not town.step(direction, direction == Vector2i.LEFT):
				check(false, "主阶往返受阻")
				return
			var moves := get_processed_tweens().filter(func(t): return not before.has(t))
			if moves.size() != 1:
				check(false, "主阶移动 Tween 数量异常")
				return
			var move: Tween = moves[0]
			move.pause()
			var goal: Vector2i = town.hero.position
			var end := Iso.grid_to_world(goal, town.renderer.stand_level(goal.x, goal.y))
			var duration := actor.STEP_SECONDS / (2.0 if direction == Vector2i.LEFT else 1.0)
			var dt := duration / 12.0
			var stride := (end - start) / 12.0
			for i in range(1, 13):
				var previous: Vector3 = camera.focus_position
				move.custom_step(dt)
				town._process(dt)
				var anchor := actor.camera_follow_position()
				var travel: Vector3 = camera.focus_position - previous
				check(anchor.distance_to(start + stride * i) < 0.0001, "角色跟随点沿坡面连续移动")
				check(travel.length() <= stride.length() * 1.15, "楼梯镜头无突跳")
				check(camera.focus_position.distance_to(anchor) < Iso.GRID_STEP * 0.65, "冲刺时镜头紧跟角色")
				if step == 0 and i == 1:
					if direction == Vector2i.RIGHT:
						check(travel.dot(stride) > 0 and travel.length() < stride.length() * 0.5, "镜头起步缓入")
					else:
						check(travel.dot(stride) < 0, "折返首帧先减速，不瞬间反向")
			if town.moving:
				move.custom_step(0.0001)
			check(not town.moving, "镜头缓动不延长角色走格时间")
	var remaining := actor.global_position.distance_to(camera.focus_position)
	check(remaining > 0.01, "停步后镜头短暂缓出")
	for i in 15:
		town._process(1.0 / 60.0)
		var distance := actor.global_position.distance_to(camera.focus_position)
		check(distance <= remaining + 0.00001, "停步后镜头不回弹")
		remaining = distance
	check(remaining == 0.0, "停步后 250 毫秒内镜头对齐脚点")


func _run() -> void:
	var bgm := root.get_node_or_null("Bgm") as AudioStreamPlayer
	if bgm:
		bgm.stop()
	var capture := "--record-amber" in OS.get_cmdline_user_args()
	var path := ProjectSettings.globalize_path("res://").path_join(MAP).simplify_path()
	var out := ProjectSettings.globalize_path("res://").path_join("../.tmp/amber/frames").simplify_path()
	if capture:
		check(DisplayServer.get_name() != "headless", "实拍需要图形窗口")
		DirAccess.make_dir_recursive_absolute(out)
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		root.content_scale_size = Vector2i(960, 540)
		root.size = Vector2i(480, 270)
		root.unfocusable = true
		root.title = "暖石阶镇 · 建筑巡检"
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path.path_join("info.json"))).document
	doc.merge(JSON.parse_string(FileAccess.get_file_as_string(path.path_join("blocks.json"))), true)
	var loaded := Loader.load_battlefield_inline(doc)
	check(loaded.ok, loaded.get("error", "暖石阶镇加载"))
	if failed:
		quit(1)
		return
	# 复用工作室预览的素材索引格式，按快照指纹解析实际入库文件。
	var project := ProjectSettings.globalize_path("res://").path_join(PROJECT).simplify_path()
	var sources := {}
	for item in doc.user_assets.values():
		var file := "content/buildings/%s/sheet.png" % item.id if item.kind == "building" else "terrain/%s.png" % item.id
		var source := project.path_join(file)
		check(FileAccess.get_sha256(source) == item.sha256, "导入素材 " + item.id)
		sources[item.sha256] = source
	var root_dir := OS.get_user_data_dir().path_join("studio-godot-preview-amber-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(root_dir)
	var index := FileAccess.open(root_dir.path_join("sources.json"), FileAccess.WRITE)
	index.store_string(JSON.stringify(sources))
	index.close()
	loaded.chapter.studio_asset_root = root_dir
	if not capture:
		_check_town_side(loaded.chapter)
	var battle = load("res://scenes/Battle.tscn").instantiate()
	battle.prepare_prebuilt({"chapter": loaded.chapter})
	root.add_child(battle)
	await process_frame
	await process_frame
	DirAccess.remove_absolute(root_dir.path_join("sources.json"))
	DirAccess.remove_absolute(root_dir)
	battle.set_process(false)
	battle.board.set_process(false)
	battle.set_lighting_cycle_progress(0.455)
	var r: BattlefieldRenderer = battle.renderer
	# 预建战斗默认关闭淡化，下面的漫步巡检需要验证遮挡时的模型淡化和局部切面。
	r.building_fade_enabled = true
	var models = r._building_models
	var grid = battle.grid
	var unit: Dictionary = grid.unit_at(9, 14)
	var camera: Camera3D = battle.board.camera
	camera.reserved_right_px = 0
	camera.reserved_left_px = 0
	check(models.instances.size() == 7 and _sprites(r) == 0, "七个实例全部替换，已加载 %s" % [models.instances.keys()])
	check(not unit.is_empty(), "主角出生点")
	if failed:
		battle.free()
		quit(1)
		return
	var actor: UnitSprite3D = battle._unit_sprites[unit.id]
	var route := _route(grid, unit)
	var occupied: Dictionary = grid.building_cells.duplicate()
	var triangles := 0
	for entry in r._building_visuals:
		var model: Node3D = models.instances[entry.instance_id]
		var size := BuildingLayout.footprint_size(entry, doc.user_assets)
		var center := Vector2(entry.cell) + (Vector2(size) - Vector2.ONE) * 0.5
		check(model.global_position.is_equal_approx(Iso.visual_to_world(center, r.stand_level(entry.cell.x, entry.cell.y))), entry.instance_id + " 台基")
		check(model.basis.z.normalized().is_equal_approx(Vector3.LEFT if entry.rotation else Vector3.BACK), entry.instance_id + " 朝向")
		for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			triangles += part.mesh.get_faces().size() / 3
	check(r.stair_profiles.size() == 24, "三条台阶共 8 列，每列覆盖三个格心")
	_check_steps(r)
	for pt in [Vector2i(8,12), Vector2i(4,6), Vector2i(9,1)]:
		check(pt in route and r.stair_profiles.has(pt), "经过楼梯 %s" % pt)
	battle._toggle_building_pilot()
	check(models.instances.is_empty() and _sprites(r) == 7, "原图回退")
	check(occupied == grid.building_cells and route == _route(grid, unit), "切换前后占地与寻路一致")
	battle._toggle_building_pilot()
	check(models.instances.size() == 7 and _sprites(r) == 0, "重新启用模型")
	if failed:
		battle.free()
		quit(1)
		return

	var initial := {}
	for id in models.instances:
		initial[id] = models.instances[id].global_transform
	print("AMBER models=7 triangles=%d steps=%d" % [triangles,route.size()])
	var before := get_processed_tweens()
	var on_step := func(cell: Vector2i):
		check(route[steps] == cell and grid.can_stand(cell.x, cell.y) and grid.unit_at(cell.x, cell.y).is_empty(), "第 %d 步落点" % steps)
		check(actor.global_position.is_equal_approx(Iso.grid_to_world(cell, r.stand_level(cell.x,cell.y))), "第 %d 步脚点" % steps)
		grid.place_unit(unit, cell.x, cell.y)
		steps += 1
	actor.move_along_path(route, func(): finished = true, on_step, false, actor.STEP_SECONDS * FPS / FRAMES_PER_CELL)
	var moves := get_processed_tweens().filter(func(t): return not before.has(t))
	if moves.size() != 1:
		printerr("移动 Tween 数量异常 ", moves.size())
		battle.free()
		quit(1)
		return
	var move: Tween = moves[0]
	move.pause()
	# 在街心停留两秒，同一落点对照战棋全景和 V 键街景。
	var plaza := 17 + (route.find(Vector2i(7, 6)) + 1) * FRAMES_PER_CELL
	var frames := route.size() * FRAMES_PER_CELL + 96
	var switches := 0
	var faded := {}
	var levels := {}
	var previous := actor.global_position.y
	var previous_focus := previous
	var overview := Iso.visual_to_world(Vector2(7.5,7.5),3.5)
	var seen_cutaway := false
	var original: Array
	for frame in frames:
		var tick := frame - clampi(frame - plaza, 0, 48)
		if frame == plaza + 1:
			actor.set_pose(CharacterSheet.POSE_IDLE, Vector3.BACK)
		elif frame == plaza + 49:
			actor.set_pose(CharacterSheet.POSE_RUN)
		if frame >= 18 and not finished and (frame <= plaza or frame > plaza + 48):
			move.custom_step(1.0 / FPS)
		var h := actor.global_position.y / Iso.LEVEL_HEIGHT
		levels[roundi(h * 3.0)] = true
		check(absf(actor.global_position.y - previous) < Iso.LEVEL_HEIGHT * 0.35, "台阶移动高度突变 " + str(frame))
		check(absf(h*3.0-roundf(h*3.0)) < 0.01, "脚点未落在踏面 " + str(frame))
		previous = actor.global_position.y
		if frame in [48, 142, plaza + 17, frames - 74]:
			var old_focus: Vector3 = camera.focus_position
			var old_yaw: float = camera.target_yaw_radians
			battle._toggle_map_projection()
			switches += 1
			if switches % 2:
				check(camera.street_view and is_equal_approx(camera.elevation_radians, deg_to_rad(20.0)), "正街俯角")
				check(is_zero_approx(camera.yaw_radians), "街道正面取景")
				if frame == plaza + 17:
					check(camera.focus_position.is_equal_approx(old_focus), "同落点切换，街心不漂移")
					var feet := camera.unproject_position(actor.global_position)
					check(r.pick_cell(feet, root.get_visible_rect().size) == Vector2i(7, 6), "街景脚下拾取")
					for id in ["steps_bakery", "steps_depot"]:
						var roof: Vector3 = models.instances[id].global_position + Vector3.UP * 1.6
						var screen := camera.unproject_position(roof) / root.get_visible_rect().size
						check(screen.y > 0.5 and absf(screen.x - 0.5) > 0.28, id + " 位于前景两侧")
				original = [old_focus, old_yaw]
			else:
				check(not camera.street_view and camera.focus_position == original[0] and is_equal_approx(camera.yaw_radians, original[1]), "恢复战棋机位")
		var anchor := actor.camera_follow_position()
		check(absf(anchor.y - previous_focus) <= Iso.LEVEL_HEIGHT / FRAMES_PER_CELL + 0.0001, "楼梯镜头高度突跳 " + str(frame))
		previous_focus = anchor.y
		var follow := anchor + Vector3.UP * 0.68
		if camera.street_view:
			camera.snap_to_angle(90.0 * (smoothstep(213, 266, tick) - smoothstep(329, 385, tick)))
			camera.focus_position = follow
		else:
			var blend := smoothstep(0, 44, frame) * (1.0 - smoothstep(frames - 49, frames - 1, frame))
			camera.zoom = lerpf(1.05, 2.0, blend)
			camera.focus_position = overview.lerp(follow, blend)
		battle._sync_building_view()
		if capture:
			await process_frame
			RenderingServer.force_draw(true, 1.0 / FPS)
			var image := root.get_texture().get_image()
			check(image.get_size() == Vector2i(960, 540), "实拍分辨率")
			check(image.save_jpg(out.path_join("%04d.jpg" % frame), 0.98) == OK, "写入画面")
		else:
			r._process(1.0 / FPS)
		for id in initial:
			check(models.instances.has(id) and models.instances[id].global_transform == initial[id], "模型漂移 " + id)
			if models._views[id][0].opacity < 0.95:
				faded[id] = true
			if camera.street_view and not models._views[id][0]._cutaways.is_empty():
				seen_cutaway = true
		if failed:
			break
	check(finished and steps == route.size() and unit.position == WAYPOINTS[-1], "主角沿完整路径到达")
	check(switches == 4 and seen_cutaway and not faded.is_empty() and _sprites(r) == 0, "投影切换、局部遮挡、模型无重影")
	check(levels.size() == 13 and r._building_ground.is_empty(), "覆盖 0 到 4 层的全部 13 处踏面高度，无双重地基")
	check(occupied == grid.building_cells, "移动不改变建筑阻挡")
	print("AMBER frames=%d steps=%d switches=%d faded=%s" % [frames, steps, switches, faded.keys()])
	battle.free()
	await process_frame
	quit(1 if failed else 0)
