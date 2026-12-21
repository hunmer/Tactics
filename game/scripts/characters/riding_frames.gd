## 和工坊共用 64px 坐标。每个方向连续三行分别是坐骑、前景和远腿遮罩。
extends RefCounted

const Seed = preload("res://scripts/studio/seed_content_pack.gd")
const MOUNTS := ["", "horse", "wyvern"]
const FPS := [12, 20, 6, 14]
static var _actors: Array = []
static var _images := {}
static var _strips := {}


static func supports(unit: Dictionary) -> bool:
	var actor := String(FreeCharacterSheet.character_for_unit(unit))
	# 旧关卡常只登记剧情姓名。禁止把仅靠职业回退的 NPC 当成正式角色。
	var registered := String(FreeCharacterSheet.character_entry(actor).get("name_cn", ""))
	if actor != String(unit.get("characterId", "")) and unit.get("assetId", "") != "char_" + actor:
		if registered.is_empty() or registered != String(unit.get("name", "")):
			return false
	if _actors.is_empty():
		_actors = JSON.parse_string(FileAccess.get_file_as_string("res://data/riding_frames.json")).actors
	return actor in _actors and FreeCharacterSheet.can_dress(unit)


static func selected(unit: Dictionary) -> String:
	if unit.has("mountedMoveType"):
		return ""
	var mount := String(unit.get("mountId", ""))
	return mount if mount != "" and mount in MOUNTS and supports(unit) else ""


static func direction(delta: Vector2) -> int:
	return posmod(roundi(atan2(delta.x, delta.y) * 4.0 / PI), 8)


static func _layer(key: String) -> Image:
	if not _images.has(key):
		var path := Seed.readable_path("characters/riding/" + key + ".webp")
		var image := Image.new()
		if path.is_empty() or image.load_webp_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
			push_error("无法读取骑乘图层 " + key)
			return null
		image.convert(Image.FORMAT_RGBA8)
		_images[key] = image
	return _images[key]


static func compose(actor: String, gait: int, facing: int) -> Image:
	var mount := _layer("horse" if gait < 2 else "wyvern")
	var head := _layer(actor + "_head")
	var outfit := _layer(actor + "_outfit")
	if mount == null or head == null or outfit == null:
		return null
	var region := Rect2i(0, (8 * gait + facing) * 64, 768, 64)
	var rider := outfit.get_region(region)
	rider.blend_rect(head, region, Vector2i.ZERO)
	var y := (8 * (gait % 2) + facing) * 192
	var result := mount.get_region(Rect2i(0, y, 768, 64))
	for row in 64:
		for x in 768:
			if mount.get_pixel(x, y + row + 64).a > 0 or mount.get_pixel(x, y + row + 128).a > 0:
				rider.set_pixel(x, row, Color.TRANSPARENT)
	result.blend_rect(rider, Rect2i(0, 0, 768, 64), Vector2i.ZERO)
	return result


static func frame(actor: String, gait: int, facing: int, index: int) -> Texture2D:
	var key := "%s/%d/%d" % [actor, gait, facing]
	if not _strips.has(key):
		var image := compose(actor, gait, facing)
		if image == null:
			return null
		var strip := ImageTexture.create_from_image(image)
		var frames := []
		for i in 12:
			var cell := AtlasTexture.new()
			cell.atlas = strip
			cell.region = Rect2(i * 64, 0, 64, 64)
			frames.append(cell)
		_strips[key] = frames
	return _strips[key][index % 12]
