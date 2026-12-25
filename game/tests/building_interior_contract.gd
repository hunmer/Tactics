## building_interior_contract.gd — 室内 schema、旋转、阻挡、寻路与战场 JSON 加载。
extends SceneTree
const Interior = preload("res://scripts/core/building_interior.gd")
const Layout = preload("res://scripts/core/building_layout.gd")
const Catalog = preload("res://scripts/assets/user_asset_catalog.gd")
const BlockLayout = preload("res://scripts/core/block_layout.gd")
const Loader = preload("res://scripts/core/battlefield_loader.gd")
const Grid = preload("res://scripts/systems/grid_system.gd")

var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("INTERIOR_FAIL: " + message)

func house() -> Dictionary:
	var render: Dictionary = Catalog.default_render()
	render["direction_mode"] = "four_directions"
	render["footprint"] = {"w": 6, "h": 6}
	render["interior"] = {"enabled": true, "rows": ["######", "#....#", "#.F..#", "#....#", "#....#", "##D###"], "reveal_zoom": 1.8, "hide_zoom": 1.5}
	return Catalog.make_descriptor("house", "building", "房屋", [], "sheet.png", "a".repeat(64), 100, 2048, 512, render)

func _run() -> void:
	var descriptor: Dictionary = house()
	var interior: Dictionary = descriptor["render"]["interior"]
	expect(Catalog.validate_descriptor(descriptor, "house").is_empty(), "合法房屋描述符")
	for kind: String in ["rows_missing", "row_count", "row_width", "character", "open_edge", "door_missing", "inner_door", "corner_door", "disconnected", "nan", "inverted", "enabled_type"]:
		var bad: Dictionary = interior.duplicate(true)
		match kind:
			"rows_missing": bad.erase("rows")
			"row_count": bad["rows"].pop_back()
			"row_width": bad["rows"][1] = "#...#"
			"character": bad["rows"][1] = "#..X.#"
			"open_edge": bad["rows"][0] = "##.###"
			"door_missing": bad["rows"][5] = "######"
			"inner_door": bad["rows"][1] = "#D...#"
			"corner_door": bad["rows"][0] = "D#####"
			"disconnected": bad["rows"][4] = "######"
			"nan": bad["reveal_zoom"] = NAN
			"inverted": bad["hide_zoom"] = 2.0
			"enabled_type": bad["enabled"] = "yes"
		expect(not Interior.validate(bad, {"w": 6, "h": 6}).is_empty(), "拒绝非法室内 " + kind)
	var assets: Dictionary = {"house": descriptor}
	for rotation: int in 4:
		var entry: Dictionary = {"instance_id": "house1", "asset_id": "house", "x": 2, "y": 2, "rotation": rotation}
		expect(Layout.occupied_cells(entry, assets).size() == 36, "四向保持完整36格占地")
		var blocks: Array[Vector2i] = Layout.blocking_cells(entry, assets)
		expect(blocks.size() == 36, "旧室内数据不再打开房屋占地")
		var grid := Grid.new(12, 12, _terrain())
		grid.apply_buildings([entry], assets)
		var floor_cell := Interior.cell_at(entry, Vector2i(2, 4), Vector2i(6, 6))
		expect(not grid.can_stand(floor_cell.x, floor_cell.y), "旧地板不可直接进入")
	var demo := preload("res://tools/house_demo.gd").document()
	var loaded := Loader.load_battlefield_inline(JSON.parse_string(JSON.stringify(demo)))
	expect(loaded.ok, "门绑定随 JSON 往返 " + str(loaded.get("error", "")))
	for change in [{"arrivalX": -1}, {"x": 2}, {"x": 7, "y": 7}, {"targetDoorId": ""}, {"buildingId": "missing"}]:
		var bad := demo.duplicate(true)
		bad.doors[0].merge(change, true)
		expect(not Loader.load_battlefield_inline(bad).ok, "拒绝非法房门 " + str(change))
	demo.doors.append(demo.doors[0].duplicate())
	expect(not Loader.load_battlefield_inline(demo).ok, "拒绝重复门")
	var old: Dictionary = descriptor.duplicate(true)
	old["render"].erase("interior")
	var entry: Dictionary = {"instance_id": "old", "asset_id": "old", "x": 0, "y": 0, "rotation": 0}
	expect(Layout.blocking_cells(entry, {"old": old}).size() == 36, "旧建筑保持全占地阻挡")
	var disabled: Dictionary = descriptor.duplicate(true)
	disabled["render"]["interior"] = {"enabled": false}
	expect(Layout.blocking_cells(entry, {"old": disabled}).size() == 36, "关闭入内恢复旧行为")
	print("BUILDING_INTERIOR_CONTRACT %s checks=%d" % ["PASS" if failures == 0 else "FAIL", checks])
	quit(0 if failures == 0 else 1)

func _terrain() -> Array:
	var rows := []
	for y in 12:
		var row := []
		row.resize(12)
		row.fill(&"plain")
		rows.append(row)
	return rows
