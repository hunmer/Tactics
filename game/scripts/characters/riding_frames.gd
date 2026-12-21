## 和工坊共用 64px 坐标。每个方向连续三行分别是坐骑、前景和远腿遮罩。
extends RefCounted

const Seed = preload("res://scripts/studio/seed_content_pack.gd")
const LABELS := {
	"": "徒步", "horse": "战马", "wyvern": "飞龙",
	"horse02": "战马 02 · 赤缨玄甲", "horse03": "战马 03 · 栗鬃驮马",
	"horse08": "战马 08 · 霜晶白马", "horse09": "战马 09 · 紫金王骑",
	"wyvern01": "飞龙 01 · 赤焰", "wyvern03": "飞龙 03 · 夜紫",
	"wyvern07": "飞龙 07 · 辉金", "wyvern08": "飞龙 08 · 幽骨",
}
const FPS := [12, 20, 6, 14]
const STRIP_LIMIT := 256
static var MOUNTS := LABELS.keys()
static var _actors: Array = []
static var _images := {}
static var _strips := {}


static func is_horse(mount: String) -> bool:
	return mount.begins_with("horse") and LABELS.has(mount)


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


static func compose(look: String, gait: int, facing: int, mount_id := "") -> Image:
	if mount_id.is_empty():
		mount_id = "horse" if gait < 2 else "wyvern"
	if not LABELS.has(mount_id) or is_horse(mount_id) != (gait < 2):
		return null
	var actor := look.get_slice("@", 0)
	var job := look.get_slice("@", 1) if look.contains("@") else ""
	var suit := "job_" + job if FreeCharacterSheet.Outfits.JOBS.has(job) else actor
	var mount := _layer(mount_id)
	var head := _layer(actor + "_head")
	var outfit := _layer(suit + "_outfit")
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


static func frame(look: String, gait: int, facing: int, index: int, mount_id := "") -> Texture2D:
	if mount_id.is_empty():
		mount_id = "horse" if gait < 2 else "wyvern"
	var key := "%s/%s/%d/%d" % [look, mount_id, gait, facing]
	if not _strips.has(key):
		var image := compose(look, gait, facing, mount_id)
		if image == null:
			return null
		var strip := ImageTexture.create_from_image(image)
		var frames := []
		for i in 12:
			var cell := AtlasTexture.new()
			cell.atlas = strip
			cell.region = Rect2(i * 64, 0, 64, 64)
			frames.append(cell)
		# 名册可组合角色、套装、坐骑和方向，限制驻留的整行动画纹理数量。
		if _strips.size() >= STRIP_LIMIT:
			_strips.erase(_strips.keys()[0])
		_strips[key] = frames
	return _strips[key][index % 12]
