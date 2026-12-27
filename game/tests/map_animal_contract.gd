extends SceneTree

const Animal = preload("res://scripts/iso/map_animal.gd")
const Loader = preload("res://scripts/core/battlefield_loader.gd")
var failures := 0


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _initialize() -> void:
	call_deferred("_run")


func _check_material(animal: Animal, normal: Texture2D) -> void:
	var material := animal.material_override as ShaderMaterial
	check(animal.shaded and material != null, animal.species + " 使用受光材质")
	if not material:
		return
	check(material.get_shader_parameter("albedo") == animal.texture, animal.species + " 动作底图同步")
	check(normal != null and normal.get_size() == animal.texture.get_size()
			and material.get_shader_parameter("normals") == normal, animal.species + " 动作法线同步")


func _run() -> void:
	var result := Loader.load_battlefield_inline({
		"rows": ["..ww.."],
		"playerUnits": [{"class": "swordsman", "x": 4, "y": 0}],
		"enemyUnits": [{"class": "swordsman", "x": 5, "y": 0}],
		"animals": [{"species": "dog", "x": 0.0, "y": 0}, null, {"species": "fox", "x": -1, "y": 0}],
	})
	if not result.ok:
		push_error(result.error)
		quit(1)
		return
	check(result.chapter.animals.size() == 1, "过滤非法坐标")
	var renderer := BattlefieldRenderer.new()
	renderer.grid = GridSystem.new(6, 1, result.chapter.map)
	for id in Animal.LAND + Animal.FISH:
		var animal := Animal.new()
		var reserved := {}
		var start := Vector2i(2 if id in Animal.FISH else 1, 0)
		var end := Vector2i(3 if id in Animal.FISH else 0, 0)
		root.add_child(animal)
		check(animal.setup(id, start, renderer, reserved), id + " 初始化")
		_check_material(animal, animal._idle_normal)
		if id == "frog":
			check(is_zero_approx(animal.get_item_rect().position.y), "青蛙待机帧底边贴地")
		var key := "%d,%d" % [end.x, end.y]
		renderer.grid.building_cells[key] = "house"
		animal._choose_step(2147483647)
		check(animal.target == start and not reserved.has(end), id + " 不进入建筑阻挡格")
		renderer.grid.building_cells.erase(key)
		for sheet: Texture2D in [animal._idle, animal._move]:
			var img := sheet.get_image()
			var size := Vector2i(img.get_width() / animal.hframes, img.get_height() / animal.vframes)
			for i in range(8):
				var p := Vector2i(i % animal.hframes, i / animal.hframes) * size
				check(img.get_region(Rect2i(p, size)).get_used_rect().has_area(), sheet.resource_path + str(i))
		animal._process(2.0)
		_check_material(animal, animal._move_normal)
		if id == "frog":
			check(is_zero_approx(animal.get_item_rect().position.y), "青蛙起跳帧底边贴地")
		check(animal.target == end and reserved.size() == 2, id + " 水陆与占位")
		animal._process(0.25)
		check(animal.position != animal._point(start), id + " 平滑移动")
		if id in ["rabbit", "frog"]:
			check(animal.position.y > animal._point(start).y, id + " 跳跃离地")
		animal._process(2.0)
		_check_material(animal, animal._idle_normal)
		check(animal.cell == end and reserved.size() == 1, id + " 到达")
		if id == "frog":
			check(is_zero_approx(animal.get_item_rect().position.y), "青蛙落地后恢复待机锚点")
		reserved[start] = true
		animal._process(4.0)
		check(animal.target == end, id + " 无路等待")
		animal.free()
	check(renderer.grid.units.is_empty(), "不占用战斗单位")
	var camera := preload("res://scripts/iso/isometric_camera_3d.gd").new()
	root.add_child(camera)
	var cells := {}
	var ambient := preload("res://scripts/iso/ambient_animals.gd").new(renderer, camera, cells)
	root.add_child(ambient)
	check("hedgehog" in ambient._species_at(Vector2i.ZERO), "草地出现刺猬")
	var shore := ambient._species_at(Vector2i(1, 0))
	check("duck" in shore and "egret" in shore and "boar" not in shore, "岸边出现水鸟")
	check(ambient._species_at(Vector2i(2, 0)) == Animal.FISH, "水中只生成鱼")
	ambient._rng.seed = 42
	ambient._process(1.0)
	check(ambient.get_child_count() == 1, "镜头附近随机生成")
	if ambient.get_child_count() == 1:
		var visitor := ambient.get_child(0) as Animal
		visitor._wait = 1.0
		check(visitor._lifetime >= 120.0 and visitor._lifetime <= 240.0, "随机动物停留 2～4 分钟")
		check(visitor.modulate.a == 0.0, "初始透明")
		visitor._process(0.6)
		check(is_equal_approx(visitor.modulate.a, 0.5), "渐显")
		visitor._process(1.4)
		check(visitor.modulate.a == 1.0 and cells.size() == 2, "移动时完全可见")
		var at := visitor.cell
		var unit := {&"position": Vector2i(-1, -1), &"id": "test"}
		renderer.grid.place_unit(unit, at.x, at.y)
		check(renderer.grid.unit_at(at.x, at.y) == unit, "棋子可落在动物所在格")
		visitor._process(visitor._lifetime - 2.6)
		check(is_equal_approx(visitor.modulate.a, 0.5), "渐隐")
		visitor._process(0.7)
		check(visitor.is_queued_for_deletion() and cells.is_empty(), "消失后清理避让表")
	renderer.grid = GridSystem.new(6, 1, [[&"forest", &"grass", &"plain", &"plain", &"plain", &"village"]])
	var woods := ambient._species_at(Vector2i(1, 0))
	check("boar" in woods and "raccoon" in woods and "duck" not in woods, "林缘出现野猪和浣熊")
	check("calico_cat" in ambient._species_at(Vector2i(5, 0)), "村庄出现三花猫")
	_test_flee(renderer)
	_test_bird_facing(renderer)
	_test_building_clearance(renderer)
	ambient.free()
	camera.free()
	renderer.free()
	print("MAP_ANIMAL_CONTRACT_", "OK" if not failures else "FAIL")
	quit(0 if not failures else 1)


func _test_bird_facing(renderer: BattlefieldRenderer) -> void:
	renderer.grid = GridSystem.new(2, 1, [[&"plain", &"plain"]])
	var bird := Animal.new()
	root.add_child(bird)
	check(bird.setup("bird", Vector2i.ZERO, renderer, {}), "鸽子初始化")
	bird._process(2.0)
	bird._process(0.2)
	check(bird.target == Vector2i.RIGHT and not bird.flip_h, "鸽子向右走时保持原图朝向")
	renderer.grid.place_unit({&"position": Vector2i(-1, -1), &"id": "walker"}, 1, 0)
	bird._process(0.16)
	check(bird.target == Vector2i.ZERO and bird.flip_h, "鸽子途中向左掉头时同步翻转")
	bird.free()


func _test_building_clearance(renderer: BattlefieldRenderer) -> void:
	renderer.grid = GridSystem.new(3, 2, [[&"plain", &"plain", &"plain"], [&"plain", &"plain", &"plain"]])
	renderer.grid.building_cells["2,1"] = "house"
	var animal := Animal.new()
	var reserved := {}
	check(not animal.setup("dog", Vector2i(2, 0), renderer, reserved), "建筑邻格不能生成动物")
	check(not animal.setup("dog", Vector2i(1, 0), renderer, reserved), "建筑斜角不能生成动物")
	check(animal.setup("dog", Vector2i.ZERO, renderer, reserved), "隔一格可以生成动物")
	reserved[Vector2i.DOWN] = true
	animal._choose_step(2147483647)
	check(animal.target == Vector2i.ZERO, "闲逛时不进入建筑斜角")
	renderer.grid.building_cells.clear()
	animal._choose_step(2147483647)
	check(animal.target == Vector2i.RIGHT, "移除建筑后邻格恢复可用")
	animal.free()


func _test_flee(renderer: BattlefieldRenderer) -> void:
	var animal := Animal.new()
	root.add_child(animal)
	var reserved := {}
	check(animal.setup("raccoon", Vector2i(2, 0), renderer, reserved), "浣熊初始化")
	animal._wait = 3.0
	var unit := {&"position": Vector2i(-1, -1), &"id": "walker"}
	renderer.grid.place_unit(unit, 0, 0)
	renderer.grid.building_cells["4,0"] = "house"
	animal._process(0.1)
	check(animal.target == animal.cell, "逃跑时也不进入建筑邻格")
	renderer.grid.building_cells.clear()
	animal._process(0.2)
	check(animal.target == Vector2i(3, 0), "两格内打断等待并远离角色")
	animal._process(0.3)
	check(animal.cell == Vector2i(3, 0), "加速逃跑")
	animal._process(0.2)
	check(animal.target == animal.cell, "离开警戒范围后恢复等待")
	renderer.grid.place_unit(unit, 2, 0)
	reserved[Vector2i(4, 0)] = true
	animal._process(0.2)
	check(animal.target == animal.cell, "退路被堵时不穿过角色或其他动物")
	reserved.erase(Vector2i(4, 0))
	animal._process(0.2)
	renderer.grid.place_unit(unit, 4, 0)
	animal._process(0.16)
	check(animal.target == Vector2i(3, 0), "角色进入目标格时途中调头")
	animal._process(0.3)
	check(reserved.size() == 1 and reserved.has(animal.cell), "调头后释放目标格")
	animal.free()
