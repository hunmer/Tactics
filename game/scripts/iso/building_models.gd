extends RefCounted
## 模型挂在地形根下。实景模型自行投影，四向图回退时恢复地基代理。
const Iso = preload("res://scripts/iso/iso_projection_3d.gd")
const ModelView = preload("res://scripts/iso/building_model_view.gd")
## 只匹配指定地图与实例，原图版本变化时单独回退。桥的两条通道由地图控制。
const CEDAR := {
	"asset_id": "ch03_cedar_cottage",
	"sha256": "03cb5ffc02bc797cfd799835ddd3c815ad5807047f010d8056ec158d4fbb13f1",
	"path": "res://assets/buildings/ch03_cedar_cottage/cedar.glb",
	"footprint": Vector2(4.063, 6.0), "pixels_per_meter": 59.515,
}
const SLATE := {
	"asset_id": "ch03_slate_cottage",
	"sha256": "548fb7c587d24123a4c24e62492c630af15cc32888859f9483cb12b950a5f774",
	"path": "res://assets/buildings/ch03_slate_cottage/model.glb",
	"footprint": Vector2(4, 6), "pixels_per_meter": 59.0,
}
const WAGON := {
	"asset_id": "ch03_iron_cage_wagon",
	"sha256": "7a791a6ab75900f77e87e2d8deb7439cab18ac0ad991c28c7495cae0f7010ef6",
	"path": "res://assets/buildings/ch03_iron_cage_wagon/model.glb", "footprint": Vector2(3, 2),
}
const CRATES := {
	"asset_id": "ch03_plaza_grain_crates",
	"sha256": "f869c666e484e6c7551ff2bba4e5ab5c3a0fa72f4d95a296e5fea7820a770260",
	"path": "res://assets/buildings/ch03_plaza_grain_crates/model.glb", "footprint": Vector2(2, 2),
}
const WALL := {
	"asset_id": "ch03_low_fieldstone_wall",
	"sha256": "4c34dc36e009f54dbb7959d888a2adece3384a0de73ae3600ccb19183cb784d3",
	"path": "res://assets/buildings/ch03_low_fieldstone_wall/model.glb", "footprint": Vector2(4, 1),
}
const BRIDGE := {
	"asset_id": "ch03_village_stone_bridge",
	"sha256": "03f265e0ffa9cf33be6f7f08ac5a52d7f5b04992df5ae202ff2bfed132752390",
	"path": "res://assets/buildings/ch03_village_stone_bridge/model.glb", "footprint": Vector2(5, 4),
	"bridge_rows": ["#####", "D...D", "D...D", "#####"],
}
const PILOTS := {
	"amber_steps_town": {
		"steps_inn": {
			"asset_id": "amber_inn", "footprint": Vector2(3, 4),
			"sha256": "e68712b070ace09b1906b7ed9e7fe131c12cdc5624734c7160afefea1114050e",
			"path": "res://assets/buildings/amber_inn/model.glb",
		},
		"steps_chapel": {
			"asset_id": "amber_chapel", "footprint": Vector2(3, 3),
			"sha256": "90a25c741dbc3f3a855da7109b4824ee5413b2c87ec8e502e35d8cb8b82afa86",
			"path": "res://assets/buildings/amber_chapel/model.glb",
		},
		"steps_bakery": {
			"asset_id": "amber_bakery", "footprint": Vector2(3, 3),
			"sha256": "d3548b0535242c3df432b03ac2aa4c309e98485cf32af8e67c0eb9405e589c65",
			"path": "res://assets/buildings/amber_bakery/model.glb",
		},
		"steps_shop": {
			"asset_id": "amber_shop", "footprint": Vector2(3, 3),
			"sha256": "51874c72a86b6911e7e3525ffd764681494c7ebbd7658b27476b83af0ba8c582",
			"path": "res://assets/buildings/amber_shop/model.glb",
		},
		"steps_depot": {
			"asset_id": "amber_depot", "footprint": Vector2(3, 3),
			"sha256": "5ff4ce0545e26868ce57a18089e9d0ea0ee288701f1abb5bcc3cc54909ec7d60",
			"path": "res://assets/buildings/amber_depot/model.glb",
		},
		"steps_stall": {
			"asset_id": "amber_stall", "footprint": Vector2(2, 1),
			"sha256": "8f3253d6cdd159abdf940eb2dce94065b83b3a979542b7f34fa7e6e48b1093fe",
			"path": "res://assets/buildings/amber_stall/model.glb",
		},
		"steps_trough": {
			"asset_id": "amber_trough", "footprint": Vector2(1, 2),
			"sha256": "e93bbac4e74981f922cdf4e7ff27d60d65127262e03dcefa201a08678df6f4fa",
			"path": "res://assets/buildings/amber_trough/model.glb",
		},
	},
	"ch03_pine_wind_village": {
		"ch03_cedar_north": CEDAR, "ch03_cedar_south": CEDAR,
		"ch03_slate_north": SLATE, "ch03_slate_south": SLATE,
		"ch03_cage_north": WAGON, "ch03_cage_south": WAGON,
		"ch03_crates_north": CRATES, "ch03_crates_south": CRATES,
		"ch03_wall_nw": WALL, "ch03_wall_ne": WALL, "ch03_wall_se": WALL,
		"ch03_bridge_west": BRIDGE,
	},
}

var mapping := {}
var instances := {}
var _views := {}


func clear() -> void:
	for model in instances.values():
		if is_instance_valid(model):
			model.free()
	_views.clear()
	instances.clear()


func advance(delta: float, camera: Camera3D, targets: Array[Sprite3D], atmosphere: Node3D) -> void:
	for id in _views:
		for view: ModelView in _views[id]:
			view.advance(delta, camera, targets, atmosphere)


func update(parent: Node3D, entry: Dictionary, origin: Vector2i, surface: Callable) -> bool:
	if _place(parent, entry, origin, surface):
		return true
	remove(String(entry.get("instance_id", "")))
	return false


func remove(id: String) -> void:
	if instances.has(id):
		instances[id].free()
		_views.erase(id)
		instances.erase(id)


func _place(parent: Node3D, entry: Dictionary, origin: Vector2i, surface: Callable) -> bool:
	var id := String(entry.get("instance_id", ""))
	if parent == null or id.is_empty() or not mapping.has(id):
		return false
	var spec: Dictionary = mapping[id]
	var visual: Dictionary = entry.visual
	var asset := String(entry.get("asset_id", ""))
	if asset.is_empty() or spec.get("asset_id", "") != asset or visual.get("missing", false) \
			or String(spec.get("sha256", "")).length() != 64 or spec.sha256 != visual.get("source_sha256", null):
		return false
	var interior: Dictionary = visual.get("interior", {})
	var bridge := spec.has("bridge_rows")
	if bridge != bool(interior.get("enabled", false)) or (bridge and interior.get("rows", []) != spec.bridge_rows):
		return false
	var base: Vector2 = spec.get("footprint", Vector2.ZERO)
	if not base.is_finite() or base.x <= 0 or base.y <= 0:
		return false
	var size := BuildingLayout.footprint_size(entry, {asset: {"render": visual}})
	var rotation := posmod(int(entry.get("rotation", 0)), 4)
	var local_size := Vector2(size.y, size.x) if rotation % 2 else Vector2(size)
	if bridge and local_size != base:
		return false
	var level := INF
	for y in size.y:
		for x in size.x:
			# 只允许桥栏下为水格。两条通道必须保持同高的可站立路面。
			var side := x if rotation % 2 else y
			var railing := bridge and (side == 0 or side == int(base.y) - 1)
			var height := float(surface.call(origin + Vector2i(x, y), railing))
			if not is_finite(height) or (is_finite(level) and height != level):
				return false
			level = height
	var factor := minf(local_size.x / base.x, local_size.y / base.y) * Iso.GRID_STEP
	# 反推模型沿用原画的像素标尺与四向图的显示倍率，网格仍按原占地判定。
	if spec.has("pixels_per_meter"):
		var footprint: Dictionary = visual.footprint
		var scale: float = float(entry.get("scale", 1.0)) * (size.x + size.y) / (footprint.w + footprint.h)
		factor = float(spec.pixels_per_meter) * float(visual.directions[0].display_scale) * scale / Iso.TILE_PIXELS
	if factor <= 0 or not is_finite(factor):
		return false
	var model: Node3D = instances.get(id)
	if model == null:
		var path := String(spec.get("path", ""))
		if not ResourceLoader.exists(path, "PackedScene"):
			return false
		var scene := load(path) as PackedScene
		if scene == null or not scene.can_instantiate():
			return false
		var root := scene.instantiate()
		if root == null:
			return false
		var meshes := root.find_children("*", "MeshInstance3D", true, false)
		if root is MeshInstance3D:
			meshes.append(root)
		if not root is Node3D or meshes.is_empty():
			root.free()
			return false
		for mesh: MeshInstance3D in meshes:
			if mesh.mesh == null or mesh.mesh.get_surface_count() == 0:
				root.free()
				return false
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if parent.atmosphere != null else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model = root
		parent.add_child(model)
		instances[id] = model
		if parent.atmosphere != null:
			_views[id] = []
			for mesh: MeshInstance3D in meshes:
				_views[id].append(ModelView.new(mesh, parent.atmosphere, bridge))
	var center := Vector2(origin) + (Vector2(size) - Vector2.ONE) * 0.5
	# BuildingInterior.cell_at 的 +1 把入口从 +Z 转到 -X。
	model.transform = Transform3D(Basis(Vector3.UP, -rotation * PI / 2.0).scaled(Vector3.ONE * factor),
		Iso.visual_to_world(center, level))
	return true
