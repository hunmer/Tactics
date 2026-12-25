## battle_vegetation.gd — 管理树木和植物风摆材质，按区块采样落叶与草丛。
extends RefCounted

const Iso = preload("res://scripts/iso/iso_projection_3d.gd")

var _field: Node3D
var canopies := {}


func _init(field: Node3D) -> void:
	_field = field


## 每块独立随机序列，回收再加载后保持草丛位置。
class Patch:
	var leaves: Array[Vector3] = []
	var maple_leaves: Array[Vector3] = []
	var grass: Array[Vector3] = []
	var _rng := RandomNumberGenerator.new()

	func _init(chunk: Vector2i) -> void:
		_rng.seed = 773 + chunk.x + chunk.y * 65536

	func collect_leaves(top: Vector3, block: Dictionary) -> void:
		if not block.has("canopy") or not block.get("shed_leaves", true):
			return
		var height: float = -block.render_offset.y * 1.65 / Iso.TILE_PIXELS
		var crown := top + Vector3.UP * maxf(0.5, height)
		if block.get("maple_leaves", false):
			for i in 3:
				maple_leaves.append(crown)
		else:
			leaves.append(crown)

	func collect_grass(top: Vector3, kind: StringName) -> void:
		for j in (5 if kind == &"grass" else 1):
			grass.append(top + Vector3(_rng.randf_range(-0.24, 0.24), 0.0, _rng.randf_range(-0.24, 0.24)))


func build_leaves(region: RefCounted, patch: Patch) -> void:
	_field.batch(region, "Leaves", patch.leaves, Vector2(0.085, 0.06), preload("res://shaders/battle_leaves.gdshader"))
	if not patch.maple_leaves.is_empty():
		_field.batch(region, "MapleLeaves", patch.maple_leaves, Vector2.ONE * 0.16, preload("res://shaders/battle_leaves.gdshader"))
		region.layers.MapleLeaves.material_override.set_shader_parameter("maple", true)


func build_grass(region: RefCounted, patch: Patch) -> void:
	_field.batch(region, "Grass", patch.grass, Vector2(0.25, 0.19), preload("res://shaders/battle_grass.gdshader"))


# 编号对应 battle_canopy.gdshader 的 skin 分支。
enum TreeRig {
	NONE, MAPLE, WILLOW, PALM, PINE, SPRUCE, SNOW_PINE,
	CHERRY, BANYAN, BIRCH, APPLE, BROADLEAF, DEAD, AGAVE_SMALL,
	AGAVE, COLUMN, BARREL, PADDLE, BRUSH, GRASS, CLUMP, FLOWER, MUSHROOM, LILY, LOTUS, WEED,
}


static func tree_rig(tree: String) -> TreeRig:
	match tree.get_basename():
		"autumn_maple_tree": return TreeRig.MAPLE
		"willow_tree": return TreeRig.WILLOW
		"palm_tree_tall", "palm_tree_small": return TreeRig.PALM
		"pine_tree", "pine_tree_dense", "pine_tree_tall": return TreeRig.PINE
		"blue_spruce_tree", "blue_spruce_tree_small": return TreeRig.SPRUCE
		"snowy_pine_dense", "snowy_pine_large", "snowy_pine_round", "snowy_pine_small", "snowy_pine_tall":
			return TreeRig.SNOW_PINE
		"cherry_blossom_tree", "cherry_blossom_tree_small": return TreeRig.CHERRY
		"banyan_tree": return TreeRig.BANYAN
		"birch_tree", "birch_tree_slender": return TreeRig.BIRCH
		"apple_tree": return TreeRig.APPLE
		"broadleaf_tree": return TreeRig.BROADLEAF
		"dead_tree", "dead_tree_bent", "dead_tree_tall", "twisted_dead_tree": return TreeRig.DEAD
	return TreeRig.NONE


# 每张贴图独立绑定：骨架、根部 UV、主关节最大摆角（弧度）。
const PLANT_RIGS := {
	"agave": [TreeRig.AGAVE, Vector3(0.47, 0.82, 0.065)],
	"agave_small": [TreeRig.AGAVE_SMALL, Vector3(0.46, 0.76, 0.060)],
	"barrel_cactus": [TreeRig.BARREL, Vector3(0.50, 0.82, 0.029)],
	"cactus": [TreeRig.COLUMN, Vector3(0.47, 0.86, 0.032)],
	"dry_brush_patch": [TreeRig.BRUSH, Vector3(0.48, 0.83, 0.064)],
	"dry_shrub": [TreeRig.BRUSH, Vector3(0.54, 0.82, 0.048)],
	"dry_shrub_small": [TreeRig.BRUSH, Vector3(0.50, 0.86, 0.059)],
	"dwarf_cactus": [TreeRig.COLUMN, Vector3(0.49, 0.87, 0.036)],
	"flowering_barrel_cactus": [TreeRig.BARREL, Vector3(0.52, 0.83, 0.038)],
	"flowering_cactus": [TreeRig.COLUMN, Vector3(0.47, 0.84, 0.042)],
	"flowering_prickly_pear_cactus": [TreeRig.PADDLE, Vector3(0.49, 0.86, 0.049)],
	"grass_clump_round": [TreeRig.CLUMP, Vector3(0.50, 0.84, 0.065)],
	"grass_tuft_dense": [TreeRig.GRASS, Vector3(0.50, 0.84, 0.135)],
	"grass_tuft_lush": [TreeRig.GRASS, Vector3(0.46, 0.81, 0.124)],
	"grass_tuft_narrow": [TreeRig.GRASS, Vector3(0.51, 0.83, 0.160)],
	"grass_tuft_sparse": [TreeRig.GRASS, Vector3(0.46, 0.85, 0.148)],
	"lily_pad_cluster": [TreeRig.LILY, Vector3(0.51, 0.74, 0.045)],
	"lily_pad_stemmed": [TreeRig.LILY, Vector3(0.51, 0.78, 0.057)],
	"matsutake_mushroom": [TreeRig.MUSHROOM, Vector3(0.51, 0.84, 0.048)],
	"mushroom_cluster_brown": [TreeRig.MUSHROOM, Vector3(0.47, 0.86, 0.052)],
	"mushroom_cluster_red": [TreeRig.MUSHROOM, Vector3(0.52, 0.84, 0.046)],
	"mushroom_cluster_red_large": [TreeRig.MUSHROOM, Vector3(0.49, 0.87, 0.040)],
	"pink_lotus": [TreeRig.LOTUS, Vector3(0.49, 0.75, 0.060)],
	"prickly_pear_cactus": [TreeRig.PADDLE, Vector3(0.51, 0.79, 0.055)],
	"purple_shore_flower": [TreeRig.FLOWER, Vector3(0.50, 0.78, 0.094)],
	"saguaro_cactus": [TreeRig.COLUMN, Vector3(0.50, 0.86, 0.026)],
	"snowy_grass_clump_green": [TreeRig.CLUMP, Vector3(0.53, 0.83, 0.055)],
	"snowy_grass_clump_round": [TreeRig.CLUMP, Vector3(0.50, 0.84, 0.038)],
	"snowy_grass_tuft": [TreeRig.GRASS, Vector3(0.49, 0.82, 0.082)],
	"snowy_grass_tuft_green": [TreeRig.GRASS, Vector3(0.51, 0.83, 0.101)],
	"snowy_grass_tuft_silver": [TreeRig.GRASS, Vector3(0.48, 0.81, 0.089)],
	"underwater_weed_bright": [TreeRig.WEED, Vector3(0.50, 0.76, 0.145)],
	"underwater_weed_dark": [TreeRig.WEED, Vector3(0.49, 0.79, 0.158)],
	"wildflower_blue": [TreeRig.FLOWER, Vector3(0.48, 0.85, 0.115)],
	"wildflower_orange": [TreeRig.FLOWER, Vector3(0.47, 0.86, 0.127)],
	"wildflower_pink": [TreeRig.FLOWER, Vector3(0.53, 0.82, 0.108)],
	"wildflower_purple": [TreeRig.FLOWER, Vector3(0.46, 0.84, 0.118)],
	"wildflower_yellow": [TreeRig.FLOWER, Vector3(0.51, 0.83, 0.104)],
	"withered_cactus": [TreeRig.COLUMN, Vector3(0.50, 0.86, 0.021)],
}


func plant_wind(texture: Texture2D, plant: String) -> ShaderMaterial:
	if not PLANT_RIGS.has(plant):
		return null
	var binding: Array = PLANT_RIGS[plant]
	return _wind_material(texture, binding[0], binding[1])


func canopy(texture: Texture2D, tree := "") -> ShaderMaterial:
	return _wind_material(texture, tree_rig(tree))


func _wind_material(texture: Texture2D, rig: TreeRig, binding := Vector3.ZERO) -> ShaderMaterial:
	if not canopies.has(texture):
		var material := ShaderMaterial.new()
		material.shader = preload("res://shaders/battle_canopy.gdshader")
		_field.air.bind(material)
		material.set_shader_parameter("leaves", texture)
		material.set_shader_parameter("wind", _field.wind)
		material.set_shader_parameter("snow_cover", _field.snow_cover)
		material.set_shader_parameter("rig", rig)
		if binding != Vector3.ZERO:
			material.set_shader_parameter("plant_binding", binding)
		if rig != TreeRig.NONE:
			material.set_shader_parameter("rest_size", texture.get_size() / Iso.TILE_PIXELS)
		canopies[texture] = material
		_field.materials.append(material)
	return canopies[texture]
