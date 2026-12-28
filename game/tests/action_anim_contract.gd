## tests/action_anim_contract.gd — 四模板时间轴、打击镜头、状态恢复与托管跳过契约。
extends SceneTree

const AttackEventScript = preload("res://scripts/systems/attack_event.gd")
const ActionAnimScript = preload("res://scripts/battle/action_anim.gd")
const UnitSpriteScript = preload("res://scripts/iso/unit_sprite.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("  ok: %s" % message)
	else:
		failures += 1
		printerr("  FAIL: %s" % message)


func _unit(id: StringName, faction: StringName, cell: Vector2i) -> Dictionary:
	return {
		&"id": id, &"name": String(id), &"classId": &"swordsman", &"faction": faction,
		&"position": cell, &"hp": 14, &"isDead": false,
	}


func _sprite(unit: Dictionary, at: Vector3) -> UnitSprite3D:
	var sprite: UnitSprite3D = UnitSpriteScript.new()
	sprite.unit = unit
	var portrait := Sprite3D.new()
	portrait.name = "Portrait"
	portrait.texture = GradientTexture2D.new()
	sprite.portrait = portrait
	sprite.add_child(portrait)
	root.add_child(sprite)
	sprite.global_position = at
	return sprite


func _event(anim_spec: StringName, kind: StringName = &"normal") -> Dictionary:
	var attacker := _unit(&"attacker", &"player", Vector2i(0, 0))
	var target := _unit(&"target", &"enemy", Vector2i(1, 0))
	var impact := AttackEventScript.make_impact(attacker, target, true, 6, 20, 14, false, true, &"fire")
	return {
		&"version": 1, &"kind": kind, &"attacker_id": &"attacker", &"attacker_cell": Vector2i(0, 0),
		&"primary_target_id": &"target", &"skill_id": &"", &"anim": anim_spec, &"element": &"fire",
		&"impacts": [impact], &"effective": true, &"weakness": true,
		&"hitstop": AttackEventScript.WEAKNESS_HITSTOP_SECONDS, &"statuses": [],
	}


## 模拟 Shift 按下/松开：parse + 等一帧 + flush 后 Input.is_key_pressed 立即可读
##（实测单次 parse 后立即读取不生效；release 同法复位）。
func _press_shift(pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_SHIFT
	ev.pressed = pressed
	Input.parse_input_event(ev)
	await process_frame
	Input.flush_buffered_events()


func _check_npc_dodges(camera: Camera3D) -> void:
	const Paths = preload("res://scripts/studio/archive_paths.gd")
	const Visual = preload("res://scripts/studio/studio_unit_visual.gd")
	var data := Paths.data_root()
	var library: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(data.path_join("assets/" + Paths.BUILTIN_PROJECT_ID + "/library.json")))
	var preview := "user://studio-godot-preview-dodge-%s" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(preview)
	var sources := {}
	var npcs := []
	for asset in library.assets:
		if not asset.id.begins_with("unit_") or asset.kind != "character":
			continue
		var path := data.path_join("projects/" + Paths.BUILTIN_PROJECT_ID).path_join(asset.source_file)
		_expect(FileAccess.get_sha256(path) == asset.sha256, asset.id + " 图集哈希")
		sources[asset.sha256] = path
		npcs.append(asset)
	var index := preview.path_join("sources.json")
	var file := FileAccess.open(index, FileAccess.WRITE)
	file.store_string(JSON.stringify(sources))
	file.close()
	_expect(npcs.size() >= 10, "内置战斗 NPC 闪避覆盖")
	for asset in npcs:
		var visual := Visual.resolve_frame(preview, asset)
		var actor := UnitSprite3D.new()
		root.add_child(actor)
		actor.set_studio_frame(visual)
		var unit := _unit(&"npc", &"enemy", Vector2i.RIGHT)
		unit.assetId = asset.id
		actor.setup_stage(unit, camera, Vector3.RIGHT)
		_expect(actor.has_dodge_frames(), asset.id + " 解析八帧闪避")
		var regions := {}
		for facing in [Vector3.LEFT, Vector3.RIGHT]:
			actor.set_pose(CharacterSheet.POSE_DODGE, facing)
			_expect(actor.portrait.flip_h == (facing == Vector3.LEFT), asset.id + " 闪避朝向")
			for i in 8:
				actor.set_dodge_frame(i)
				var texture := actor.portrait.texture as AtlasTexture
				_expect(texture.get_image().get_used_rect().has_area(), asset.id + " 闪避帧非空")
				regions[texture.region] = true
		actor.set_pose(CharacterSheet.POSE_IDLE)
		_expect(regions.size() == 8 and not regions.has(actor.portrait.texture.region), asset.id + " 闪避后复位")
		actor.free()
	DirAccess.remove_absolute(index)
	DirAccess.remove_absolute(preview)


func _check_enemy_archers(camera: Camera3D) -> void:
	const Resolver := preload("res://scripts/studio/seed_content_resolver.gd")
	for asset in ["unit_crossbowman", "unit_elf_archer"]:
		var sheet := Resolver.load_texture("res://assets/characters/%s/sheet.webp" % asset)
		var atlas := AtlasTexture.new()
		atlas.atlas = sheet
		atlas.region = Rect2(0, 0, 64, 64)
		var actor := UnitSprite3D.new()
		root.add_child(actor)
		actor.set_studio_frame({"texture": atlas, "cols": 6, "frame_count": 156,
			"actions": {"attack": {"frames": PackedInt32Array([6, 7, 8, 9, 10, 11])}}})
		var unit := _unit(&"enemy_archer", &"enemy", Vector2i(2, 0))
		unit.assetId = StringName(asset)
		unit.classId = &"archer"
		unit.weapon = {"type": &"bow"}
		actor.setup_stage(unit, camera, Vector3.RIGHT)
		for left in [true, false]:
			actor.set_pose(CharacterSheet.POSE_ATTACK, Vector3.LEFT if left else Vector3.RIGHT)
			var bow := actor._held
			actor.set_attack_frame(actor.attack_impact() - 1)
			var drawn := bow.texture.get_image()
			var hand: Dictionary = bow.equipment.track.bakedFrames[actor.attack_impact() - 1]
			var shaft := Vector2i(hand.x + 32 - 16, hand.y + 32 - 2)
			_expect(drawn.get_pixelv(shaft).a > 0.5, "%s 拉弓时前手后方有箭杆" % asset)
			actor.set_attack_frame(actor.attack_impact())
			_expect(bow.texture.get_image().get_pixelv(shaft).a == 0.0, "松弦后手中不残留箭杆")
			_expect(actor.portrait.flip_h == (not left if asset == "unit_crossbowman" else left),
				"%s 按原图方向面向目标 left=%s" % [asset, left])
			_expect(bow != null and bow.visible and bow.flip_h == left and bow._fx != null and bow._fx.flip_h == left,
				"%s 弓与松弦特效面向目标" % asset)
			_expect(atlas.region.position.y == 64 and atlas.region.position.x >= 3 * 64
				and bow.equipment.track.bakedFrames[actor.attack_impact()].x >= 50, "%s 松弦时弓在前手" % asset)
			actor.set_pose(CharacterSheet.POSE_IDLE)
			_expect(not bow._fx.visible and atlas.region.position.y == 0, "射击后恢复待机")
		actor.free()


func _run() -> void:
	print("== action_anim_contract ==")
	var settings := root.get_node("Settings")
	var previous_shake: bool = settings.battle_shake_flash
	settings.battle_shake_flash = true
	var attacker_unit := _unit(&"attacker", &"player", Vector2i(0, 0))
	var target_unit := _unit(&"target", &"enemy", Vector2i(1, 0))
	var attacker := _sprite(attacker_unit, Vector3(-0.7, 0.0, 0.0))
	var target := _sprite(target_unit, Vector3(0.7, 0.0, 0.0))
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 20.0
	camera.global_position = Vector3(4.0, 5.0, 4.0)
	camera.look_at(Vector3.ZERO)
	camera.current = true
	var camera_position := camera.global_position
	var camera_size := camera.size
	var camera_basis := camera.global_basis
	var attacker_position := attacker.global_position
	var target_position := target.global_position
	var attacker_scale := attacker.scale
	var target_modulate := target.portrait.modulate

	var anim = ActionAnimScript.new()
	root.add_child(anim)
	var phases: Array = []
	var hit_camera_sizes: Array = []
	var hit_camera_positions: Array = []
	var impacts: Array = []
	var floats: Array = []
	var finishes: Array = []
	anim.phase_started.connect(func(phase: StringName, _event: Dictionary):
		phases.append(phase)
		_expect(attacker.scale.is_equal_approx(attacker_scale), "攻击阶段保持人物比例 " + String(phase))
		if phase == &"hit":
			hit_camera_sizes.append(camera.size)
			hit_camera_positions.append(camera.global_position)
	)
	anim.impact_presented.connect(func(impact: Dictionary): impacts.append(impact))
	anim.float_text_requested.connect(func(unit_id: StringName, text: String, color: Color, font_size: int):
		floats.append({&"unit_id": unit_id, &"text": text, &"color": color, &"font_size": font_size})
	)
	anim.finished.connect(func(event: Dictionary, skipped: bool): finishes.append({&"event": event, &"skipped": skipped}))
	anim.setup({&"attacker": attacker, &"target": target}, camera, Callable())

	var block := {target_id = &"target", hit = true, damage = 0}
	anim._present_float_text(block)
	_expect(anim.hit_feedback.get_child_count() == 1 and anim.hit_feedback.get_child(0).text == "【格挡】",
		"零伤命中在受击者头顶显示一次格挡")
	_expect(target.portrait.material_overlay == null, "格挡不闪白")
	anim._present_float_text(block.merged({support_action = true}))
	anim._present_float_text(block.merged({hit = false}, true))
	_expect(floats.size() == 2 and floats[1].text == "MISS", "辅助不格挡，闪避仍显示 MISS")
	anim.hit_feedback.clear()
	await process_frame
	floats.clear()

	var normal := _event(&"slash")
	_expect(anim.duration_seconds(normal) <= 1.2, "普攻完整时间轴不超过 1.2s")
	var old_floats := []
	anim.set_float_text_handler(func(_id, text, _color, _size): old_floats.append(text))
	anim.impact_presented.connect(func(_hit):
		var labels: Array = anim.hit_feedback.get_children()
		_expect(labels.size() == 1 and labels[0].text == "-6" and old_floats.is_empty(),
			"战棋命中只显示共享伤害数字，不能重复飘字")
		_expect(target.portrait.material_overlay != null and attacker.portrait.material_overlay == null,
			"战棋只闪白受击者")
		await create_timer(0.04).timeout
		_expect(not is_zero_approx(camera.h_offset) or not is_zero_approx(camera.v_offset), "战棋镜头应短暂抖动")
	, CONNECT_ONE_SHOT)
	await anim.play(normal)
	anim.set_float_text_handler(Callable())
	_expect(target.portrait.material_overlay == null and is_zero_approx(camera.h_offset)
		and is_zero_approx(camera.v_offset), "战棋命中后恢复镜头和材质")
	_expect(phases == [&"windup", &"step", &"strike", &"hit", &"hitstop", &"return"], "蓄力→踏步→斩击→受击→顿帧→返回顺序")
	_expect(hit_camera_sizes.size() == 1 and is_equal_approx(float(hit_camera_sizes[0]), camera_size / ActionAnimScript.CAMERA_EFFECTIVE_ZOOM_SCALE), "克制命中时镜头推近更强")
	_expect(
		hit_camera_positions.size() == 1 and (hit_camera_positions[0] as Vector3).is_equal_approx(camera_position),
		"ActionAnim 只推近 size，不直接写普通 Camera3D 位置"
	)
	_expect(impacts.size() == 1 and impacts[0][&"hp_after"] == 14, "impact 信号只读结算快照")
	_expect(floats.size() == 1 and String(floats[0][&"text"]).contains("克制"), "克制元素伤害飘字")
	_expect(not anim.is_playing(), "完整演出结束释放播放状态")
	_expect(attacker.global_position.is_equal_approx(attacker_position) and target.global_position.is_equal_approx(target_position), "显示位置恢复且击退不污染格位")
	_expect(attacker.scale.is_equal_approx(attacker_scale) and target.portrait.modulate.is_equal_approx(target_modulate), "人物比例不变且受击白闪恢复")
	_expect(camera.size == camera_size and camera.global_position.is_equal_approx(camera_position), "推近镜头 size/位置恢复")
	_expect(camera.global_basis.is_equal_approx(camera_basis), "打击镜头不改变4正交 yaw/elevation")
	_expect(attacker_unit[&"position"] == Vector2i(0, 0) and target_unit[&"position"] == Vector2i(1, 0), "演出不写 unit.position")
	await process_frame
	_expect(anim._effect_root.get_child_count() == 0, "临时斩击/高亮/盾裂节点清理")
	var boss := target_unit.merged({is_boss = true})
	var lethal := AttackEventScript.make_impact(attacker_unit, boss, true, 14, 14, 0, true, true)
	var finisher := AttackEventScript.from_combat(attacker_unit, boss, {}, [lethal])
	_expect(is_equal_approx(anim.duration_seconds(finisher), 1.18), "击破首领的近战慢收招仍在 1.2 秒内")
	var paused := []
	var flashes := []
	var capture_pause := func(phase, event):
		if phase == &"hitstop":
			paused.append(event.hitstop)
			_expect(is_equal_approx(camera.size, camera_size / ActionAnimScript.CAMERA_BOSS_ZOOM_SCALE),
				"首领击破时推镜强于弱点命中")
	var capture_flash := func(_color, seconds): flashes.append(seconds)
	anim.phase_started.connect(capture_pause)
	anim.flash_requested.connect(capture_flash)
	var time_scale := Engine.time_scale
	await anim.play(finisher, 2.0)
	_expect(flashes.size() == 1 and is_equal_approx(flashes[0], (0.15 + 0.16) / 2.0), "边框闪光随击杀顿帧和倍速变化")
	settings.battle_shake_flash = false
	anim.hit_feedback.clear()
	await process_frame
	anim.impact_presented.connect(func(_impact):
		_expect(not anim.hit_feedback.is_processing() and target.portrait.material_overlay == null
			and not anim._border_root.visible and anim.hit_feedback.get_child_count() == 1,
			"关闭震动与闪光仍保留伤害数字"), CONNECT_ONE_SHOT)
	await anim.play(finisher, 4.0)
	await anim.play(finisher, 4.0, true)
	_expect(paused == [0.15, 0.15] and flashes.size() == 1, "关闭闪光保留顿帧，跳过演出不触发顿帧")
	_expect(camera.size == camera_size and Engine.time_scale == time_scale, "首领镜头恢复且全局时钟不变")
	anim.phase_started.disconnect(capture_pause)
	anim.flash_requested.disconnect(capture_flash)
	settings.battle_shake_flash = true

	var striker := UnitSprite3D.new()
	var guard := UnitSprite3D.new()
	root.add_child(striker)
	root.add_child(guard)
	striker.setup_stage(attacker_unit, camera, Vector3.RIGHT)
	target_unit.characterId = &"hero"
	guard.setup_stage(target_unit, camera, Vector3.LEFT)
	striker.global_position = attacker_position
	guard.global_position = target_position
	anim.setup({&"attacker": striker, &"target": guard}, camera, Callable())
	var guarded := _event(&"slash")
	guarded.impacts[0].merge(block, true)
	guarded.impacts[0].hp_after = 20
	guarded.impacts[0].hp_delta = 0
	var initial_pose := guard.get_pose()
	var reactions := []
	anim.impact_presented.connect(func(_hit):
		_expect(guard.get_pose() == CharacterSheet.POSE_HURT and striker.get_pose() == CharacterSheet.POSE_ATTACK,
			"格挡帧仅防守方做迎击动作")
		await create_timer(0.06).timeout
		reactions.append(guard.global_position.x > target_position.x and guard.portrait.material_overlay == null)
	, CONNECT_ONE_SHOT)
	await anim.play(guarded)
	_expect(reactions == [true], "格挡短促后倾且不闪白")
	_expect(guard.get_pose() == initial_pose and guard.global_position.is_equal_approx(target_position),
		"格挡结束恢复姿态和位置")
	var missed := guarded.duplicate(true)
	missed.impacts[0].hit = false
	missed.hitstop = 0.0
	var dodges := []
	anim.impact_presented.connect(func(_hit):
		_expect(guard.get_pose() == CharacterSheet.POSE_DODGE and guard.portrait.flip_h, "未命中时面朝左侧攻击者闪避")
		await create_timer(0.12).timeout
		dodges.append(guard.portrait.texture == FreeCharacterSheet.Outfits.frame("hero", "dodge_back", guard._dodge_frame)
			and guard._dodge_frame > 0 and guard.global_position.x > target_position.x)
	, CONNECT_ONE_SHOT)
	await anim.play(missed)
	_expect(dodges == [true] and guard.get_pose() == initial_pose and guard.global_position.is_equal_approx(target_position),
		"闪避播放真实后跳帧并恢复原位")
	anim.setup({&"attacker": attacker, &"target": target}, camera, Callable())
	anim.impact_presented.connect(func(_hit):
		await create_timer(0.12).timeout
		dodges.append(target.global_position.x > target_position.x and target.get_pose() != CharacterSheet.POSE_HURT)
	, CONNECT_ONE_SHOT)
	await anim.play(missed)
	_expect(dodges == [true, true] and target.global_position.is_equal_approx(target_position), "缺少闪避帧时后撤复位")
	striker.free()

	for spec in [&"slash", &"projectile:fire", &"burst:ice", &"beam:dark"]:
		var event := _event(spec, &"skill")
		_expect(ActionAnimScript.template_for(event) == String(spec).split(":")[0], "%s 模板选择" % spec)
		_expect(anim.duration_seconds(event) <= 2.0, "%s 技能时间轴不超过2s" % spec)
		await anim.play(event, 8.0, false)
		_expect(camera.size == camera_size and attacker.global_position.is_equal_approx(attacker_position), "%s 倍速播放后状态恢复" % spec)

	_check_npc_dodges(camera)
	_check_enemy_archers(camera)
	var thrower := UnitSprite3D.new()
	root.add_child(thrower)
	var mage := _unit(&"thrower", &"player", Vector2i.ZERO)
	mage.classId = &"mage"
	mage.jobOutfit = true
	thrower.setup_stage(mage, camera)
	_expect(thrower.has_throw_frames(), "换装术士具有专属投掷条")
	for side in [Vector3.LEFT, Vector3.RIGHT]:
		thrower.set_pose(CharacterSheet.POSE_THROW, side)
		var grip := thrower.throw_grip(5)
		var release := thrower.throw_grip(6)
		_expect((release - grip).dot(camera.global_basis.x) * side.x > 0, "松手点跟随投掷朝向")
		for i in 16:
			thrower.set_throw_frame(i)
			_expect(thrower.portrait.texture == UnitSprite3D.Sheet.Outfits.frame(thrower._character_id, "throw", i)
				and (thrower._held == null or not thrower._held.visible), "投掷帧 %d 空手" % i)
		thrower.set_pose(CharacterSheet.POSE_IDLE)
		_expect(thrower.get_pose() == CharacterSheet.POSE_IDLE and thrower.global_position == Vector3.ZERO, "投掷后归位")
	var presentation := preload("res://scripts/battle/battle_action_presentation.gd").new()
	root.add_child(presentation)
	await presentation._throw_item(thrower, Vector3.RIGHT, null, 2.0)
	_expect(thrower.get_pose() == CharacterSheet.POSE_THROW and thrower._throw_frame >= 6, "手里剑命中时已挥臂离手")
	await create_timer(0.3).timeout
	_expect(thrower.get_pose() == CharacterSheet.POSE_IDLE, "手里剑收势自动恢复待机")
	var grenade := preload("res://scripts/battle/grenade_fx.gd").new()
	root.add_child(grenade)
	await presentation._throw_item(thrower, Vector3.LEFT, grenade, 2.0)
	_expect(thrower.get_pose() == CharacterSheet.POSE_IDLE and grenade.frame == grenade.IMPACT
		and grenade.global_position.is_equal_approx(Vector3.LEFT), "炸弹落点与收势时序")
	grenade.free()
	presentation.free()
	thrower.free()
	var archer := UnitSprite3D.new()
	root.add_child(archer)
	var archer_unit := attacker_unit.duplicate(true)
	archer_unit.classId = &"archer"
	archer_unit.weapon = {"type": &"bow"}
	archer.setup_stage(archer_unit, camera, Vector3.RIGHT)
	archer.global_position = attacker_position
	anim.setup({&"attacker": archer, &"target": guard}, camera, Callable())
	var shots: Array = []
	var on_arrow := func(node: Node):
		if node is Polygon2D:
			shots.append(archer._attack_frame)
			var left := guard.global_position.x < archer.global_position.x
			_expect(archer.global_position.is_equal_approx(target_position if left else attacker_position), "弓手原地放箭")
			_expect(archer.portrait.flip_h == left and archer._held.flip_h == left and archer._held._fx.flip_h == left,
				"身体、弓和放箭特效面向目标 left=%s" % left)
			_expect((cos(node.rotation) < 0) == left, "箭头面向目标")
			_expect(archer.portrait.texture == FreeCharacterSheet.Outfits.frame(archer._character_id, "bow_shoot", archer.attack_impact()), "放箭时使用拉弓动作")
	anim._effect_root.child_entered_tree.connect(on_arrow)
	var shot := _event(&"projectile:arrow")
	_expect(anim.duration_seconds(shot) > anim.duration_seconds(_event(&"projectile:fire")), "弓箭保留拉弓和飞行时间")
	_expect(ActionAnimScript._hurt_hold(guarded) == 0.0, "格挡不增加受伤硬直")
	var held_frames := []
	anim.impact_presented.connect(func(_hit):
		await create_timer(0.10).timeout
		var hurt := guard.portrait.texture
		await create_timer(0.10).timeout
		held_frames.append(guard.get_pose() == CharacterSheet.POSE_HURT and guard.portrait.texture == hurt)
	, CONNECT_ONE_SHOT)
	await anim.play(shot)
	_expect(held_frames == [true] and guard.get_pose() == initial_pose, "伤害命中后保持后仰帧并恢复待机")
	# 交换站位，保留向右的舞台默认朝向，右侧弓手应向左射击。
	archer.global_position = target_position
	guard.global_position = attacker_position
	await anim.play(shot, 4.0)
	anim._effect_root.child_entered_tree.disconnect(on_arrow)
	_expect(shots == [archer.attack_impact(), archer.attack_impact()], "左右弓手各在松弦帧发射一支箭")
	anim.setup({&"attacker": attacker, &"target": target}, camera, Callable())
	archer.free()
	guard.free()

	var finish_count := finishes.size()
	anim.play(normal, 1.0, true)
	_expect(not anim.is_playing() and finishes.size() == finish_count + 1, "skipped=true 同步完成并发出 finished")
	_expect(finishes.back()[&"skipped"], "finished 标记立即跳过")
	_expect(target.portrait.material_overlay == null and is_zero_approx(camera.h_offset)
		and is_zero_approx(camera.v_offset) and not anim.hit_feedback.is_processing(),
		"整体跳过应清除上次倍速命中残留的闪白和镜头抖动")
	_expect(attacker.global_position.is_equal_approx(attacker_position) and camera.size == camera_size, "立即跳过不留下显示/镜头偏移")

	finish_count = finishes.size()
	anim.play(normal, 1.0, false)
	await create_timer(0.04).timeout
	anim.skip()
	await process_frame
	_expect(not anim.is_playing() and finishes.size() == finish_count + 1, "播放中 skip 强制推进 tween 且 await 链路返回")
	_expect(finishes.back()[&"skipped"], "播放中跳过标记")
	_expect(attacker.global_position.is_equal_approx(attacker_position) and target.global_position.is_equal_approx(target_position), "播放中跳过恢复所有单位位置")

	# 无 IsoCamera、且视口没有任何当前相机时，只跳过镜头效果，不留伪信号或空引用。
	camera.current = false
	var null_anim = ActionAnimScript.new()
	root.add_child(null_anim)
	null_anim.setup({&"attacker": attacker, &"target": target}, null, Callable())
	await null_anim.play(normal, 8.0, false)
	_expect(not null_anim.is_playing(), "null 相机边界仍完成完整时间轴")
	_expect(
		camera.global_position.is_equal_approx(camera_position) and is_equal_approx(camera.size, camera_size),
		"null/普通 Camera3D 边界不产生额外位置或 size 写入"
	)
	null_anim.queue_free()

	var grid := GridSystem.new(1, 1, [[&"plain"]])
	grid.units[&"player"] = {&"faction": &"player"}
	grid.units[&"enemy"] = {&"faction": &"enemy"}
	# Load after autoloads enter the tree (TurnDirector references Sfx).
	var director = load("res://scripts/battle/turn_director.gd").new()
	director.grid = grid
	director.set_enemy_animation(2.5, false)
	director.set_hosting_animation(3.0, true)
	_expect(director.get_action_anim_options(&"enemy") == {&"anim_speed": 2.5, &"skip": false}, "敌方独立倍速选项")
	_expect(director.get_action_anim_options(&"player") == {&"anim_speed": 1.0, &"skip": false}, "非托管玩家不被敌方选项影响")
	director.hosting_active = true
	_expect(director.get_action_anim_options(&"player") == {&"anim_speed": 3.0, &"skip": true}, "托管倍速/跳过选项")
	director.set_pref(&"player", &"anim_speed", 4.0)
	_expect(director.get_action_anim_options(&"player")[&"anim_speed"] == 4.0, "单位 pref 可覆盖托管倍速")
	# ---- Settings 注入默认值：手动玩家 / 托管 / 敌方三档（battle.gd setup 后调用）----
	director.hosting_active = false
	director.set_anim_defaults(2.0, true)
	_expect(director.get_action_anim_options(&"player2") == {&"anim_speed": 2.0, &"skip": false}, "注入默认给手动玩家，skip 仅作用敌方")
	_expect(director.get_action_anim_options(&"enemy") == {&"anim_speed": 2.0, &"skip": true}, "注入默认给敌方倍速与跳过")
	_expect(director.get_action_anim_options(&"player")[&"anim_speed"] == 4.0, "pref 覆盖优先于注入默认")
	director.set_enemy_animation(1.5, false)
	_expect(director.get_action_anim_options(&"enemy") == {&"anim_speed": 1.5, &"skip": false}, "注入后 set_enemy_animation 仍可独立覆盖")
	# ---- Shift 临时倍速：采样点 = 每次调用 get_action_anim_options ----
	director.set_anim_defaults(1.0, false)
	await _press_shift(true)
	_expect(director.get_action_anim_options(&"player2") == {&"anim_speed": 2.0, &"skip": false}, "Shift 按住时手动玩家 1x→2x")
	_expect(director.get_action_anim_options(&"enemy")[&"anim_speed"] == 2.0, "Shift 对敌方同样 ×2")
	_expect(director.get_action_anim_options(&"player")[&"anim_speed"] == 8.0, "pref 4x + Shift 截到 8x")
	await _press_shift(false)
	_expect(director.get_action_anim_options(&"player2")[&"anim_speed"] == 1.0, "松开 Shift 恢复注入默认")
	director.free()
	# ---- 手动移动倍速（BattleMovement.move 经 move_along_path speed_scale）----
	# 1x 与 4x 走同一 sprite/路径：落位、逐步回调与完成回调语义不变，时长显著缩短。
	var move_steps := [0]
	var move_done := [0]
	var move_path: Array = [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]
	var move_step_cb := func(_cell: Vector2i) -> void:
		move_steps[0] += 1
	var move_done_cb := func() -> void:
		move_done[0] += 1
	var t0 := Time.get_ticks_msec()
	attacker.move_along_path(move_path, move_done_cb, move_step_cb, false, 1.0)
	while move_done[0] == 0:
		await process_frame
	var slow_ms := Time.get_ticks_msec() - t0
	var dest := attacker._b2_cell_world(Vector2i(3, 0))
	_expect(attacker.global_position.is_equal_approx(dest), "1x 手动移动落位末格")
	_expect(move_steps[0] == 3 and move_done[0] == 1, "1x 每格一步且恰好一次完成回调")
	attacker.global_position = Vector3(-0.7, 0.0, 0.0)
	move_steps[0] = 0
	t0 = Time.get_ticks_msec()
	attacker.move_along_path(move_path, move_done_cb, move_step_cb, false, 4.0)
	while move_done[0] == 1:
		await process_frame
	var fast_ms := Time.get_ticks_msec() - t0
	_expect(attacker.global_position.is_equal_approx(dest), "4x 手动移动落位末格")
	_expect(move_steps[0] == 3 and move_done[0] == 2, "4x 回调语义不变")
	_expect(slow_ms >= fast_ms * 2 and fast_ms > 0, "speed_scale=4 显著压缩移动时间（slow=%dms fast=%dms）" % [slow_ms, fast_ms])
	anim.queue_free()
	camera.queue_free()
	attacker.queue_free()
	target.queue_free()
	settings.battle_shake_flash = previous_shake
	print("== action_anim_contract: %s ==" % ("PASS" if failures == 0 else "FAIL(%d)" % failures))
	quit(failures)
