## 和工坊共用 128px 坐标。每个方向连续三行分别是坐骑、前景和远腿遮罩。
extends RefCounted

const Seed = preload("res://scripts/studio/seed_content_pack.gd")
const LABELS := {
	"": "徒步", "horse": "战马", "wyvern": "飞龙",
	"horse02": "战马 02 · 赤缨玄甲", "horse03": "战马 03 · 栗鬃驮马",
	"horse08": "战马 08 · 霜晶白马", "horse09": "战马 09 · 紫金王骑",
	"pegasus": "天马 · 霜羽",
	"wyvern01": "飞龙 01 · 赤焰", "wyvern03": "飞龙 03 · 夜紫",
	"wyvern07": "飞龙 07 · 辉金", "wyvern08": "飞龙 08 · 幽骨",
}
const HORSE_IDLE := 4
const FPS := [12, 20, 6, 14, 6]
const IDLE_HEAD_Y := [0, -1, -1, -1, -1, 0, 0, 1, 1, 1, 0, 0]
# 天马图集以 64px 逻辑像素记录鞍位，骑手和手持武器共用起伏。
const PEGASUS_BOB := [0, 1, 2, 2, 2, 1, 0, -1, -2, -2, -2, -1]
# 工坊的 16 帧循环中，上下坐骑和倒地的后半段会逆放复位。战斗只播单程。
enum Special { ATTACK, MOUNT, DISMOUNT, FALL }
const LAST_FRAME := [15, 11, 8, 11]
const SIZE := 128
# 侧面待机与攻击共用 128 格，但攻击图留白较大。整段固定倍率，避免扬蹄、振翅时逐帧缩放。
# x 为体型倍率，y 为对齐待机落脚线的 Sprite3D 偏移（攻击图像素）。
const HORSE_ATTACK_LAYOUT := Vector2(1.25, 48.0 - 62.0 / 1.25)
const WYVERN_ATTACK_LAYOUT := Vector2(1.4, 47.0 - 60.0 / 1.4)
const STRIP_LIMIT := 64
const LAYER_LIMIT := 12
static var MOUNTS := LABELS.keys()
static var _actors: Array = []
static var _images := {}
static var _strips := {}


static func is_horse(mount: String) -> bool:
	return mount.begins_with("horse") and LABELS.has(mount)


static func is_flying_mount(mount: String) -> bool:
	return mount == "pegasus" or mount.begins_with("wyvern")


static func uses_default_horse(unit: Dictionary) -> bool:
	return unit.get("moveType", &"") == &"cavalry" or unit.get("classId", &"") == &"pegasusKnight"


static func supports(unit: Dictionary) -> bool:
	var actor := String(FreeCharacterSheet.character_for_unit(unit))
	# 普通骑兵沿用职业默认角色的骑姿，其他单位仍需匹配角色身份或旧关卡姓名。
	var registered := String(FreeCharacterSheet.character_entry(actor).get("name_cn", ""))
	if not uses_default_horse(unit) and actor != String(unit.get("characterId", "")) and unit.get("assetId", "") != "char_" + actor:
		if registered.is_empty() or registered != String(unit.get("name", "")):
			return false
	if _actors.is_empty():
		_actors = JSON.parse_string(FileAccess.get_file_as_string("res://data/riding_frames.json")).actors
	return actor in _actors and FreeCharacterSheet.can_dress(unit)


## 场景测试只替换渲染用的副本，卸下后仍使用原角色资料。
static func preview_unit(unit: Dictionary) -> Dictionary:
	if unit.get("mountId", "") == "" or supports(unit):
		return unit
	var visual := unit.duplicate()
	visual.erase("assetId")
	visual.characterId = FreeCharacterSheet.character_for_unit(unit)
	if not supports(visual):
		visual.characterId = FreeCharacterSheet.character_for_class(unit.get("classId", &""))
	if not supports(visual):
		visual.characterId = &"hero"
	return visual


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
		if _images.size() >= LAYER_LIMIT:
			_images.erase(_images.keys()[0])
		_images[key] = image
	return _images[key]


static func compose(look: String, gait: int, facing: int, mount_id := "") -> Image:
	if mount_id.is_empty():
		mount_id = "horse" if gait < 2 or gait == HORSE_IDLE else "wyvern"
	if not LABELS.has(mount_id) or is_horse(mount_id) != (gait < 2 or gait == HORSE_IDLE):
		return null
	var actor := look.get_slice("@", 0)
	var job := look.get_slice("@", 1) if look.contains("@") else ""
	var suit := "job_" + job if FreeCharacterSheet.Outfits.JOBS.has(job) else actor
	var mount := _layer(mount_id + "_idle" if gait == HORSE_IDLE else mount_id)
	var head := _layer(actor + "_head")
	var outfit := _layer(suit + "_outfit")
	if mount == null or head == null or outfit == null:
		return null
	# 天马使用战马腾空帧的骑姿，避免套用飞龙鞍位。
	var rider_gait := 1 if mount_id == "pegasus" else gait
	if gait == HORSE_IDLE:
		rider_gait = 0
	var region := Rect2i(0, (8 * rider_gait + facing) * 128, 1536, 128)
	var rider := outfit.get_region(region)
	if gait == HORSE_IDLE:
		# 鞍座、手和武器共用固定握点，头部跟随呼吸轻微起伏。
		region.size.x = SIZE
		for i in 12:
			rider.blit_rect(outfit, region, Vector2i(i * SIZE, 0))
			rider.blend_rect(head, region, Vector2i(i * SIZE, IDLE_HEAD_Y[i]))
	else:
		rider.blend_rect(head, region, Vector2i.ZERO)
	if mount_id == "pegasus":
		var seat := rider.get_region(Rect2i(0, 0, SIZE, SIZE))
		rider.fill(Color.TRANSPARENT)
		for i in 12:
			rider.blit_rect(seat, Rect2i(0, 0, SIZE, SIZE), Vector2i(i * SIZE, PEGASUS_BOB[i] * 2))
	var y := (8 * (gait % 2) + facing) * 384
	var result := mount.get_region(Rect2i(0, y, 1536, 128))
	# 前景和远腿遮罩有像素处，保留坐骑原图。
	var blank := Image.create_empty(1536, SIZE, false, Image.FORMAT_RGBA8)
	for offset in [SIZE, 2 * SIZE]:
		var mask := mount.get_region(Rect2i(0, y + offset, 1536, SIZE))
		rider.blit_rect_mask(blank, mask, Rect2i(0, 0, 1536, SIZE), Vector2i.ZERO)
	result.blend_rect(rider, Rect2i(0, 0, 1536, 128), Vector2i.ZERO)
	return result


static func frame(look: String, gait: int, facing: int, index: int, mount_id := "") -> Texture2D:
	if mount_id.is_empty():
		mount_id = "horse" if gait < 2 or gait == HORSE_IDLE else "wyvern"
	var key := "%s/%s/%d/%d" % [look, mount_id, gait, facing]
	if not _strips.has(key):
		_cache_strip(key, compose(look, gait, facing, mount_id), 12)
	return _strips[key][index % 12] if _strips.has(key) else null


static func special_frame(look: String, mount: String, action: Special, index: int, strike := "") -> Texture2D:
	if mount.is_empty() or not LABELS.has(mount):
		return null
	var key := "%s/%s/special/%d/%s" % [look, mount, action, strike]
	if not _strips.has(key):
		_cache_strip(key, _special_strip(look, mount, action, strike), 16)
	return _strips[key][clampi(index, 0, 15)] if _strips.has(key) else null


static func _special_strip(look: String, mount: String, action: Special, strike := "") -> Image:
	var skin := _layer("special_" + mount)
	var rider := _special_rider(look, mount, action, strike)
	if skin == null or rider == null:
		return null
	var result := skin.get_region(Rect2i(0, int(action) * 128, 2048, 128))
	# 附加的四行只记录前景遮罩，翅膀已画在坐骑帧里。
	if skin.get_height() == 8 * SIZE:
		var mask := skin.get_region(Rect2i(0, (int(action) + 4) * SIZE, 2048, SIZE))
		rider.blit_rect_mask(Image.create_empty(2048, SIZE, false, Image.FORMAT_RGBA8), mask, Rect2i(0, 0, 2048, SIZE), Vector2i.ZERO)
	# 骑手与坐骑共用工坊原始帧坐标。
	result.blend_rect(rider, Rect2i(0, 0, 2048, 128), Vector2i.ZERO)
	return result


static func _special_rider(look: String, mount: String, action: Special, strike: String) -> Image:
	var actor := look.get_slice("@", 0)
	# 三套攻击已包含角色原装和持械手臂，武器仍由 WeaponVisual 按握点绘制。
	if action == Special.ATTACK and not strike.is_empty():
		var attack := _layer(actor + "_" + strike)
		return attack.duplicate() if attack != null else null
	var horse := is_horse(mount) or mount == "pegasus"
	var row := int(action) + (0 if horse else 4)
	var rect := Rect2i(0, row * SIZE, 2048, SIZE)
	var head := _layer("special_" + actor + "_head")
	var job := look.get_slice("@", 1) if look.contains("@") else ""
	var outfit := "job_" + job if FreeCharacterSheet.Outfits.JOBS.has(job) else actor
	var suit := _layer("special_" + outfit + "_outfit")
	if head == null or suit == null:
		return null
	var rider := suit.get_region(rect)
	rider.blend_rect(head, rect, Vector2i.ZERO)
	return rider


static func _cache_strip(key: String, image: Image, count: int) -> void:
	if image != null:
		var strip := CharacterSheet.upload(image)
		var frames := []
		for i in count:
			var cell := AtlasTexture.new()
			cell.atlas = strip
			cell.region = Rect2(i * SIZE, 0, SIZE, SIZE)
			frames.append(cell)
		# 名册可组合角色、套装、坐骑和方向，限制驻留的整行动画纹理数量。
		if _strips.size() >= STRIP_LIMIT:
			_strips.erase(_strips.keys()[0])
		_strips[key] = frames
