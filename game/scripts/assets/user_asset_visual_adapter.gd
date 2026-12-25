## assets/user_asset_visual_adapter.gd — 用户素材视觉适配器
##
## 职责：把素材库描述符（descriptor）+ 位图烘焙成渲染层可直接使用的「视觉块」：
##   visual = { texture: ImageTexture, render_offset: Vector2, canvas_size: Vector2,
##              asset_id: String, kind: String, missing: bool }
## 烘焙规则（预览与战场落地同一条路径，保证所见即所得）：
##   render.crop  → 先按 Rect2i 裁切原图（mode="crop" 时生效）
##   render.scale → 建筑保留源纹理并缩放显示几何；其他素材最近邻 resize
##   render.pivot → render_offset = (W*(0.5-pivot.x), H*(0.5-pivot.y))，W/H 为烘焙后画布尺寸
##                  （与 battlefield_renderer._prop_for 的底缘对齐公式一致：满图 pivot=(0.5,1) → offset=(0,-H/2)）
##
## resolve(asset_id)：离线只读磁盘库（root/library.json + blobs），不做网络请求；
##   缺图（blob 未下载/素材被隐藏删除）返回程序生成的灰紫占位（missing=true），引用不丢失。
##
## 实例级 LRU 缓存（默认 64 条）；编辑器/战斗场景各持一个实例即可。

class_name UserAssetVisualAdapter
extends RefCounted

const Catalog := preload("res://scripts/assets/user_asset_catalog.gd")
const ServiceScript := preload("res://scripts/assets/user_asset_service.gd")
const SeedPack := preload("res://scripts/studio/seed_content_pack.gd")

## tools/bake_building_relief.mjs 输出的图集行。按源图指纹匹配，避免同名换图后继承旧窗户。
const RELIEF_ROWS := {
	"03cb5ffc02bc797c": 0, "8a81e83bab300559": 0, # 杉木屋 WebP / PNG
	"548fb7c587d24123": 1, "39253f8ef434a5d1": 1, # 石板屋
	"b61f4446c35b1219": 2, "a898c763ffba063a": 3, # 大帐、帐篷
	"c295f345a24e5935": 4, "2f184a1538692de7": 5, # 医务帐、营门
	"d18b8de8c0306071": 6, "96abf2b9ecd7a5ce": 7, # 商店、铁匠铺
	"170f4449500b0b7b": 8, "e86016c24cf56bda": 9, # 营火、仓库
	"0b67ab39016d14ba": 10, "06bf19945b88e994": 11, # 手推车、木箱
	"6365a7c2bd4be0b1": 12, "a9350e9cd668e0a2": 13, # 训练场、栅栏
}

## blob 目录名（与 user_asset_service.gd 的内容寻址布局保持一致：<root>/blobs/<sha前2>/<sha>）
const BLOB_DIRNAME := "blobs"

## 视觉缓存上限（LRU；1455 张素材懒解析，超出淘汰最旧）
const MAX_VISUAL_CACHE := 64

## 占位图尺寸（缺图提示：灰紫底 + 亮紫边框 + 对角纹）
const PLACEHOLDER_W := 32
const PLACEHOLDER_H := 48

## 烘焙图落盘目录：<root>/baked/<id>.png——像素处理（crop/归一化/scale）只做一次，
## 之后 resolve 直接读盘；render 参数编辑后 invalidate_baked 作废重烘。源 blob 不动。
## 烘焙图旁写 <id>.v<BAKED_VERSION>.meta.json 记录描述符指纹（内容哈希）：
## 同 id 换源图或改 render 描述后指纹变化，旧烘焙图自动作废重烘（P3 热更契约）。
const BAKED_DIR := "baked"

## 烘焙管线版本：归一化/裁剪规则变更时 +1，使旧烘焙图自然失效重烘（文件名含版本）。
const BAKED_VERSION := 5

var root: String = "user://custom_assets"

## asset_id -> visual（LRU 缓存；missing 占位也缓存，键前缀区分）
var _cache: Dictionary = {}
var _cottage_normals: Texture2D
var _lru: Array = []

## 本地同步模式的服务器扁平 blob 库根（…/releases，blob 位于 blobs/<sha>）。
## 非空时 _load_blob_image 优先按哈希原位读服务器权威字节；空则走既有
## root/blobs/<sha前2>/<sha> 物化布局（远程安装/编辑器行为不变）。
var blob_root := ""


func _init(p_root: String = "user://custom_assets", p_blob_root := "") -> void:
	root = p_root
	blob_root = String(p_blob_root)


## 不透明内容包围盒 → {min_x,max_x,min_y,max_y}（含端点的像素坐标）；
## 全透明图返回 {}（调用方回退整图锚定）。
func _opaque_bounds(img: Image) -> Dictionary:
	# 原生扫描先去掉透明留白。只在四条边向内找首个达标像素，保留原 0.04 阈值。
	var rect := img.get_used_rect()
	if not rect.has_area():
		return {}
	var min_x := _opaque_edge(img, rect, true, false)
	if min_x < 0:
		return {}
	return {
		"min_x": min_x, "max_x": _opaque_edge(img, rect, true, true),
		"min_y": _opaque_edge(img, rect, false, false), "max_y": _opaque_edge(img, rect, false, true),
	}


func _opaque_edge(img: Image, rect: Rect2i, vertical: bool, reverse: bool) -> int:
	var first := rect.position.x if vertical else rect.position.y
	var end := rect.end.x if vertical else rect.end.y
	var start := rect.position.y if vertical else rect.position.x
	var stop := rect.end.y if vertical else rect.end.x
	for i in range(end - first):
		var edge := end - 1 - i if reverse else first + i
		for j in range(start, stop):
			var pixel := img.get_pixel(edge, j) if vertical else img.get_pixel(j, edge)
			if pixel.a > 0.04:
				return edge
	return -1


## 纯函数烘焙：descriptor.render（crop/scale/pivot）+ 源图 → visual。
## 不修改入参 image 与 descriptor；规则与预览/落地共用。
func build_visual(descriptor: Dictionary, image: Image) -> Dictionary:
	if String(descriptor.get("kind", "")) == "building" and not Catalog.is_four_direction_building(descriptor):
		return placeholder_visual(String(descriptor.get("id", "")))
	return _visual_from_image(descriptor, bake_image(descriptor, image))


## 像素处理主体：crop → terrain 尺寸归一化 → render.scale。返回处理后的新图（不改入参）。
func bake_image(descriptor: Dictionary, image: Image) -> Image:
	var img: Image = image
	var render: Dictionary = descriptor.get("render", {})
	if render.is_empty():
		render = Catalog.default_render()
	var mode := String(render.get("mode", Catalog.RENDER_MODE_FULL))
	# 1) 裁切（仅 crop 模式；矩形越界部分自动夹到图像内）
	if mode == Catalog.RENDER_MODE_CROP:
		var crop: Dictionary = render.get("crop", {})
		if not crop.is_empty():
			var cx := clampi(int(crop.get("x", 0)), 0, img.get_width() - 1)
			var cy := clampi(int(crop.get("y", 0)), 0, img.get_height() - 1)
			var cw := clampi(int(crop.get("w", 0)), 0, img.get_width() - cx)
			var ch := clampi(int(crop.get("h", 0)), 0, img.get_height() - cy)
			if cw > 0 and ch > 0 and (cw != img.get_width() or ch != img.get_height()):
				var cropped := Image.create(cw, ch, false, img.get_format())
				cropped.blit_rect(img, Rect2i(cx, cy, cw, ch), Vector2i.ZERO)
				img = cropped
	# 2) 尺寸归一化（仅 terrain）：F 盘整图方块约 174px 宽，直接放会比内建方块大数倍。
	# 目标盒=内建方块内容盒 32 宽 × 26 高（图集顶面 y6..22 + 侧面到 y32，见
	# isometric_column_batch.gd 的 UV 区域）；先裁到不透明内容（去透明留白——
	# 整图归一化会把底部留白的高度一起算进去，结果 32x40 比正常方块 32x26 高），
	# 再等比缩放到恰好装进 32*fw × 26*fh 盒（不拉伸变形）；render.scale 在其上再乘。
	const BLOCK_NORM_WIDTH := 32.0
	const BLOCK_NORM_HEIGHT := 26.0
	if String(descriptor.get("kind", "")) == Catalog.KIND_TERRAIN:
		var footprint: Dictionary = render.get("footprint", {})
		var fw := clampi(int(footprint.get("w", 1)), 1, 8)
		var fh := clampi(int(footprint.get("h", 1)), 1, 8)
		var content_bounds := _opaque_bounds(img)
		if not content_bounds.is_empty():
			var bx := int(content_bounds.get("min_x", 0))
			var by := int(content_bounds.get("min_y", 0))
			var bw := int(content_bounds.get("max_x", 0)) - bx + 1
			var bh := int(content_bounds.get("max_y", 0)) - by + 1
			if bw > 0 and bh > 0 and (bw != img.get_width() or bh != img.get_height()):
				var content := Image.create(bw, bh, false, img.get_format())
				content.blit_rect(img, Rect2i(bx, by, bw, bh), Vector2i.ZERO)
				img = content
		var box_w := BLOCK_NORM_WIDTH * fw
		var box_h := BLOCK_NORM_HEIGHT * fh
		var fit := minf(box_w / float(img.get_width()), box_h / float(img.get_height()))
		if absf(fit - 1.0) > 0.001:
			var nw := maxi(1, roundi(img.get_width() * fit))
			var nh := maxi(1, roundi(img.get_height() * fit))
			var normed: Image = img.duplicate()
			normed.resize(nw, nh, Image.INTERPOLATE_NEAREST)
			img = normed
	# 建筑保留源分辨率，显示缩放在 visual/quad 上处理，避免预先丢失细节。
	if String(descriptor.get("kind", "")) != "building":
		var scale := float(render.get("scale", 1.0))
		if absf(scale - 1.0) > 0.001 and scale > 0.0:
			var tw := maxi(1, roundi(img.get_width() * scale))
			var th := maxi(1, roundi(img.get_height() * scale))
			var scaled: Image = img.duplicate()
			scaled.resize(tw, th, Image.INTERPOLATE_NEAREST)
			img = scaled
	return img


## 每帧只烘焙一次。每列按连续的不透明段分别落地，避免把上下隔开的物件连成一片。
## 地面只留柔和的接触阴影。把每段轮廓还原成直立薄片，由场景太阳投射方向阴影。
static func _alpha_shadow(frame: Image, visual: Dictionary) -> void:
	const SIZE := 128
	var src := frame.duplicate() as Image
	src.resize(SIZE, SIZE, Image.INTERPOLATE_BILINEAR)
	var mask := PackedByteArray()
	mask.resize(SIZE * SIZE)
	var bases := PackedInt32Array()
	bases.resize(mask.size())
	bases.fill(-1)
	var solid := PackedByteArray()
	solid.resize(mask.size())
	for x in SIZE:
		var base := -1
		for y in range(SIZE - 1, -1, -1):
			if src.get_pixel(x, y).a < 0.15:
				base = -1
				continue
			if base < 0:
				base = y
			bases[y * SIZE + x] = base
			# 排除细绳，避免相连的桩子共用最低点。
			if base - y >= 3:
				solid[y * SIZE + x] = 1
	# 直立小物件以整个连通区域的底部投影。宽大的斜向物件仍沿自身下沿投影。
	for start in solid.size():
		if not solid[start]:
			continue
		var queue: Array[int] = [start]
		solid[start] = 0
		var left := SIZE
		var right := 0
		var bottom := 0
		var cursor := 0
		while cursor < queue.size():
			var i := queue[cursor]
			cursor += 1
			left = mini(left, i % SIZE)
			right = maxi(right, i % SIZE)
			bottom = maxi(bottom, bases[i])
			for next: int in [i - SIZE, i + SIZE, i - 1, i + 1]:
				if next >= 0 and next < solid.size() and solid[next] and absi(next % SIZE - i % SIZE) <= 1:
					solid[next] = 0
					queue.append(next)
		if right - left <= mini(32, bottom - start / SIZE):
			for i in queue:
				for dy in 4:
					bases[i + dy * SIZE] = bottom
	var strips: Array[Transform3D] = []
	for x in SIZE:
		var y := 0
		while y < SIZE:
			var base := bases[y * SIZE + x]
			if base < 0:
				y += 1
				continue
			var top := y
			while y < SIZE and bases[y * SIZE + x] == base:
				y += 1
			# 同一列中的悬空部分（如假人的手臂）不向下填满。
			if y == base + 1:
				mask[base * SIZE + x] = 255
				mask[mini(base + 1, SIZE - 1) * SIZE + x] = 255
			if base - top < 2:
				continue
			var center := Vector3(x + 0.5 - SIZE * 0.5, base + 1.0 - (top + y) * 0.5, base + 1.0 - SIZE * 0.5)
			var dimensions := Vector3(1.0, y - top, 1.0)
			strips.append(Transform3D(Basis.from_scale(dimensions / SIZE), center / SIZE))
	visual["strips"] = strips
	# 二项式核分两次处理，透明像素只在轮廓边缘参与羽化。
	for axis in [1, SIZE]:
		var blurred := PackedByteArray()
		blurred.resize(mask.size())
		for y in range(1, SIZE - 1):
			for x in range(1, SIZE - 1):
				var i := y * SIZE + x
				blurred[i] = (mask[i - axis] + 2 * mask[i] + mask[i + axis]) >> 2
		mask = blurred
	var rgba := PackedByteArray()
	rgba.resize(mask.size() * 4)
	for i in mask.size():
		rgba[i * 4 + 3] = mask[i]
	visual["shadow_image"] = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, rgba)


## 烘焙后的图 → visual：pivot 内容锚定偏移 + 元数据（无像素处理，纯算术）。
func _visual_from_image(descriptor: Dictionary, img: Image) -> Dictionary:
	if String(descriptor.get("kind", "")) == "building":
		if not Catalog.is_four_direction_building(descriptor) or img.get_width() != img.get_height() * 4:
			return placeholder_visual(String(descriptor.get("id", "")))
		var normal := _load_blob_image(_normal_sha(descriptor))
		return _upload_building(descriptor, _building_frames(descriptor, img, normal))
	var visual := _frame_data(descriptor, img)
	visual["texture"] = ImageTexture.create_from_image(img)
	return visual


static func _normal_sha(descriptor: Dictionary) -> String:
	var normal: Variant = descriptor.get("normal_map")
	var sha := String(normal.get("sha256", "")) if normal is Dictionary else ""
	return sha if sha.length() == 64 and sha.is_valid_hex_number(false) else ""


## 只处理独占的 CPU 图像和数组，供同步烘焙与后台解码共用。
func _building_frames(descriptor: Dictionary, img: Image, normal: Image) -> Array[Dictionary]:
	var frames: Array[Dictionary] = []
	if normal != null and normal.get_size() != img.get_size():
		normal = null
	var relief_row: int = RELIEF_ROWS.get(str(descriptor.get("sha256", "")).left(16), -1)
	var frame_descriptor: Dictionary = descriptor.duplicate(true)
	frame_descriptor["kind"] = Catalog.KIND_PLANT
	frame_descriptor["render"] = preload("res://scripts/assets/builtin_building_assets.gd").corrected_render(descriptor)
	var building_render: Dictionary = frame_descriptor["render"]
	var footprint: Dictionary = building_render.get("footprint", {})
	var source_width := float(building_render.get("ground_width_px", 0.0))
	if source_width <= 0.0:
		var first := img.get_region(Rect2i(0, 0, img.get_height(), img.get_height()))
		var bounds := _opaque_bounds(first)
		source_width = float(bounds.get("max_x", img.get_height() - 1)) - float(bounds.get("min_x", 0)) + 1.0
	var target_width: float = 16.0 * float(clampi(int(footprint.get("w", 1)), 1, 8) + clampi(int(footprint.get("h", 1)), 1, 8))
	var display_scale: float = target_width / source_width * float(building_render.get("scale", 1.0))
	for direction: int in 4:
		var region := Rect2i(direction * img.get_height(), 0, img.get_height(), img.get_height())
		var frame: Image = img.get_region(region)
		var frame_visual: Dictionary = _frame_data(frame_descriptor, frame)
		frame_visual["image"] = frame
		frame_visual["display_scale"] = display_scale
		frame_visual["render_offset"] *= display_scale
		frame_visual["canvas_size"] *= display_scale
		frame_visual["kind"] = "building"
		frame_visual["direction"] = direction
		if relief_row >= 0:
			frame_visual["relief_frame"] = relief_row * 4 + direction
		if normal != null:
			frame_visual["normal_image"] = normal.get_region(region)
		if not frame_visual.has("tree_root") and building_render.get("shadow_mode", "footprint") == "alpha":
			_alpha_shadow(frame, frame_visual)
		frames.append(frame_visual)
	return frames


## GPU 资源只在主线程创建。
func _upload_building(descriptor: Dictionary, frames: Array[Dictionary]) -> Dictionary:
	if frames.is_empty():
		return placeholder_visual(String(descriptor.get("id", "")))
	for frame in frames:
		frame["texture"] = ImageTexture.create_from_image(frame.image)
		frame.erase("image")
		if frame.has("normal_image"):
			frame["normal_texture"] = ImageTexture.create_from_image(frame.normal_image)
			frame.erase("normal_image")
			frame["normal_map"] = true
		elif int(frame.get("relief_frame", -1)) in range(8):
			if _cottage_normals == null:
				_cottage_normals = preload("res://scripts/studio/seed_content_resolver.gd").load_texture("buildings/cottage_normals.png")
			if _cottage_normals != null:
				var atlas := AtlasTexture.new()
				atlas.atlas = _cottage_normals
				atlas.region = Rect2(frame.direction * 512, 0, 512, 512)
				frame["normal_texture"] = atlas
				frame["normal_map"] = true
		if frame.has("shadow_image"):
			frame["alpha_shadow"] = ImageTexture.create_from_image(frame.shadow_image)
			var strips: Array[Transform3D] = frame.strips
			frame.erase("strips")
			frame.erase("shadow_image")
			var caster := MultiMesh.new()
			caster.transform_format = MultiMesh.TRANSFORM_3D
			caster.mesh = BoxMesh.new()
			caster.instance_count = strips.size()
			for i in strips.size():
				caster.set_instance_transform(i, strips[i])
			frame["shadow_caster"] = caster
	var building_render: Dictionary = descriptor.get("render", {})
	var building: Dictionary = frames[0].duplicate()
	building["directions"] = frames
	building["direction_mode"] = "four_directions"
	building["footprint"] = descriptor.get("render", {}).get("footprint", {"w": 1, "h": 1})
	# 桥沿用通道格校验，但没有屋顶或可揭开的室内层。
	var interior: Dictionary = building_render.get("interior", {})
	building["bridge_deck"] = interior.get("bridge_deck", false)
	building["water_surface"] = building_render.get("water_surface", false) == true
	building["interior"] = interior.duplicate(true) if not building.bridge_deck and BuildingInterior.is_passage(descriptor) else {}
	return building


func _frame_data(descriptor: Dictionary, img: Image) -> Dictionary:
	var render: Dictionary = descriptor.get("render", {})
	if render.is_empty():
		render = Catalog.default_render()
	# 留白，按整图底缘锚会把块体顶高悬空（与渲染层内建装饰 _prop_content_bottom
	# 同思路）。pivot=(px,py) 表示锚点落在内容包围盒宽/高的 px/py 分位；
	# 全不透明图退化为旧整图公式（w*(0.5-px), h*(0.5-py)），行为完全兼容。
	var pivot: Dictionary = render.get("pivot", {})
	var px := clampf(float(pivot.get("x", 0.5)), 0.0, 1.0)
	var py := clampf(float(pivot.get("y", 1.0)), 0.0, 1.0)
	var w := float(img.get_width())
	var h := float(img.get_height())
	var bounds := _opaque_bounds(img)
	var min_x := 0.0
	var span_x := w
	var min_y := 0.0
	var span_y := h
	if render.get("pivot_space", "content") != "frame" and bounds.has_all(["min_x", "max_x", "min_y", "max_y"]):
		min_x = float(bounds["min_x"])
		span_x = float(bounds["max_x"] - bounds["min_x"] + 1)
		min_y = float(bounds["min_y"])
		span_y = float(bounds["max_y"] - bounds["min_y"] + 1)
	var offset := Vector2(w * 0.5 - (min_x + px * span_x), h * 0.5 - (min_y + py * span_y))
	var visual := {
		"render_offset": offset,
		"canvas_size": Vector2(w, h),
		"asset_id": String(descriptor.get("id", "")),
		"kind": String(descriptor.get("kind", Catalog.KIND_TERRAIN)),
		"missing": false,
	}
	# 水格可选 render.water = {speed, amplitude, opacity}，不改变烘焙图或陆地贴图。
	if visual.kind == Catalog.KIND_TERRAIN and render.get("water") is Dictionary:
		visual["water"] = render.water.duplicate()
	# 旧四向树木以建筑登记，拆帧时与普通植物共用树根定位。pine 也是营地群系标签，不能单独据此判定。
	var id := String(descriptor.get("id", ""))
	if visual.kind == Catalog.KIND_PLANT and bounds.has("max_y"):
		var tree := _official_plant_name(descriptor, id, "trees")
		if not tree.is_empty() and not "stump" in tree:
			visual["canopy_tree"] = tree
		elif tree.is_empty():
			var plant := _official_plant_name(descriptor, id, "plants")
			if not plant.is_empty():
				visual["plant_name"] = plant
		if visual.has("canopy_tree") or "tree" in descriptor.get("tags", []) or (
			String(descriptor.get("name", "")).ends_with("树") or id.ends_with("_pine") or id.ends_with("_tree")
		):
			visual["tree_root"] = float(bounds.max_y + 1) - h * 0.5
	return visual


# 官方库的雪松、细桦等 ID 不一定以 _tree 结尾。
static func _official_plant_name(descriptor: Dictionary, id: String, folder: String) -> String:
	var prefix := "plant_%s_" % folder
	if id.begins_with(prefix):
		return id.trim_prefix(prefix)
	for field in ["source_file", "image", "id"]:
		var path := String(descriptor.get(field, ""))
		if path.get_base_dir() in ["official/tiles/" + folder, "res://tiles/" + folder, "content/tiles/" + folder]:
			return path.get_file().get_basename()
	return ""


## 解析 asset_id → visual（离线：只读 root/library.json 与 blob 文件）。
## 缺库/缺描述符/缺 blob 一律返回占位（missing=true），绝不返回空。
## 内存缓存键含描述符指纹（"v:<id>:<fp>"）：同 id 内容换代即换键，
## 旧条目自然淘汰，不会把上一代 visual 发给新代战场。
func resolve(asset_id: String) -> Dictionary:
	if asset_id.is_empty():
		return placeholder_visual(asset_id)
	var visual: Dictionary = {}
	var loaded: Dictionary = Catalog.load_library(root + "/library.json")
	var descriptor: Dictionary = {}
	if bool(loaded.get("ok", false)):
		for d in loaded["library"].get("assets", []):
			if String(d.get("id", "")) == asset_id:
				descriptor = d
				break
	var cache_key := _visual_cache_key(asset_id, descriptor)
	if _cache.has(cache_key):
		_touch(cache_key)
		return _cache[cache_key]
	if not descriptor.is_empty():
		var img := _load_baked_or_blob(descriptor)
		if img != null:
			visual = _visual_from_image(descriptor, img)
	if visual.is_empty():
		visual = placeholder_visual(asset_id)
	_put(cache_key, visual)
	return visual


## 批量解析：一次库加载解析多个 id → { id: visual }（未命中 blob 的给占位 visual）。
## 给方块页网格等高频调用方用——逐 id 调 resolve() 会重复整库 JSON 解析，
## 1455 素材规模下曾直接把地图编辑器卡死。
## p_cache=false 时不写入 LRU（网格一次灌 1455 项会把热缓存挤穿，
## 代价是这些素材之后首次放置要重新解析——放置是低频操作，可接受）。
## 缓存键与 resolve() 同口径（含描述符指纹）。
func resolve_many(asset_ids: Array, p_cache: bool = true) -> Dictionary:
	var out := {}
	if asset_ids.is_empty():
		return out
	var descriptors := {}
	var loaded: Dictionary = Catalog.load_library(root + "/library.json")
	if bool(loaded.get("ok", false)):
		for raw in loaded["library"].get("assets", []):
			var d: Dictionary = raw
			descriptors[String(d.get("id", ""))] = d
	for raw_id in asset_ids:
		var aid := String(raw_id)
		var visual: Dictionary = {}
		var descriptor: Dictionary = descriptors.get(aid, {}) if descriptors.has(aid) else {}
		var cache_key := _visual_cache_key(aid, descriptor)
		if _cache.has(cache_key):
			_touch(cache_key)
			out[aid] = _cache[cache_key]
			continue
		if not descriptor.is_empty():
			var img := _load_baked_or_blob(descriptor)
			if img != null:
				visual = _visual_from_image(descriptor, img)
		if visual.is_empty():
			visual = placeholder_visual(aid)
		if p_cache:
			_put(cache_key, visual)
		out[aid] = visual
	return out


## 程序生成缺图占位（灰紫底 + 亮紫边框 + 对角纹），pivot 底中。
func placeholder_visual(asset_id: String) -> Dictionary:
	var cache_key := "p:" + asset_id
	if _cache.has(cache_key):
		_touch(cache_key)
		return _cache[cache_key]
	var img := Image.create(PLACEHOLDER_W, PLACEHOLDER_H, false, Image.FORMAT_RGBA8)
	var base := Color(0.32, 0.24, 0.42, 1.0)
	var edge := Color(0.72, 0.56, 0.88, 1.0)
	img.fill(base)
	for x in range(PLACEHOLDER_W):
		img.set_pixel(x, 0, edge)
		img.set_pixel(x, PLACEHOLDER_H - 1, edge)
		var d := (x * PLACEHOLDER_H) / PLACEHOLDER_W
		img.set_pixel(x, clampi(d, 0, PLACEHOLDER_H - 1), edge)
	for y in range(PLACEHOLDER_H):
		img.set_pixel(0, y, edge)
		img.set_pixel(PLACEHOLDER_W - 1, y, edge)
		var d2 := (y * PLACEHOLDER_W) / PLACEHOLDER_H
		img.set_pixel(clampi(d2, 0, PLACEHOLDER_W - 1), y, edge)
	var w := float(PLACEHOLDER_W)
	var h := float(PLACEHOLDER_H)
	var visual := {
		"texture": ImageTexture.create_from_image(img),
		"render_offset": Vector2(0.0, -h * 0.5),
		"canvas_size": Vector2(w, h),
		"asset_id": asset_id,
		"kind": "",
		"missing": true,
	}
	_put(cache_key, visual)
	return visual


## 发布地图锁定快照。编辑器优先本地素材，缺失时由地图内的地形描述符定位档案。
func resolve_tile(id: String, snapshots: Dictionary, pinned: bool) -> Dictionary:
	var descriptor: Dictionary = snapshots.get(id, {})
	if pinned and not descriptor.is_empty():
		return resolve_snapshot(descriptor)
	var visual := resolve(id)
	if not visual.get("missing", false):
		return visual
	if descriptor.get("kind") == Catalog.KIND_TERRAIN:
		return resolve_snapshot(descriptor)
	# 只有 ID 的旧地图没有快照指纹，优先运行版 WebP，再找 PNG。
	var name := id.trim_prefix("terrain_")
	if not descriptor.is_empty() or not name.begins_with("ch") or not name.is_valid_filename():
		return visual
	var key := "terrain:" + id
	if not _cache.has(key):
		var image := _chapter_terrain_image({"id": id}, null)
		if image != null:
			visual = build_visual({"id": id, "kind": Catalog.KIND_TERRAIN, "render": {}}, image)
		_put(key, visual)
	_touch(key)
	return _cache[key]


## 编辑器有本地版本时优先使用；只有官方植物 ID 时，直接从档案加载。
func resolve_prop(id: String, snapshots: Dictionary, pinned: bool) -> Dictionary:
	var descriptor: Dictionary = snapshots.get(id, {})
	if pinned and not descriptor.is_empty():
		return resolve_snapshot(descriptor)
	var visual := resolve(id)
	if not visual.get("missing", false):
		return visual
	if not descriptor.is_empty():
		return resolve_snapshot(descriptor) if descriptor.get("kind") == Catalog.KIND_PLANT else visual
	if not id.begins_with("plant_"):
		return visual
	var key := "plant:" + id
	if not _cache.has(key):
		var image := _official_plant_image({"id": id}, null)
		if image != null:
			visual = build_visual({"id": id, "kind": Catalog.KIND_PLANT, "render": {}}, image)
		_put(key, visual)
	_touch(key)
	return _cache[key]


## 把 chapter.props（asset_id 条目）与 tile_overrides 翻译成渲染层条目列表：
##   [{ x:int, y:int, layer:"prop"|"tile", visual:Dictionary }]
## 坏条目（坐标非法/asset_id 空）直接跳过。
func visual_for_entries(props: Array, tile_overrides: Dictionary, snapshots: Dictionary = {}, pinned := true) -> Array:
	var out: Array = []
	var plants := {}
	for p in props:
		if not (p is Dictionary):
			continue
		var aid := String(p.get("asset_id", ""))
		if aid.is_empty():
			continue  # texture 条目走 renderer 原 _custom_props 通道
		var cell := Vector2i(int(p.get("x", -1)), int(p.get("y", -1)))
		if cell.x < 0 or cell.y < 0:
			continue
		if not plants.has(aid):
			plants[aid] = resolve_prop(aid, snapshots, pinned)
		out.append({ "x": cell.x, "y": cell.y, "layer": "prop", "visual": plants[aid] })
	var tiles := {}
	for key in tile_overrides.keys():
		var entry: Dictionary = tile_overrides[key] if tile_overrides[key] is Dictionary else {}
		var aid := String(entry.get("asset_id", ""))
		if aid.is_empty():
			continue
		var parts := String(key).split(",")
		if parts.size() != 2:
			continue
		var cell := Vector2i(int(parts[0]), int(parts[1]))
		if cell.x < 0 or cell.y < 0:
			continue
		if not tiles.has(aid):
			tiles[aid] = resolve_tile(aid, snapshots, pinned)
		out.append({ "x": cell.x, "y": cell.y, "layer": "tile", "visual": tiles[aid] })
	return out


## 读取原始库描述符。建筑新字段尚未被旧 Catalog 规范化时，预览仍须拿到完整配置。
func library_descriptor(asset_id: String) -> Dictionary:
	if asset_id.is_empty() or not FileAccess.file_exists(root + "/library.json"):
		return {}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(root + "/library.json")) != OK:
		return {}
	var data: Variant = parser.data
	if not (data is Dictionary):
		return {}
	for raw in (data as Dictionary).get("assets", []):
		if raw is Dictionary and String((raw as Dictionary).get("id", "")) == asset_id:
			return (raw as Dictionary).duplicate(true)
	return {}


static func _snapshot_key(source: Dictionary) -> String:
	return "s:%s:%s" % [source.id, JSON.stringify(source).sha256_text()]


## 预览索引、种子内容挂载及 LRU 均由主线程访问。任务只持有私有快照和文件路径。
func building_source(entry: Dictionary, assets: Dictionary, pinned: bool) -> Dictionary:
	var source := _building_descriptor(entry, assets, pinned)
	if not Catalog.is_four_direction_building(source) or String(source.get("id", "")).is_empty():
		return {}
	return {"descriptor": source, "key": _snapshot_key(source)}


func building_cached(source: Dictionary) -> bool:
	return _cache.has(source.key)


func start_building_decode(source: Dictionary) -> Dictionary:
	var descriptor: Dictionary = source.descriptor.duplicate(true)
	var frames: Array[Dictionary] = []
	var job := {
		"descriptor": descriptor, "key": source.key,
		"path": _image_path(descriptor.get("sha256", "")),
		"normal": _image_path(_normal_sha(descriptor)),
		"fallback": seed_content_building_path(descriptor.get("image", "")),
		"frames": frames,
	}
	if OS.has_feature("web_sample"):
		_decode_building(job)
		return {"task": -1, "job": job}
	var task := WorkerThreadPool.add_task(_decode_building.bind(job), false, "Building " + str(descriptor.id))
	return {"task": task, "job": job}


func _decode_building(job: Dictionary) -> void:
	var img := _read_image(job.path)
	if img == null:
		img = _read_image(job.fallback, job.descriptor.get("sha256", ""))
	if img == null:
		return
	img = bake_image(job.descriptor, img)
	if img.get_width() == img.get_height() * 4:
		job.frames = _building_frames(job.descriptor, img, _read_image(job.normal))


func finish_building_decode(job: Dictionary) -> void:
	if not _cache.has(job.key):
		_put(job.key, _upload_building(job.descriptor, job.frames))


## 建筑快照解析：descriptor 参与缓存键，且直接按快照烘焙，避免同 id 的当前库配置串图。
func resolve_snapshot(descriptor: Dictionary) -> Dictionary:
	if descriptor.is_empty():
		return placeholder_visual("")
	var aid := String(descriptor.get("id", ""))
	if aid.is_empty():
		return placeholder_visual("")
	var cache_key := _snapshot_key(descriptor)
	if _cache.has(cache_key):
		_touch(cache_key)
		return _cache[cache_key]
	var img := _load_descriptor_image(descriptor)
	if img == null or img.is_empty():
		var missing := placeholder_visual(aid)
		_put(cache_key, missing)
		return missing
	img = bake_image(descriptor, img)
	var visual := _visual_from_image(descriptor, img)
	_put(cache_key, visual)
	return visual


func _building_descriptor(entry: Dictionary, assets: Dictionary, pinned: bool) -> Dictionary:
	var id := String(entry.asset_id)
	var descriptor: Dictionary = assets.get(id, {})
	if (entry.get("use_library", false) and not pinned) or descriptor.is_empty():
		return library_descriptor(id)
	return descriptor


## 输出 renderer.set_building_visuals() 的单实例建筑条目。
## user_assets 是 document.buildings 对应的快照；编辑器新预览可传空表以读当前素材库。
func visual_for_buildings(buildings: Array, user_assets: Dictionary = {}, pinned := false) -> Array:
	var entries: Array = []
	for raw in buildings:
		if not raw is Dictionary:
			continue
		var building: Dictionary = raw
		var aid := String(building.get("asset_id", ""))
		if aid.is_empty():
			continue
		var cell := Vector2i(int(building.get("x", -1)), int(building.get("y", -1)))
		if cell.x < 0 or cell.y < 0:
			continue
		var descriptor := _building_descriptor(building, user_assets, pinned)
		if Catalog.is_four_direction_building(descriptor):
			entries.append(_building_entry(building, descriptor, resolve_snapshot(descriptor)))
	return entries


func cached_building_entry(entry: Dictionary, source: Dictionary) -> Dictionary:
	_touch(source.key)
	return _building_entry(entry, source.descriptor, _cache[source.key])


func _building_entry(entry: Dictionary, source: Dictionary, resolved: Dictionary) -> Dictionary:
	var aid := String(entry.asset_id)
	var visual := resolved.duplicate()
	visual["kind"] = "building"
	visual["asset_id"] = aid
	visual["source_sha256"] = String(source.get("sha256", ""))
	visual["footprint"] = source.get("render", {}).get("footprint", {"w": 1, "h": 1})
	visual["direction_mode"] = "four_directions"
	if bool(visual.get("missing", false)):
		var frames: Array[Dictionary] = []
		for direction: int in 4:
			var frame: Dictionary = visual.duplicate()
			frame["direction"] = direction
			frames.append(frame)
		visual["directions"] = frames
	return {
		"cell": Vector2i(entry.x, entry.y),
		"instance_id": String(entry.get("instance_id", "")),
		"asset_id": aid,
		"rotation": posmod(int(entry.get("rotation", 0)), 4),
		"scale": float(entry.get("scale", 1.0)),
		"layer": "building",
		"visual": visual,
	}



## 当前缓存条目数（测试用）
func cache_size() -> int:
	return _cache.size()


## 清缓存：asset_id 非空只清该素材（含占位条目）；空串清全部。
## 库内容变化（导入/隐藏/render 参数编辑）后由调用方触发，避免读到旧烘焙结果。
## v: 键按 "v:<id>" 前缀整体清除（含指纹段的新键与历史无指纹旧键）。
func clear_cache(asset_id: String = "") -> void:
	if asset_id.is_empty():
		_cache.clear()
		_lru.clear()
		return
	for key in ["p:" + asset_id]:
		_cache.erase(key)
		_lru.erase(key)
	for key in _cache.keys():
		if String(key).begins_with("v:" + asset_id) or String(key).begins_with("s:" + asset_id + ":"):
			_cache.erase(key)
			_lru.erase(key)


## 内置建筑素材兜底：描述符 image 为来源标识（历史 res://assets/buildings/…
## 或迁移后的 res://archive_content/…，含目录改名前
## tactics-studio 前缀的旧来源），实体字节由服务端种子内容持有，映射后原位
## 读取（开发模式用磁盘绝对路径，挂载边车包后用 res:// 路径）。
const SEED_CONTENT_BUILDINGS := "res://archive_content/buildings"
## 历史来源前缀（目录由 tactics-studio 改名而来）：旧存档/旧战场描述符兼容。
const LEGACY_SEED_BUILDINGS := "res://tactics-studio/server/seed/content/buildings"
const LEGACY_BUILDING_IMAGE_PREFIX := "res://assets/buildings/"


static func seed_content_building_path(image: String) -> String:
	var suffix := ""
	if image.begins_with(LEGACY_BUILDING_IMAGE_PREFIX):
		suffix = image.substr(LEGACY_BUILDING_IMAGE_PREFIX.length())
	elif image.begins_with(SEED_CONTENT_BUILDINGS + "/"):
		suffix = image.substr(SEED_CONTENT_BUILDINGS.length() + 1)
	elif image.begins_with(LEGACY_SEED_BUILDINGS + "/"):
		suffix = image.substr(LEGACY_SEED_BUILDINGS.length() + 1)
	else:
		return ""
	# PNG 原稿和运行用 WebP 共存时，与工作室 seed-builtin 的快照指纹保持一致。
	if suffix.ends_with("/sheet.png"):
		var webp := SeedPack.readable_path("buildings/" + suffix.get_basename() + ".webp")
		if not webp.is_empty():
			return webp
	return SeedPack.readable_path("buildings/" + suffix)


func _load_descriptor_image(descriptor: Dictionary) -> Image:
	var sha: String = String(descriptor.get("sha256", ""))
	var image: Image = _load_blob_image(sha)
	if image != null:
		return image
	if descriptor.get("kind") == Catalog.KIND_TERRAIN:
		return _chapter_terrain_image(descriptor, sha)
	if descriptor.get("kind") == Catalog.KIND_PLANT:
		return _official_plant_image(descriptor, sha)
	# 内置示例兜底：不依赖用户库已初始化，从服务端种子内容原位读取；
	# 旧存档/旧战场描述符仍带历史 res:// 路径，仍核对快照内容哈希。
	return _read_image(seed_content_building_path(String(descriptor.get("image", ""))), sha)


## 同一地形可同时有 WebP 和旧 PNG，只有和地图指纹一致的文件才能用于该快照。
func _chapter_terrain_image(descriptor: Dictionary, sha: Variant) -> Image:
	if sha != null and sha.length() != 64:
		return null
	var source := String(descriptor.get("source_file", ""))
	var legacy := String(descriptor.get("image", ""))
	var id := String(descriptor.get("id", "")).trim_prefix("terrain_")
	if source.get_base_dir() == "terrain":
		id = source.get_file().get_basename()
	elif legacy.begins_with("res://assets/tiles/"):
		id = legacy.get_file().get_basename()
	if not id.begins_with("ch") or not id.is_valid_filename():
		return null
	return _archive_tile_image("terrain/" + id, sha)


func _official_plant_image(descriptor: Dictionary, sha: Variant) -> Image:
	for group: String in ["plants", "trees", "decorations"]:
		var name := _official_plant_name(descriptor, String(descriptor.get("id", "")), group)
		if name.is_valid_filename() and name not in [".", ".."]:
			return _archive_tile_image("tiles/" + group + "/" + name, sha)
	return null


func _archive_tile_image(key: String, sha: Variant) -> Image:
	for ext: String in ["webp", "png"]:
		var path := SeedPack.readable_path(key + "." + ext)
		if path.get_extension() != ext:
			continue
		var image := _read_image(path, sha)
		if image != null:
			return image
	return null


func _image_path(sha: String) -> String:
	if sha.length() != 64:
		return ""
	return _blob_path(sha) if blob_root.is_empty() else blob_root + "/" + BLOB_DIRNAME + "/" + sha


func _load_blob_image(sha: String) -> Image:
	return _read_image(_image_path(sha))


func _read_image(path: String, expected_sha: Variant = null) -> Image:
	if path.is_empty() or not FileAccess.file_exists(path):
		return null
	var bytes := FileAccess.get_file_as_bytes(path)
	if expected_sha != null and ServiceScript.compute_sha256_hex(bytes) != expected_sha:
		return null
	return _decode_blob_bytes(bytes)


## blob 为无扩展名内容寻址文件，load_from_file 按扩展名识别会失败（ERR_FILE_UNRECOGNIZED），
## 必须读字节后走魔数解码（png/jpg/webp），与导入路径同一条解码链。
func _decode_blob_bytes(bytes: PackedByteArray) -> Image:
	if bytes.is_empty():
		return null
	var img := Image.new()
	if ServiceScript.decode_image_bytes(bytes, img).is_empty():
		return null
	return img


func _blob_path(sha: String) -> String:
	return preload("res://scripts/studio/archive_paths.gd").image_path(root, sha)


## 烘焙图路径：<root>/baked/<id>.png。烘焙图 = crop/归一化/scale 已完成的像素结果，
## resolve 优先读它（免重复像素处理）；源 blob 永不被修改（原图保全）。
## 伴随元数据路径 baked_path + ".meta.json"（见 _baked_meta_path）。
func baked_path_for(asset_id: String) -> String:
	return root + "/" + BAKED_DIR + "/" + asset_id + ".v" + str(BAKED_VERSION) + ".png"


## render 参数（mode/crop/pivot/scale/footprint）被编辑后调用：删烘焙图与指纹
## 元数据，下次 resolve 重烘。
func invalidate_baked(asset_id: String) -> void:
	var path := baked_path_for(asset_id)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var meta := _baked_meta_path(asset_id)
	if FileAccess.file_exists(meta):
		DirAccess.remove_absolute(meta)


## 优先读烘焙图（零像素处理）；烘焙图必须带有与当前描述符指纹一致的元数据，
## 否则视为上一代内容残留，回退现场重烘并覆盖（同 id 换图/改 render 描述的
## 跨代失效契约，P3）。没有烘焙图时读 blob 现场烘焙并落盘（下次直接读盘）。
func _load_baked_or_blob(descriptor: Dictionary) -> Image:
	if root.get_file().begins_with("studio-godot-preview-"):
		var original := _load_descriptor_image(descriptor)
		return bake_image(descriptor, original) if original != null else null
	var baked_path := baked_path_for(String(descriptor.get("id", "")))
	if FileAccess.file_exists(baked_path) and _baked_matches(baked_path, descriptor):
		var baked := Image.new()
		if baked.load(baked_path) == OK:
			return baked
	var img := _load_descriptor_image(descriptor)
	if img == null:
		return null
	img = bake_image(descriptor, img)
	DirAccess.make_dir_recursive_absolute(root + "/" + BAKED_DIR)
	# 先写图后写元数据：中途崩溃留下的「新图+旧元数据」会被指纹校验拒绝重烘，
	# 自愈方向正确（旧图+新元数据不可能出现——顺序保证）。
	if img.save_png(baked_path) == OK:
		_write_baked_meta(baked_path, descriptor)  # 写盘失败无害：下次 resolve 重烘
	return img


## 烘焙图指纹元数据路径（baked_path + ".meta.json"）。
func _baked_meta_path(asset_id: String) -> String:
	return baked_path_for(asset_id) + ".meta.json"


## 烘焙图是否与当前描述符匹配（元数据存在、指纹一致）。
func _baked_matches(baked_path: String, descriptor: Dictionary) -> bool:
	var meta_path := baked_path + ".meta.json"
	if not FileAccess.file_exists(meta_path):
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
	if not parsed is Dictionary:
		return false
	var meta: Dictionary = parsed
	if int(meta.get("baked_version", -1)) != BAKED_VERSION:
		return false
	return String(meta.get("fingerprint", "")) == _descriptor_fingerprint(descriptor)


## 写烘焙图指纹元数据（描述符 JSON 哈希 + 烘焙管线版本）。
func _write_baked_meta(baked_path: String, descriptor: Dictionary) -> void:
	var payload := JSON.stringify({
		"baked_version": BAKED_VERSION,
		"fingerprint": _descriptor_fingerprint(descriptor),
	})
	var file := FileAccess.open(baked_path + ".meta.json", FileAccess.WRITE)
	if file != null:
		file.store_string(payload)
		file.close()


## 描述符指纹：整个描述符 JSON 的 SHA-256（覆盖源 blob 哈希与 render/animation
## 描述）。与 resolve_snapshot 的 "s:" 键同口径。
static func _descriptor_fingerprint(descriptor: Dictionary) -> String:
	return JSON.stringify(descriptor).sha256_text()


## 视觉缓存键：有描述符 → "v:<id>:<指纹>"（内容寻址）；无描述符 →
## "v:<id>:missing"（占位稳定键，占位图内容不变）。
static func _visual_cache_key(asset_id: String, descriptor: Dictionary) -> String:
	if descriptor.is_empty():
		return "v:%s:missing" % asset_id
	return "v:%s:%s" % [asset_id, _descriptor_fingerprint(descriptor)]


func _touch(key: String) -> void:
	var idx := _lru.find(key)
	if idx >= 0:
		_lru.remove_at(idx)
		_lru.append(key)


func _put(key: String, visual: Dictionary) -> void:
	_cache[key] = visual
	_lru.append(key)
	while _lru.size() > MAX_VISUAL_CACHE:
		var oldest: String = _lru.pop_front()
		_cache.erase(oldest)
