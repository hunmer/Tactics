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

## 双钟河市按素材登记，全城实例共用。模型只在透视视角启用，正交视角保留四向原画。
## pixels_per_meter 沿用原画标尺；stretch 只沿墙长拉伸，拼缝对齐而墙高一致；water 允许整栋落在水面。
const CITIES := {
	"amber_city": {
		"ac_wine": {
			"sha256": "6a7aedfff6d5c9458dcf9ed7b78d63ab1d4c7a6b65b666ebd1131f4c19d5dc13",
			"path": "res://assets/buildings/ac_wine/model.glb", "footprint": Vector2(7, 8), "pixels_per_meter": 19.398,
		},
		"ac_twins": {
			"sha256": "75f9fa3c77c0238631c5d61150be0a8a9d1333bd7d69356fd8897d5ff021c8a5",
			"path": "res://assets/buildings/ac_twins/model.glb", "footprint": Vector2(8, 8), "pixels_per_meter": 19.407,
		},
		"ac_clay": {
			"sha256": "b9664355b315a8cab49bb69dc53b548211dba46f6d6a68f702022213f81a285c",
			"path": "res://assets/buildings/ac_clay/model.glb", "footprint": Vector2(7, 8), "pixels_per_meter": 19.147,
		},
		"ac_slate": {
			"sha256": "96df796ff88429635823688652547987b64aa5a3f6e9ad50f04abdfd345e8f28",
			"path": "res://assets/buildings/ac_slate/model.glb", "footprint": Vector2(8, 8), "pixels_per_meter": 19.168,
		},
		"ac_inn": {
			"sha256": "e68712b070ace09b1906b7ed9e7fe131c12cdc5624734c7160afefea1114050e",
			"path": "res://assets/buildings/amber_inn/model.glb", "footprint": Vector2(8, 8), "pixels_per_meter": 82.186,
		},
		"ac_chapel": {
			"sha256": "90a25c741dbc3f3a855da7109b4824ee5413b2c87ec8e502e35d8cb8b82afa86",
			"path": "res://assets/buildings/amber_chapel/model.glb", "footprint": Vector2(8, 8), "pixels_per_meter": 86.424,
		},
		"ac_bakery": {
			"sha256": "d3548b0535242c3df432b03ac2aa4c309e98485cf32af8e67c0eb9405e589c65",
			"path": "res://assets/buildings/amber_bakery/model.glb", "footprint": Vector2(8, 7), "pixels_per_meter": 108.28,
		},
		"ac_shop": {
			"sha256": "51874c72a86b6911e7e3525ffd764681494c7ebbd7658b27476b83af0ba8c582",
			"path": "res://assets/buildings/amber_shop/model.glb", "footprint": Vector2(7, 7), "pixels_per_meter": 91.872,
		},
		"ac_depot": {
			"sha256": "5ff4ce0545e26868ce57a18089e9d0ea0ee288701f1abb5bcc3cc54909ec7d60",
			"path": "res://assets/buildings/amber_depot/model.glb", "footprint": Vector2(8, 7), "pixels_per_meter": 110.628,
		},
		"ac_fish": {
			"sha256": "627707ae35c27b110110f3ed50b0569a9e4a9581f36cd6999c20b6cfcb13088c",
			"path": "res://assets/buildings/ac_fish/model.glb", "footprint": Vector2(7, 6), "pixels_per_meter": 27.536,
		},
		"ac_tower": {
			"sha256": "0301c86a0652fe6125c5fb4e39918799f91e65aca440d0acc0d03deaedc82b93",
			"path": "res://assets/buildings/ac_tower/model.glb", "footprint": Vector2(5, 5), "pixels_per_meter": 15.294,
		},
		"ac_gate": {
			"sha256": "f0a4469b48ca1b6264ce279134eee493dd6c9b50363101a5228d524d416d4667",
			"path": "res://assets/buildings/ac_gate/model.glb", "footprint": Vector2(8, 5), "bridge_rows": ["##DDDD##", "##....##", "##....##", "##....##", "##DDDD##"], "walkable": false,
		},
		"ac_bastion": {
			"sha256": "aab3459cd1fee97bd6b86b63a0beeea11b817b5abbbc95d98db9b881c2925c60",
			"path": "res://assets/buildings/ac_bastion/model.glb", "footprint": Vector2(4, 4),
		},
		"ac_wall": {
			"sha256": "4045c60315cd77739b94c2773ec2e721d1fa86324f57a7fa24f33ea8fd28db4d",
			"path": "res://assets/buildings/ac_wall/model.glb", "footprint": Vector2(8, 1), "stretch": true,
		},
		"ac_wallshort": {
			"sha256": "4045c60315cd77739b94c2773ec2e721d1fa86324f57a7fa24f33ea8fd28db4d",
			"path": "res://assets/buildings/ac_wall/model.glb", "footprint": Vector2(8, 1), "stretch": true,
		},
		"ac_walllong": {
			"sha256": "4045c60315cd77739b94c2773ec2e721d1fa86324f57a7fa24f33ea8fd28db4d",
			"path": "res://assets/buildings/ac_wall/model.glb", "footprint": Vector2(8, 1), "stretch": true,
		},
		"ac_flagwall": {
			"sha256": "8f3228adf6b62d29baa5d897f0193d93a61d55d12d7d4d7c95e72cf59099f573",
			"path": "res://assets/buildings/ac_flagwall/model.glb", "footprint": Vector2(8, 1), "stretch": true,
		},
		"ac_flagwallshort": {
			"sha256": "8f3228adf6b62d29baa5d897f0193d93a61d55d12d7d4d7c95e72cf59099f573",
			"path": "res://assets/buildings/ac_flagwall/model.glb", "footprint": Vector2(8, 1), "stretch": true,
		},
		"ac_flagwalllong": {
			"sha256": "8f3228adf6b62d29baa5d897f0193d93a61d55d12d7d4d7c95e72cf59099f573",
			"path": "res://assets/buildings/ac_flagwall/model.glb", "footprint": Vector2(8, 1), "stretch": true,
		},
		"ac_sluice": {
			"sha256": "f4895ccd9102277fc9f750b1ebf04d13aa1973da75747d0f1b2ccc6c5b346d93",
			"path": "res://assets/buildings/ac_sluice/model.glb", "footprint": Vector2(8, 1), "stretch": true, "water": true,
		},
		"ac_booth": {
			"sha256": "edaecc65d67d614aa62569904ae68d3fc2212c854821c471b4cdff46c11cf604",
			"path": "res://assets/buildings/ac_booth/model.glb", "footprint": Vector2(5, 4), "pixels_per_meter": 119.861,
		},
		"ac_stall": {
			"sha256": "8f3253d6cdd159abdf940eb2dce94065b83b3a979542b7f34fa7e6e48b1093fe",
			"path": "res://assets/buildings/amber_stall/model.glb", "footprint": Vector2(5, 4), "pixels_per_meter": 180.775,
		},
		"ac_well": {
			"sha256": "b7b6078ab4836501daff437e5805ce3c753446e54c729e2b63b520c6df5ceae9",
			"path": "res://assets/buildings/ac_well/model.glb", "footprint": Vector2(3, 3), "pixels_per_meter": 115.344,
		},
		"ac_fountain": {
			"sha256": "8f197202d867fdb933823d0c7cfaa34409120fa60b4a279c6b50b8a0618b2d70",
			"path": "res://assets/buildings/ac_fountain/model.glb", "footprint": Vector2(6, 6), "pixels_per_meter": 58.271,
		},
		"ac_trough": {
			"sha256": "e93bbac4e74981f922cdf4e7ff27d60d65127262e03dcefa201a08678df6f4fa",
			"path": "res://assets/buildings/amber_trough/model.glb", "footprint": Vector2(3, 5), "pixels_per_meter": 212.132,
		},
		"ac_lamp": {
			"sha256": "0914ad56d95901fe9ee8e207bda12c736a39966dcd8c774df5f2a1da3d6df7dd",
			"path": "res://assets/buildings/ac_lamp/model.glb", "footprint": Vector2(1, 1), "pixels_per_meter": 169.104,
		},
		"ac_guide": {
			"sha256": "a48afc047d4a68ceb3b38230970c2e05f264683c5af3228f34136455ad462b17",
			"path": "res://assets/buildings/ac_guide/model.glb", "footprint": Vector2(2, 2), "pixels_per_meter": 89.23,
		},
		"ac_bench": {
			"sha256": "65acd5b46953e3c1a23b22cfbe127d4321bdc432d21920d5d5e94dff56a55b26",
			"path": "res://assets/buildings/ac_bench/model.glb", "footprint": Vector2(2, 6), "pixels_per_meter": 91.713,
		},
		"ac_wagon": {
			"sha256": "9b63e0910b461105009644a5fce4033a3a5ff4c81e6169456e68e1cb00bc1fc8",
			"path": "res://assets/buildings/ac_wagon/model.glb", "footprint": Vector2(6, 4), "pixels_per_meter": 48.637,
		},
		"ac_cargo": {
			"sha256": "363911fadb60647d4ea137cd192591bec2b75d9d1aa026f00aa6bcfe76f77254",
			"path": "res://assets/buildings/ac_cargo/model.glb", "footprint": Vector2(4, 4), "pixels_per_meter": 78.349,
		},
		"ac_crane": {
			"sha256": "df2c804565f824f51fe29bfae9cba8f129aa842592368ccee235e16626c51ed5",
			"path": "res://assets/buildings/ac_crane/model.glb", "footprint": Vector2(5, 4), "pixels_per_meter": 32.325,
		},
		"ac_rail": {
			"sha256": "28e00f4e088b2c1f24bd6032bd603e37b8a43734367020590a4568a3a189d13b",
			"path": "res://assets/buildings/ac_rail/model.glb", "footprint": Vector2(4, 1),
		},
		"ac_arch": {
			"sha256": "3833d00c84f0a85ee8f02ebf3995a3cd6bffbd80ab6752069578bd8efeb9034d",
			"path": "res://assets/buildings/ac_arch/model.glb", "footprint": Vector2(8, 8), "deck": true, "water": true, "walkable": true,
		},
		"ac_pier": {
			"sha256": "57c20f38dc11d7e6f6992bbbb93bd46bc622ab34245f220eca7ab1a84c832a8a",
			"path": "res://assets/buildings/ac_pier/model.glb", "footprint": Vector2(4, 8), "pixels_per_meter": 42.902, "water": true,
		},
		"ac_boat": {
			"sha256": "6be17e7bd99affc9866da41247fc0efa72ceaf1e43204a399cea617e464933cc",
			"path": "res://assets/buildings/ac_boat/model.glb", "footprint": Vector2(8, 3), "pixels_per_meter": 22.135, "water": true,
		},
	},
}

var mapping := {}
var instances := {}
var _views := {}
## 源材质与像素指纹 → 共用材质。
var _pool := {}


## 把按素材登记的城市展开成逐实例映射，其他地图返回空表。
static func city_mapping(chapter: Dictionary) -> Dictionary:
	var assets: Dictionary = CITIES.get(String(chapter.get("id", "")), {})
	var result := {}
	if assets.is_empty():
		return result
	for entry: Dictionary in chapter.get("buildings", []):
		var asset := String(entry.get("asset_id", ""))
		if assets.has(asset):
			result[String(entry.instance_id)] = assets[asset].merged({"asset_id": asset, "shared": true})
	return result


func clear() -> void:
	for model in instances.values():
		if is_instance_valid(model):
			model.free()
	_views.clear()
	_pool.clear()
	instances.clear()


func advance(delta: float, camera: Camera3D, targets: Array[Sprite3D], atmosphere: Node3D) -> void:
	for key in _pool:
		if key is String:
			ModelView.sync(_pool[key], atmosphere)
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
	# 架在水上的桥面由 GridSystem.bridge_cells 提供站位，适配层会清空它的室内布局。
	if spec.get("deck", false) != bool(visual.get("bridge_deck", false)):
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
			var height := float(surface.call(origin + Vector2i(x, y), railing or spec.get("water", false)))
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
	var stretch := Vector3.ONE * factor
	if spec.get("stretch", false):
		stretch = Vector3(local_size.x / base.x, local_size.y / base.y, local_size.y / base.y) * Iso.GRID_STEP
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
				_views[id].append(ModelView.new(mesh, parent.atmosphere, spec.get("walkable", bridge),
					_pool if spec.get("shared", false) else null))
	var center := Vector2(origin) + (Vector2(size) - Vector2.ONE) * 0.5
	# BuildingInterior.cell_at 的 +1 把入口从 +Z 转到 -X。
	model.transform = Transform3D(Basis(Vector3.UP, -rotation * PI / 2.0).scaled_local(stretch),
		Iso.visual_to_world(center, level))
	return true
