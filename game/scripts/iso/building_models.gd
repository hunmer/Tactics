extends RefCounted
## 模型挂在地形根下。实景模型自行投影，四向图回退时恢复地基代理。
const SeedPack = preload("res://scripts/studio/seed_content_pack.gd")
const Iso = preload("res://scripts/iso/iso_projection_3d.gd")
const ModelView = preload("res://scripts/iso/building_model_view.gd")
## 可选标定。普通建筑直接使用模型包围盒，只有共用模型才指定备用目录。
const CALIBRATION := {
	"ch03_cedar_cottage": {
		"sha256": "03cb5ffc02bc797cfd799835ddd3c815ad5807047f010d8056ec158d4fbb13f1",
		"footprint": Vector2(4.063, 6.0), "pixels_per_meter": 59.515,
	},
	"ch03_slate_cottage": {
		"sha256": "548fb7c587d24123a4c24e62492c630af15cc32888859f9483cb12b950a5f774",
		"footprint": Vector2(4, 6), "pixels_per_meter": 59.0,
	},
	"ch03_iron_cage_wagon": {
		"sha256": "7a791a6ab75900f77e87e2d8deb7439cab18ac0ad991c28c7495cae0f7010ef6",
		"footprint": Vector2(3, 2),
	},
	"ch03_plaza_grain_crates": {
		"sha256": "f869c666e484e6c7551ff2bba4e5ab5c3a0fa72f4d95a296e5fea7820a770260",
		"footprint": Vector2(2, 2),
	},
	"ch03_low_fieldstone_wall": {
		"sha256": "4c34dc36e009f54dbb7959d888a2adece3384a0de73ae3600ccb19183cb784d3",
		"footprint": Vector2(4, 1),
	},
	"ch03_village_stone_bridge": {
		"sha256": "03f265e0ffa9cf33be6f7f08ac5a52d7f5b04992df5ae202ff2bfed132752390",
		"footprint": Vector2(5, 4),
		"bridge_rows": ["#####", "D...D", "D...D", "#####"],
	},
	"amber_inn": {
		"footprint": Vector2(3, 4),
		"sha256": "e68712b070ace09b1906b7ed9e7fe131c12cdc5624734c7160afefea1114050e",
	},
	"amber_chapel": {
		"footprint": Vector2(3, 3),
		"sha256": "90a25c741dbc3f3a855da7109b4824ee5413b2c87ec8e502e35d8cb8b82afa86",
	},
	"amber_bakery": {
		"footprint": Vector2(3, 3),
		"sha256": "d3548b0535242c3df432b03ac2aa4c309e98485cf32af8e67c0eb9405e589c65",
	},
	"amber_shop": {
		"footprint": Vector2(3, 3),
		"sha256": "51874c72a86b6911e7e3525ffd764681494c7ebbd7658b27476b83af0ba8c582",
	},
	"amber_depot": {
		"footprint": Vector2(3, 3),
		"sha256": "5ff4ce0545e26868ce57a18089e9d0ea0ee288701f1abb5bcc3cc54909ec7d60",
	},
	"amber_stall": {
		"footprint": Vector2(2, 1),
		"sha256": "8f3253d6cdd159abdf940eb2dce94065b83b3a979542b7f34fa7e6e48b1093fe",
	},
	"amber_trough": {
		"footprint": Vector2(1, 2),
		"sha256": "e93bbac4e74981f922cdf4e7ff27d60d65127262e03dcefa201a08678df6f4fa",
	},
	"ac_wine": {
		"sha256": "6a7aedfff6d5c9458dcf9ed7b78d63ab1d4c7a6b65b666ebd1131f4c19d5dc13",
		"footprint": Vector2(7, 8), "pixels_per_meter": 19.398,
	},
	"ac_twins": {
		"sha256": "75f9fa3c77c0238631c5d61150be0a8a9d1333bd7d69356fd8897d5ff021c8a5",
		"footprint": Vector2(8, 8), "pixels_per_meter": 19.407,
	},
	"ac_clay": {
		"sha256": "b9664355b315a8cab49bb69dc53b548211dba46f6d6a68f702022213f81a285c",
		"footprint": Vector2(7, 8), "pixels_per_meter": 19.147,
	},
	"ac_slate": {
		"sha256": "96df796ff88429635823688652547987b64aa5a3f6e9ad50f04abdfd345e8f28",
		"footprint": Vector2(8, 8), "pixels_per_meter": 19.168,
	},
	"ac_inn": {
		"sha256": "e68712b070ace09b1906b7ed9e7fe131c12cdc5624734c7160afefea1114050e",
		"fallback": "amber_inn", "footprint": Vector2(8, 8), "pixels_per_meter": 82.186,
	},
	"ac_chapel": {
		"sha256": "90a25c741dbc3f3a855da7109b4824ee5413b2c87ec8e502e35d8cb8b82afa86",
		"fallback": "amber_chapel", "footprint": Vector2(8, 8), "pixels_per_meter": 86.424,
	},
	"ac_bakery": {
		"sha256": "d3548b0535242c3df432b03ac2aa4c309e98485cf32af8e67c0eb9405e589c65",
		"fallback": "amber_bakery", "footprint": Vector2(8, 7), "pixels_per_meter": 108.28,
	},
	"ac_shop": {
		"sha256": "51874c72a86b6911e7e3525ffd764681494c7ebbd7658b27476b83af0ba8c582",
		"fallback": "amber_shop", "footprint": Vector2(7, 7), "pixels_per_meter": 91.872,
	},
	"ac_depot": {
		"sha256": "5ff4ce0545e26868ce57a18089e9d0ea0ee288701f1abb5bcc3cc54909ec7d60",
		"fallback": "amber_depot", "footprint": Vector2(8, 7), "pixels_per_meter": 110.628,
	},
	"ac_fish": {
		"sha256": "627707ae35c27b110110f3ed50b0569a9e4a9581f36cd6999c20b6cfcb13088c",
		"footprint": Vector2(7, 6), "pixels_per_meter": 27.536,
	},
	"ac_tower": {
		"sha256": "0301c86a0652fe6125c5fb4e39918799f91e65aca440d0acc0d03deaedc82b93",
		"footprint": Vector2(5, 5), "pixels_per_meter": 15.294,
	},
	"ac_gate": {
		"sha256": "f0a4469b48ca1b6264ce279134eee493dd6c9b50363101a5228d524d416d4667",
		"footprint": Vector2(8, 5), "bridge_rows": ["##DDDD##", "##....##", "##....##", "##....##", "##DDDD##"], "walkable": false,
	},
	"ac_bastion": {
		"sha256": "aab3459cd1fee97bd6b86b63a0beeea11b817b5abbbc95d98db9b881c2925c60",
		"footprint": Vector2(4, 4),
	},
	"ac_wall": {
		"sha256": "4045c60315cd77739b94c2773ec2e721d1fa86324f57a7fa24f33ea8fd28db4d",
		"footprint": Vector2(8, 1), "stretch": true,
	},
	"ac_wallshort": {
		"sha256": "4045c60315cd77739b94c2773ec2e721d1fa86324f57a7fa24f33ea8fd28db4d",
		"fallback": "ac_wall", "footprint": Vector2(8, 1), "stretch": true,
	},
	"ac_walllong": {
		"sha256": "4045c60315cd77739b94c2773ec2e721d1fa86324f57a7fa24f33ea8fd28db4d",
		"fallback": "ac_wall", "footprint": Vector2(8, 1), "stretch": true,
	},
	"ac_flagwall": {
		"sha256": "8f3228adf6b62d29baa5d897f0193d93a61d55d12d7d4d7c95e72cf59099f573",
		"footprint": Vector2(8, 1), "stretch": true,
	},
	"ac_flagwallshort": {
		"sha256": "8f3228adf6b62d29baa5d897f0193d93a61d55d12d7d4d7c95e72cf59099f573",
		"fallback": "ac_flagwall", "footprint": Vector2(8, 1), "stretch": true,
	},
	"ac_flagwalllong": {
		"sha256": "8f3228adf6b62d29baa5d897f0193d93a61d55d12d7d4d7c95e72cf59099f573",
		"fallback": "ac_flagwall", "footprint": Vector2(8, 1), "stretch": true,
	},
	"ac_sluice": {
		"sha256": "f4895ccd9102277fc9f750b1ebf04d13aa1973da75747d0f1b2ccc6c5b346d93",
		"footprint": Vector2(8, 1), "stretch": true, "water": true,
	},
	"ac_booth": {
		"sha256": "edaecc65d67d614aa62569904ae68d3fc2212c854821c471b4cdff46c11cf604",
		"footprint": Vector2(5, 4), "pixels_per_meter": 119.861,
	},
	"ac_stall": {
		"sha256": "8f3253d6cdd159abdf940eb2dce94065b83b3a979542b7f34fa7e6e48b1093fe",
		"fallback": "amber_stall", "footprint": Vector2(5, 4), "pixels_per_meter": 180.775,
	},
	"ac_well": {
		"sha256": "b7b6078ab4836501daff437e5805ce3c753446e54c729e2b63b520c6df5ceae9",
		"footprint": Vector2(3, 3), "pixels_per_meter": 115.344,
	},
	"ac_fountain": {
		"sha256": "8f197202d867fdb933823d0c7cfaa34409120fa60b4a279c6b50b8a0618b2d70",
		"footprint": Vector2(6, 6), "pixels_per_meter": 58.271,
	},
	"ac_trough": {
		"sha256": "e93bbac4e74981f922cdf4e7ff27d60d65127262e03dcefa201a08678df6f4fa",
		"fallback": "amber_trough", "footprint": Vector2(3, 5), "pixels_per_meter": 212.132,
	},
	"ac_lamp": {
		"sha256": "0914ad56d95901fe9ee8e207bda12c736a39966dcd8c774df5f2a1da3d6df7dd",
		"footprint": Vector2(1, 1), "pixels_per_meter": 169.104,
	},
	"ac_guide": {
		"sha256": "a48afc047d4a68ceb3b38230970c2e05f264683c5af3228f34136455ad462b17",
		"footprint": Vector2(2, 2), "pixels_per_meter": 89.23,
	},
	"ac_bench": {
		"sha256": "65acd5b46953e3c1a23b22cfbe127d4321bdc432d21920d5d5e94dff56a55b26",
		"footprint": Vector2(2, 6), "pixels_per_meter": 91.713,
	},
	"ac_wagon": {
		"sha256": "9b63e0910b461105009644a5fce4033a3a5ff4c81e6169456e68e1cb00bc1fc8",
		"footprint": Vector2(6, 4), "pixels_per_meter": 48.637,
	},
	"ac_cargo": {
		"sha256": "363911fadb60647d4ea137cd192591bec2b75d9d1aa026f00aa6bcfe76f77254",
		"footprint": Vector2(4, 4), "pixels_per_meter": 78.349,
	},
	"ac_crane": {
		"sha256": "df2c804565f824f51fe29bfae9cba8f129aa842592368ccee235e16626c51ed5",
		"footprint": Vector2(5, 4), "pixels_per_meter": 32.325,
	},
	"ac_rail": {
		"sha256": "28e00f4e088b2c1f24bd6032bd603e37b8a43734367020590a4568a3a189d13b",
		"footprint": Vector2(4, 1),
	},
	"ac_arch": {
		"sha256": "3833d00c84f0a85ee8f02ebf3995a3cd6bffbd80ab6752069578bd8efeb9034d",
		"footprint": Vector2(8, 8), "deck": true, "water": true, "walkable": true,
	},
	"ac_pier": {
		"sha256": "57c20f38dc11d7e6f6992bbbb93bd46bc622ab34245f220eca7ab1a84c832a8a",
		"footprint": Vector2(4, 8), "pixels_per_meter": 42.902, "water": true,
	},
	"ac_boat": {
		"sha256": "6be17e7bd99affc9866da41247fc0efa72ceaf1e43204a399cea617e464933cc",
		"footprint": Vector2(8, 3), "pixels_per_meter": 22.135, "water": true,
	},
}

var mapping := {}
var instances := {}
var _views := {}
var _scenes := {}
var _bounds := {}
## 源材质与像素指纹 → 共用材质。
var _pool := {}


## 每种素材仅探测一次。无模型的建筑保留四向图，切换视角复用结果。
static func discover(chapter: Dictionary) -> Dictionary:
	var assets: Dictionary = chapter.get("user_assets", {})
	var resolved := {}
	var result := {}
	for entry: Dictionary in chapter.get("buildings", []):
		var asset := String(entry.get("asset_id", ""))
		var id := String(entry.get("instance_id", ""))
		if id.is_empty() or not asset.is_valid_filename() or asset in [".", ".."]:
			continue
		if not resolved.has(asset):
			var spec := _find_model(asset, assets.get(asset, {}))
			if not spec.is_empty() and chapter.get("id", "") == "amber_city":
				spec.shared = true
			resolved[asset] = spec
		if not resolved[asset].is_empty():
			result[id] = resolved[asset]
	return result


static func _find_model(asset: String, descriptor: Dictionary) -> Dictionary:
	var spec: Dictionary = CALIBRATION.get(asset, {}).duplicate()
	var folders := [asset]
	# 工作室导入的素材 ID 可能带有来源指纹后缀。
	var sha := String(descriptor.get("sha256", ""))
	if sha.length() == 64 and asset.ends_with("_" + sha.left(12)):
		folders.append(asset.left(-13))
	var image := String(descriptor.get("image", ""))
	var directory := image.get_base_dir()
	if directory.get_base_dir() in ["buildings", "res://assets/buildings", "res://archive_content/buildings"] and image.get_file().get_basename() == "sheet":
		folders.append(directory.get_file())
	if spec.has("fallback"):
		folders.append(spec.fallback)
	for folder: String in folders:
		if not folder.is_valid_filename() or folder in [".", ".."]:
			continue
		var key := "buildings/%s/model.glb" % folder
		if SeedPack.readable_path(key).is_empty():
			continue
		if spec.has("fallback") and folder == asset:
			spec = {}
		spec.merge({"asset_id": asset, "path": key})
		if not sha.is_empty():
			spec.merge({"sha256": sha})
		return spec
	return {}


# 从档案磁盘或边车包直接解析内嵌纹理的 GLB，同一战场内复用网格。
func load_model(key: String) -> PackedScene:
	if _scenes.has(key):
		return _scenes[key]
	if not key.begins_with("buildings/") or not key.ends_with(".glb"):
		return null
	var path := SeedPack.readable_path(key)
	if path.is_empty():
		return null
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_buffer(FileAccess.get_file_as_bytes(path), "", state) != OK:
		return null
	var root := document.generate_scene(state)
	if root == null:
		return null
	var bounds := AABB()
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var transform := mesh.transform
		var node := mesh.get_parent()
		while node != root and node is Node3D:
			transform = node.transform * transform
			node = node.get_parent()
		var box := transform * mesh.get_aabb()
		bounds = bounds.merge(box) if bounds.has_surface() else box
	_bounds[key] = bounds
	var scene := PackedScene.new()
	var error := scene.pack(root)
	root.free()
	if error != OK:
		return null
	_scenes[key] = scene
	return scene


func clear() -> void:
	_scenes.clear()
	_bounds.clear()
	for model in instances.values():
		if is_instance_valid(model):
			model.free()
	_views.clear()
	_pool.clear()
	instances.clear()


func advance(delta: float, camera: Camera3D, targets: Array[Sprite3D], atmosphere: Node3D, nearby := {}) -> void:
	for key in _pool:
		if key is String:
			ModelView.sync(_pool[key], atmosphere)
	for id in _views:
		for view: ModelView in _views[id]:
			view.advance(delta, camera, targets, atmosphere, nearby.has(id))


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
			or (spec.has("sha256") and (String(spec.sha256).length() != 64 or spec.sha256 != visual.get("source_sha256", null))):
		return false
	var interior: Dictionary = visual.get("interior", {})
	var automatic := not spec.has("footprint")
	var bridge := spec.has("bridge_rows")
	if not automatic and (bridge != bool(interior.get("enabled", false)) or (bridge and interior.get("rows", []) != spec.bridge_rows)):
		return false
	# 架在水上的桥面由 GridSystem.bridge_cells 提供站位，适配层会清空它的室内布局。
	if not automatic and spec.get("deck", false) != bool(visual.get("bridge_deck", false)):
		return false
	var path := String(spec.get("path", ""))
	var offset := Vector3.ZERO
	var base: Vector2 = spec.get("footprint", Vector2.ZERO)
	if automatic:
		if load_model(path) == null:
			return false
		var bounds: AABB = _bounds[path]
		base = Vector2(bounds.size.x, bounds.size.z)
		offset = bounds.get_center()
		offset.y = bounds.position.y
	if not base.is_finite() or base.x <= 0 or base.y <= 0:
		return false
	var size := BuildingLayout.footprint_size(entry, {asset: {"render": visual}})
	var rotation := posmod(int(entry.get("rotation", 0)), 4)
	var local_size := Vector2(size.y, size.x) if rotation % 2 else Vector2(size)
	if bridge and local_size != base:
		return false
	var water: bool = bool(spec.get("water", false)) or (automatic and (visual.get("water_surface", false) or visual.get("bridge_deck", false)))
	var walkable: bool = bool(spec.get("walkable", bridge)) or (automatic and (interior.get("enabled", false) or visual.get("bridge_deck", false)))
	var level := INF
	for y in size.y:
		for x in size.x:
			# 只允许桥栏下为水格。两条通道必须保持同高的可站立路面。
			var side := x if rotation % 2 else y
			var railing := bridge and (side == 0 or side == int(base.y) - 1)
			var height := float(surface.call(origin + Vector2i(x, y), railing or water))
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
		var scene := load_model(path)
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
				_views[id].append(ModelView.new(mesh, parent.atmosphere, walkable,
					_pool if spec.get("shared", false) else null))
	var center := Vector2(origin) + (Vector2(size) - Vector2.ONE) * 0.5
	# BuildingInterior.cell_at 的 +1 把入口从 +Z 转到 -X。
	var basis := Basis(Vector3.UP, -rotation * PI / 2.0).scaled_local(stretch)
	model.transform = Transform3D(basis, Iso.visual_to_world(center, level) - basis * offset)
	return true
