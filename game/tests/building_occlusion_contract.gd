## building_occlusion_contract.gd — 真实建筑、单位组、renderer 常规帧驱动的遮挡与恢复。
extends SceneTree

const Renderer = preload("res://scripts/iso/battlefield_renderer.gd")
const Adapter = preload("res://scripts/assets/user_asset_visual_adapter.gd")
const Camera = preload("res://scripts/iso/isometric_camera_3d.gd")
var failures: int = 0
var checks: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: " + message)

func _unit() -> UnitSprite3D:
	var unit := UnitSprite3D.new()
	unit.portrait = Sprite3D.new()
	var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	unit.portrait.texture = ImageTexture.create_from_image(image)
	unit.portrait.pixel_size = 1.0 / 32.0
	unit.portrait.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	unit.add_child(unit.portrait)
	root.add_child(unit)
	return unit

func _run() -> void:
	var camera := Camera.new()
	root.add_child(camera)
	await process_frame
	var renderer := Renderer.new()
	root.add_child(renderer)
	renderer.enable_environment()
	renderer.set_process(false)
	var adapter := Adapter.new("user://tmp/building_occlusion_empty")
	var demo: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/battlefields/building_demo.json"))
	var descriptor: Dictionary = demo["user_assets"].values()[0]
	var id: String = descriptor["id"]
	var entries: Array = adapter.visual_for_buildings([{"asset_id": id, "x": 1, "y": 1, "rotation": 0}], {id: descriptor})
	renderer.set_building_visuals(entries, false)
	var map: Array = []
	for y: int in 6:
		var row: Array = []
		for x: int in 6:
			row.append(&"plain")
		map.append(row)
	renderer.setup(GridSystem.new(6, 6, map))
	var overlay := RangeOverlay.new()
	root.add_child(overlay)
	overlay.setup_world(overlay, renderer.grid, [], IsoCoords.to_screen, func(_x, _y): return 0)
	overlay.cursor_changed.connect(renderer.set_battle_cursor)
	overlay.create_cursor_particles()
	for pos in [Vector2i(3, 3), Vector2i(2, 1), Vector2i(4, 2), Vector2i(-1, 0)]:
		overlay.update_cursor_particles(pos.x, pos.y, true)
		renderer._process(1.0)
		var expected := 0.2 if pos.x in [2, 3] else 1.0
		_expect(is_equal_approx(renderer._terrain_3d.get_prop_fade_alpha(Vector2i(1, 1)), expected),
			"光标%s按整栋建筑占地淡化或恢复" % pos)
	overlay.update_cursor_particles(0, 0, true)
	renderer._process(1.0)
	overlay.update_cursor_particles(0, 0, false)
	renderer._process(1.0)
	_expect(renderer._terrain_3d._prop_fades.is_empty(), "隐藏光标后恢复建筑")
	overlay.free()
	var unit: UnitSprite3D = _unit()
	unit.unit = {&"faction": &"player"}
	var npc: UnitSprite3D = _unit()
	npc.unit = {&"faction": &"other"}
	var other: UnitSprite3D = _unit()
	other.position = Vector3(100, 100, 100)
	var cell := Vector2i(1, 1)
	var terrain: Node3D = renderer._terrain_3d
	_expect(unit.is_in_group("building_occlusion_units"), "实际UnitSprite3D自动加入遮挡目标组")
	# 相交区域缩小到有效像素后仍按原 alpha 阈值判断，不能把极淡的边缘算作实体。
	var edge := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	edge.set_pixel(2, 2, Color(1, 1, 1, 2.0 / 255.0))
	edge.set_pixel(6, 6, Color(1, 1, 1, 3.0 / 255.0))
	var edge_entry := {"texture": ImageTexture.create_from_image(edge), "size_px": Vector2(8, 8)}
	var rect := Rect2(10, 20, 16, 16)
	_expect(not renderer._building_occlusion._opaque_overlap(edge_entry, rect, Rect2(12, 22, 6, 6))
		and renderer._building_occlusion._opaque_overlap(edge_entry, rect, Rect2(20, 30, 6, 6)),
		"局部扫描保留 0.01 透明度阈值和区域偏移")
	for quadrant: int in 4:
		camera.snap_to_angle(45.0 + 90.0 * quadrant)
		renderer.set_camera_quadrant(quadrant)
		var entry: Dictionary = terrain.get_prop_block_occlusion_data(cell)[0]
		var center: Vector3 = entry["center"]
		var back: Vector3 = camera.global_transform.basis.z
		# 模拟摊位为了避免穿地被前移到居民前方。
		var origins := {npc: Vector3.ZERO}
		entry.center = entry.anchor + back * 0.6
		npc.position = entry.anchor + back * 0.3
		var screen_pos := camera.unproject_position(npc.position)
		renderer.align_town_portraits(origins)
		_expect(back.dot(npc.portrait.global_position - entry.center) > 0.0, "象限%d前排居民不被摊位盖住" % quadrant)
		_expect(camera.unproject_position(npc.portrait.global_position).distance_to(screen_pos) < 0.01, "象限%d修正深度不改变屏幕位置" % quadrant)
		npc.position = entry.anchor - back * 0.3
		renderer.align_town_portraits(origins)
		_expect(npc.portrait.position.is_zero_approx(), "象限%d后排居民恢复自然遮挡" % quadrant)
		entry.center = center
		npc.position = center - back * 0.5
		unit.position = center + back * 0.5
		renderer._process(1.0)
		_expect(is_equal_approx(terrain.get_prop_fade_alpha(cell), 1.0), "象限%d只遮住中立居民时建筑保持不透明" % quadrant)
		unit.position = npc.position
		renderer._process(1.0)
		_expect(absf(terrain.get_prop_fade_alpha(cell) - 0.2) < 0.001, "象限%d建筑挡住角色实际淡化到20%%" % quadrant)
		var state: Dictionary = terrain._prop_fades[cell]
		var proxy: Sprite3D = state["sprites"][0]
		_expect(absf(proxy.modulate.a - 0.2) < 0.001 and bool(state["entries"][0]["hidden"]), "象限%d原实例隐藏且真实代理透明度20%%" % quadrant)
		renderer.building_fade_enabled = false
		renderer._process(1.0)
		_expect(not terrain._prop_fades.has(cell), "象限%d关闭淡化后原地恢复建筑原材质" % quadrant)
		renderer.building_fade_enabled = true
		renderer._process(1.0)
		_expect(is_equal_approx(terrain.get_prop_fade_alpha(cell), 0.2), "象限%d重新开启后原地恢复淡化" % quadrant)
		# 建筑重建后，常规帧必须重放遮挡目标。
		renderer.refresh_cell(cell.x, cell.y)
		renderer._process(1.0)
		_expect(absf(terrain.get_prop_fade_alpha(cell) - 0.2) < 0.001, "象限%d重建后遮挡继续淡化" % quadrant)
		unit.position = center + back * 0.5
		renderer._process(1.0)
		_expect(is_equal_approx(terrain.get_prop_fade_alpha(cell), 1.0), "象限%d队长离开遮挡区后居民仍在也恢复不透明" % quadrant)
		unit.position = center - back * 0.5 + camera.global_transform.basis.x * 20.0
		renderer._process(1.0)
		_expect(is_equal_approx(terrain.get_prop_fade_alpha(cell), 1.0), "象限%d屏幕不相交不淡化" % quadrant)
		# 单位位于方帧透明的左上角，不能因整图包围盒相交而误触。
		var half: Vector2 = entry["size_px"] * float(entry["display_scale"]) / 64.0
		unit.position = center - camera.global_transform.basis.x * (half.x - 0.1) + camera.global_transform.basis.y * (half.y - 0.1) - back * 0.5
		renderer._process(1.0)
		_expect(is_equal_approx(terrain.get_prop_fade_alpha(cell), 1.0), "象限%d建筑方帧透明角不误触淡化" % quadrant)
		unit.position = center - back * 0.5
		other.position = unit.position
		unit.hide()
		renderer._process(1.0)
		_expect(absf(terrain.get_prop_fade_alpha(cell) - 0.2) < 0.001, "象限%d另一角色仍被遮挡时保持淡化" % quadrant)
		other.hide()
		renderer._process(1.0)
		_expect(is_equal_approx(terrain.get_prop_fade_alpha(cell), 1.0), "象限%d所有可见角色离开后恢复" % quadrant)
		unit.show()
		other.show()
		other.position = Vector3(100, 100, 100)
		terrain.set_prop_fade_hold(cell, 0.1)
		renderer._process(1.0)
		_expect(absf(terrain.get_prop_fade_alpha(cell) - 0.1) < 0.001, "象限%d特写遮挡锁优先于常规淡化" % quadrant)
		terrain.clear_prop_fade_hold(cell)
	terrain.set_column_hidden(cell, true)
	renderer.set_camera_quadrant(0)
	_expect(terrain.get_prop_block_occlusion_data(cell).is_empty(), "换向时保留沉浸演出隐藏的地块")
	terrain.set_column_hidden(cell, false)
	renderer.set_camera_quadrant(1)
	var restored: Array = terrain.get_prop_block_occlusion_data(cell)
	_expect(restored.size() == 1 and restored[0].texture == entries[0].visual.directions[1].texture,
		"同帧解除隐藏并转向时只恢复当前方向的一个建筑实例")
	# 旋转后的 L 形地基只给实际占地上色，保留外伸格及缺口。
	entries[0].visual.footprint = {"w": 2, "h": 2, "cells": [[0, 0], [0, 1], [1, 1], [0, 2]]}
	entries[0].rotation = 1
	renderer.set_building_visuals(entries)
	var footprint := [Vector2i(0, 1), cell, Vector2i(2, 1), Vector2i(1, 2)]
	_expect(terrain._building_ground.size() == 4 and footprint.all(func(p): return terrain._building_ground.has(p)),
		"接触阴影随地基旋转，包含外伸格")
	terrain.flush()
	var boxes := terrain.find_children("FoundationCaster*", "MeshInstance3D", true, false)
	_expect(boxes.size() == footprint.size(), "每个实际占地格都有太阳投影，缺口保留")
	for box: MeshInstance3D in boxes:
		_expect(box.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and
			terrain.IsoProjection.world_to_grid(box.position) in footprint, "地基投影位于真实格且模型不可见")
	var batches := 0
	for node in terrain.find_children("*", "MultiMeshInstance3D", true, false):
		batches += 1
		_expect(node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "前移的建筑不投射太阳阴影")
	_expect(batches > 0, "存在实际建筑绘制批次")
	for p in footprint + [Vector2i(2, 2)]:
		var surface: Dictionary = terrain._cells[p]
		var group := {"vertices": [], "normals": [], "colors": [], "uvs": []}
		var block: Dictionary = surface.blocks[int(surface.surface_level)]
		var top := [Vector3.ZERO, Vector3.RIGHT, Vector3.RIGHT + Vector3.BACK, Vector3.BACK]
		terrain._add_surface(group, p, surface.surface_level, top, terrain.TOP_UV, block.texture, Color.WHITE, 0)
		var darkest := 1.0
		for color: Color in group.colors:
			darkest = minf(darkest, color.r)
		_expect((darkest < 0.9) == (p in footprint), "只在占地内压暗顶面 %s" % p)
	var gaps: Array[Rect2] = [Rect2(-1, 0, 1, 1), Rect2(1, 0, 1, 1)]
	var rim: float = terrain._shadow_strength(Vector2(0.14, 0.5), gaps)
	var fade: float = terrain._shadow_strength(Vector2(0.32, 0.5), gaps)
	var center: float = terrain._shadow_strength(Vector2(0.5, 0.5), gaps)
	_expect(is_zero_approx(rim) and fade > rim and fade < center and center > 0.2 and center < 0.28,
		"单格宽地基外缘内收，中心保留渐变阴影")
	var corner: Array[Rect2] = [Rect2(-1, -1, 1, 1)]
	_expect(is_equal_approx(terrain._shadow_strength(Vector2(0, 0.32), corner), fade),
		"凹角共享边与直边的羽化一致")
	# 两个分离的立柱共用矩形占地，切换透明通道模式后中间应保持无影。
	var sheet := Image.create(512, 128, false, Image.FORMAT_RGBA8)
	for q in 4:
		sheet.fill_rect(Rect2i(128 * q + 20, 20, 8, 40 + q * 5), Color.WHITE)
		sheet.fill_rect(Rect2i(128 * q + 96, 45, 8, 35), Color.WHITE)
	var sparse := descriptor.duplicate(true)
	sparse.width = 512
	sparse.height = 128
	sparse.render.shadow_mode = "alpha"
	sparse.render.footprint = {"w": 2, "h": 2}
	sparse.render.pivot_space = "frame"
	sparse.render.pivot = {"x": 0.5, "y": 0.625}
	sparse.render.ground_width_px = 96
	var visual := adapter.build_visual(sparse, sheet)
	entries[0].visual = visual
	renderer.set_building_visuals(entries)
	_expect(terrain._building_ground.is_empty(), "透明投影不叠加占地阴影")
	for q in 4:
		renderer.set_camera_quadrant(q)
		terrain.flush()
		var casters := terrain.find_children("BuildingSunCaster*", "MultiMeshInstance3D", true, false)
		_expect(casters.size() == 1 and terrain.find_children("FoundationCaster*", "", true, false).is_empty(),
			"切换到透明通道只保留当前朝向的太阳投影")
		if casters.size() != 1:
			continue
		var caster: MultiMeshInstance3D = casters[0]
		_expect(caster.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and
			caster.multimesh.instance_count == 16, "两个独立立柱各有八列，透明间隙无投影体")
		var shadows := terrain.find_children("BuildingAlphaShadow*", "MeshInstance3D", true, false)
		_expect(shadows.size() == 1, "视角切换只保留当前帧阴影")
		if shadows.size() != 1:
			continue
		var shadow: MeshInstance3D = shadows[0]
		var frame: Dictionary = visual.directions[posmod(q - 1, 4)]
		_expect(caster.multimesh == frame.shadow_caster, "投影轮廓跟随当前四向帧")
		var mask: Texture2D = shadow.mesh.material.albedo_texture
		_expect(mask == frame.alpha_shadow, "按相机和建筑相对朝向选取遮罩")
		var image := mask.get_image()
		_expect(image.get_pixel(100, 80).a > 0.4 and image.get_pixel(64, 80).a == 0.0 and image.get_pixel(100, 55).a == 0.0,
			"柱脚接地，透明缺口和柱身上方无投影")
		var anchor: Vector3 = terrain.get_prop_block_occlusion_data(cell)[0].anchor
		var foot := shadow.transform * Vector3(0, -shadow.mesh.size.y * 0.125, 0)
		_expect(Vector2(foot.x, foot.z).distance_to(Vector2(anchor.x, anchor.z)) < 0.001,
			"投影锚点不受建筑向镜头偏移影响")
	var pine := sparse.duplicate(true)
	pine.id = "pine_pine"
	pine.render.erase("shadow_mode")
	var tree_visual := adapter.build_visual(pine, sheet)
	entries[0].visual = tree_visual
	renderer.set_building_visuals(entries)
	terrain.flush()
	var trees := terrain.find_children("TreeSunCaster*", "MeshInstance3D", true, false)
	_expect(trees.size() == 1 and terrain._building_ground.is_empty(), "四向松树不使用方形地基")
	if trees.size() == 1:
		var tree: MeshInstance3D = trees[0]
		var mat: StandardMaterial3D = tree.mesh.material
		_expect(tree.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and
			mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR and
			mat.albedo_texture == tree_visual.directions[2].texture, "按当前树冠和树干透明轮廓投影")
	renderer.set_building_visuals([])
	terrain.flush()
	_expect(terrain.find_children("TreeSunCaster*", "", true, false).is_empty(), "移除树木清除投影")
	_expect(terrain.find_children("BuildingAlphaShadow*", "MeshInstance3D", true, false).is_empty(), "移除建筑清除透明投影")
	_expect(terrain._building_ground.is_empty(), "移除建筑清除地基阴影")
	_expect(terrain.find_children("BuildingSunCaster*", "", true, false).is_empty(), "移除建筑清除太阳投影")
	_check_relief(renderer, camera, unit, adapter)
	unit.queue_free()
	npc.queue_free()
	other.queue_free()
	renderer.queue_free()
	camera.queue_free()
	await process_frame
	_check_town_walk(descriptor)
	_expect(await preload("res://tests/fixtures/sfx_cleanup.gd").release(self), "退出前释放音效播放实例")
	print("BUILDING_OCCLUSION_CONTRACT %s checks=%d" % ["PASS" if failures == 0 else "FAIL", checks])
	quit(0 if failures == 0 else 1)


func _check_relief(renderer: Node, camera: Camera3D, unit: UnitSprite3D, adapter: RefCounted) -> void:
	var path := preload("res://scripts/studio/seed_content_pack.gd").readable_path("buildings/ch03_cedar_cottage/sheet.png")
	var source := Image.load_from_file(path)
	var descriptor := {
		"id": "ch03_cedar_cottage", "kind": "building", "sha256": FileAccess.get_sha256(path),
		"width": source.get_width(), "height": source.get_height(),
		"render": {"mode": "full", "direction_mode": "four_directions", "footprint": {"w": 3, "h": 3}},
	}
	var visual: Dictionary = adapter.build_visual(descriptor, source)
	descriptor.sha256 = "0".repeat(64)
	var replaced: Dictionary = adapter.build_visual(descriptor, source)
	_expect(not replaced.directions[0].has("relief_frame") and not replaced.directions[0].has("normal_texture"),
		"同名新素材不能继承旧材质")
	var terrain: Node = renderer._terrain_3d
	var cell := Vector2i(1, 1)
	renderer.set_building_visuals([{"cell": cell, "asset_id": descriptor.id, "visual": visual}])
	camera.toggle_map_projection()
	camera.focus_position = Vector3(4, 0, -2)
	for direction in 4:
		camera.snap_to_angle(45 + 90 * direction)
		renderer.set_camera_quadrant(direction)
		terrain.flush()
		var entry: Dictionary = terrain.get_prop_block_occlusion_data(cell)[0]
		var roof: ShaderMaterial = entry.multimesh.mesh.material
		_expect(roof.shader.get_shader_uniform_list().any(func(u): return u.name == "relief_map"),
			"建筑着色器可解析视差贴图参数")
		_expect(roof.get_shader_parameter("lit") and entry.relief_frame == direction, "四向法线和深度选择一致")
		var normal: Vector4 = roof.get_shader_parameter("normal_rect")
		_expect(normal.x == direction * 0.25 and normal.z == 0.25, "杉木屋转向后法线切至对应帧")
		var rect: Vector4 = roof.get_shader_parameter("relief_rect")
		_expect(rect.x == 0.25 * direction and rect.z == 0.25, "视差不跨图集边界")
		if direction == 0:
			var relief: Image = roof.get_shader_parameter("relief_map").get_image()
			_expect(relief.get_pixel(191, 132).b > 0.5 and relief.get_pixel(80, 50).b == 0,
				"杉木屋窗洞发光，屋顶不发光")
			_expect(relief.get_pixel(94, 172).r > relief.get_pixel(145, 58).r, "正面墙比远处屋顶更近")
		var back := camera.global_basis.z
		var base: Vector3 = entry.center - entry.depth_offset
		unit.position = base - back * 0.5
		renderer._process(1.0)
		_expect(terrain.get_prop_fade_alpha(cell) < 0.3, "透视下遮住角色时淡化")
		if terrain._prop_fades.has(cell):
			var proxy: ShaderMaterial = terrain._prop_fades[cell].sprites[0].material_override
			renderer.atmosphere.set_night(1.0)
			_expect(proxy.get_shader_parameter("relief_rect") == rect and proxy.get_shader_parameter("night") == 1.0,
				"淡化时同步遮蔽、窗灯和深度图")
			renderer.atmosphere.set_night(0.0)
		unit.position = entry.anchor + back * 0.1
		renderer.align_town_portraits({unit: Vector3.ZERO})
		_expect(camera.unproject_position(unit.position).distance_to(camera.unproject_position(unit.portrait.global_position)) < 0.01,
			"透视下避开建筑不移动脚点")
		renderer._process(1.0)
		_expect(is_equal_approx(terrain.get_prop_fade_alpha(cell), 1.0), "透视下前排角色不使建筑变透明")
		unit.portrait.position = Vector3.ZERO


func _check_town_walk(descriptor: Dictionary) -> void:
	var loaded := preload("res://scripts/core/battlefield_loader.gd").load_battlefield_inline({
		"mapType": "scene", "rows": ["......", "......", "......", "......", "......", "......"],
		"playerUnits": [{"classId": "swordsman", "x": 4, "y": 4}],
		"user_assets": {descriptor.id: descriptor},
		"buildings": [{"instance_id": "house", "asset_id": descriptor.id, "x": 2, "y": 2}],
	})
	if not loaded.ok:
		_expect(false, loaded.error)
		return
	var town = load("res://scripts/scenes/campaign_town.gd").new()
	town.chapter = loaded.chapter
	town.studio_preview = true
	root.add_child(town)
	var actor: UnitSprite3D = town.actor
	var camera: Camera3D = town.board.camera
	var back := camera.global_basis.z
	var house: Dictionary = town.renderer._terrain_3d.get_prop_block_occlusion_data(Vector2i(2, 2))[0]
	# 模拟大房屋防穿地前移的绘制平面，人物沿右墙往返，脚点始终在房屋前方。
	house.center = actor.portrait.global_position + back * 1.0
	for direction in [Vector2i.UP, Vector2i.DOWN]:
		var existing := get_processed_tweens()
		_expect(town.step(direction), "可沿右墙移动")
		var moves := get_processed_tweens().filter(func(t): return not existing.has(t))
		_expect(not moves.is_empty(), "沿墙移动应启动补间")
		for i in 6:
			# Godot 先运行节点 _process，再推进该帧的 Tween。
			var dt := UnitSprite3D.STEP_SECONDS / 6.0 + 0.00001
			town._process(dt)
			for move: Tween in moves:
				if move.is_valid():
					move.custom_step(dt)
			_expect(back.dot(actor.portrait.global_position - house.center) > 0.0,
				"沿墙%s第%d帧立绘应在建筑前" % [direction, i])
	town.free()
