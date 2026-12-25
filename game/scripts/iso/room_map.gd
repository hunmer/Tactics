## 房间使用局部棋盘；只在与战场交接角色、寻路和拾取时转换坐标。
extends Node3D

const Iso = preload("res://scripts/iso/iso_projection_3d.gd")
const S := Iso.GRID_STEP
var grid: GridSystem
var origin: Vector2i
var level: int
var exits := {}
var _materials := {}


func build(entry: Dictionary, anchor: Vector2i, height: int) -> void:
	name = "RoomMap"
	origin = anchor
	level = height
	position = Iso.grid_to_world(origin, level)
	var rows: Array = entry.visual.interior.rows
	var size := Vector2i(rows[0].length(), rows.size())
	var layout := {"rotation": entry.get("rotation", 0)}
	var extent := size if int(layout.rotation) % 2 == 0 else Vector2i(size.y, size.x)
	var terrain := []
	for y in extent.y:
		var row := []
		row.resize(extent.x)
		row.fill(&"plain")
		terrain.append(row)
	grid = GridSystem.new(extent.x, extent.y, terrain)
	var center := Iso.grid_to_world(extent - Vector2i.ONE) * 0.5
	_box(center + Vector3.DOWN * 0.16, Vector3(extent.x * S, 0.26, extent.y * S), "493039")
	_box(center + Vector3.DOWN * 0.045, Vector3(extent.x * S + 0.04, 0.055, extent.y * S + 0.04), "946045")
	for y in size.y:
		for x in size.x:
			var cell := BuildingInterior.cell_at(layout, Vector2i(x, y), size)
			var symbol: String = rows[y][x]
			var p := Iso.grid_to_world(cell)
			if symbol in ["#", "F"]:
				grid.building_cells["%d,%d" % [cell.x, cell.y]] = name
			_floorboards(p, cell)
			match symbol:
				"#": _wall(p, cell, extent)
				"F": _table(p)
				"D":
					var out := Vector2i.ZERO
					if cell.x == 0: out = Vector2i.LEFT
					elif cell.x == extent.x - 1: out = Vector2i.RIGHT
					elif cell.y == 0: out = Vector2i.UP
					else: out = Vector2i.DOWN
					exits[origin + cell + out] = origin + cell
					_door(p, out)


func contains(cell: Vector2i) -> bool:
	var local := cell - origin
	return grid.can_stand(local.x, local.y)


func center() -> Vector3:
	return position + Iso.grid_to_world(Vector2i(grid.width - 1, grid.height - 1)) * 0.5 + Vector3.UP * 0.38


func selectable(cell: Vector2i) -> bool:
	return contains(cell) or exits.has(cell)


func can_step(from: Vector2i, to: Vector2i) -> bool:
	return contains(to) or exits.get(to) == from


func path(from: Vector2i, to: Vector2i, outdoor: GridSystem) -> Array:
	var goal: Vector2i = exits.get(to, to)
	if not contains(goal):
		return []
	var free := func(_a: Vector2i, b: Vector2i) -> bool:
		var cell := origin + b
		return outdoor.unit_at(cell.x, cell.y).is_empty()
	var route := grid.find_path(from - origin, goal - origin, &"foot", grid.width * grid.height, true, free)
	for i in route.size():
		route[i] += origin
	if not route.is_empty() and goal != to:
		route.append(to)
	return route


func _box(at: Vector3, size: Vector3, tint: String) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	if not _materials.has(tint):
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(tint)
		material.roughness = 0.9
		_materials[tint] = material
	mesh.material = _materials[tint]
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	add_child(part)


func _floorboards(p: Vector3, cell: Vector2i) -> void:
	const WOOD := ["b78056", "c28f64", "ca976e", "b98861", "d09a6c"]
	for i in 4:
		var plank := p + Vector3(0, -0.012, (i - 1.5) * S / 4)
		_box(plank, Vector3(S - 0.004, 0.024, S / 4 - 0.006), WOOD[(cell.x * 3 + cell.y + i * 2) % 5])


func _wall(p: Vector3, cell: Vector2i, extent: Vector2i) -> void:
	var x_edge := cell.x in [0, extent.x - 1]
	var z_edge := cell.y in [0, extent.y - 1]
	var corner := x_edge and z_edge
	var high := (cell.x == 0 or cell.y == 0) and cell.x != extent.x - 1 and cell.y != extent.y - 1
	var h := 1.23 if high else 0.22
	var post := corner or (high and (cell.x + cell.y) % 3 == 0)
	var w := 0.23 if post else 0.15
	var span := Vector3(w if x_edge else S, h, w if z_edge else S)
	if corner:
		var inward := Vector3(1 if cell.x == 0 else -1, 0, 1 if cell.y == 0 else -1)
		for axis in [Vector3.RIGHT, Vector3.BACK]:
			_box(p + inward * axis * S * 0.25 + Vector3.UP * h * 0.5,
				Vector3(0.15, h, 0.15) + axis * (S * 0.5 - 0.15), "794c34")
	_box(p + Vector3.UP * h * 0.5, span, "674035" if corner else "e3bd86")
	for y in [0.07, h]:
		_box(p + Vector3.UP * y, Vector3(span.x + 0.034, 0.09, span.z + 0.034), "754631")
	if post:
		_box(p + Vector3.UP * h * 0.5, Vector3(0.25, h + 0.09, 0.25), "583637")
	if high and not corner:
		var along := Vector3.RIGHT if z_edge else Vector3.BACK
		var normal := Vector3.BACK if z_edge else Vector3.RIGHT
		var mid := p + normal * 0.105 + Vector3.UP * 0.69
		_box(mid, along * 0.46 + normal * 0.04 + Vector3.UP * 0.59, "704131")
		_box(mid + normal * 0.026, along * 0.39 + normal * 0.02 + Vector3.UP * 0.51, "ffd58a")
		for offset in [-0.1, 0.1]:
			_box(mid + normal * 0.044 + along * offset, along * 0.022 + normal * 0.02 + Vector3.UP * 0.52, "80513b")
		_box(mid + normal * 0.044, along * 0.4 + normal * 0.02 + Vector3.UP * 0.026, "80513b")


func _table(p: Vector3) -> void:
	_box(p + Vector3.UP * 0.33, Vector3(0.66, 0.075, 0.53), "693d31")
	for x in [-0.25, 0.25]:
		for z in [-0.2, 0.2]:
			_box(p + Vector3(x, 0.15, z), Vector3(0.068, 0.3, 0.068), "54312c")
	_box(p + Vector3(0.1, 0.375, 0.04), Vector3(0.25, 0.015, 0.18), "f7dfad")
	_box(p + Vector3(-0.19, 0.46, -0.1), Vector3(0.09, 0.19, 0.09), "fff0ad")
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("ffb359")
	lamp.light_energy = 1.65
	lamp.omni_range = 2.7
	lamp.position = p + Vector3(-0.19, 0.63, -0.1)
	add_child(lamp)


func _door(p: Vector3, out: Vector2i) -> void:
	var forward := Vector3(out.x, 0, out.y)
	var side := Vector3(-out.y, 0, out.x)
	_box(p + Vector3.UP * 0.003, Vector3(S, 0.006, S), "9b3833")
	for offset in [-0.27, 0.27]:
		_box(p + forward * offset + Vector3.UP * 0.007, side.abs() * S + forward.abs() * 0.04 + Vector3.UP * 0.002, "f6bf71")
	_box(p + forward * 0.55 + Vector3.DOWN * 0.1, side.abs() * S + forward.abs() * 0.39 + Vector3.UP * 0.14, "965637")
