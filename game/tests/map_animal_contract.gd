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
		for sheet: Texture2D in [animal._idle, animal._move]:
			var img := sheet.get_image()
			var size := Vector2i(img.get_width() / animal.hframes, img.get_height() / animal.vframes)
			for i in range(8):
				var p := Vector2i(i % animal.hframes, i / animal.hframes) * size
				check(img.get_region(Rect2i(p, size)).get_used_rect().has_area(), sheet.resource_path + str(i))
		animal._process(2.0)
		check(animal.target == end and reserved.size() == 2, id + " 水陆与占位")
		animal._process(0.25)
		check(animal.position != animal._point(start), id + " 平滑移动")
		animal._process(2.0)
		check(animal.cell == end and reserved.size() == 1, id + " 到达")
		reserved[start] = true
		animal._process(4.0)
		check(animal.target == end, id + " 无路等待")
		animal.free()
	check(renderer.grid.units.is_empty(), "不占用战斗单位")
	renderer.free()
	print("MAP_ANIMAL_CONTRACT_", "OK" if not failures else "FAIL")
	quit(0 if not failures else 1)
