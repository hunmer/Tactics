## 插件图层按需合成单帧。外观键只用于渲染，角色身份仍用于语音和立绘。
extends RefCounted

const Seed = preload("res://scripts/studio/seed_content_pack.gd")
## 职业套装只复用指定角色的动作锚点及姿势，图像取自独立 job_* 图层。
const JOBS := {
	"swordsman": "best_friend", "knight": "veteran_shieldbearer",
	"archer": "mercenary", "mage": "elf_companion",
	"berserker": "ash_berserker", "assassin": "thief",
	"lancer": "imperial_friend", "priest": "priest",
	"recruitKnight": "hero", "soldier": "knight_officer",
	"pegasusKnight": "pegasus", "bishop": "hierarch",
}
const ROWS := ["diag_se_hurt", "attack_left", "walk_down", "walk_left", "downed", "gesture", "walk_up",
	"run_down", "run_left", "run_up", "idle_breath", "pose_left", "stand_back"]
static var _data: Dictionary = {}
static var _images := {}
static var _frames := {}


static func supports(actor: String) -> bool:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/outfit_frames.json"))
	return _data.actors.has(actor)


static func _layer(actor: String, part: String) -> Image:
	var key := actor + "_" + part
	if not _images.has(key):
		var path := Seed.readable_path("characters/outfits/" + key + ".webp")
		var image := Image.new()
		if path.is_empty() or image.load_webp_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
			push_error("缺少换装图层 " + key)
			return null
		image.convert(Image.FORMAT_RGBA8)
		_images[key] = image
	return _images[key]


static func _rect(index: int) -> Rect2i:
	@warning_ignore("integer_division")
	return Rect2i(index % 16 * 64, index / 16 * 64, 64, 64)


static func cell(look: String, row: int, column: int, attack := "sword_slash") -> AtlasTexture:
	if column < 0 or column >= 6 or row < 0:
		return null
	if row < 13:
		if row == 4 and column >= 3:
			return null
		return frame(look, ROWS[row], column)
	if row >= 22:
		var offset := (row - 22) * 6 + column
		return frame(look, attack, offset) if offset < 16 else null
	var index := (row - 13) * 6 + column
	if index >= 50:
		return null
	var direction := "diag_se_" if index < 25 else "diag_ne_"
	index %= 25
	for action in ["idle", "run", "hurt", "downed"]:
		var count := int(_data.actions[direction + action][1])
		if index < count:
			return frame(look, direction + action, index)
		index -= count
	return null


static func frame(look: String, action: String, offset: int) -> AtlasTexture:
	var actor := look.get_slice("@", 0)
	if not supports(actor) or not _data.actions.has(action):
		return null
	var spec: Array = _data.actions[action]
	var count := int(spec[1])
	var key := look + ":" + action
	if not _frames.has(key):
		# 同一动作共用纹理，Sprite3D 只需切换帧区域。按需合成，避免加载整张角色图。
		var strip := Image.create_empty(64 * count, 64, false, Image.FORMAT_RGBA8)
		for column in count:
			var tile := _compose(look, actor, int(spec[0]) + column)
			if tile == null:
				return null
			strip.blit_rect(tile, Rect2i(0, 0, 64, 64), Vector2i(column * 64, 0))
		var texture := ImageTexture.create_from_image(strip)
		var frames: Array[AtlasTexture] = []
		for column in count:
			var result := AtlasTexture.new()
			result.atlas = texture
			result.region = Rect2(column * 64, 0, 64, 64)
			result.filter_clip = true
			frames.append(result)
		_frames[key] = frames
	return _frames[key][offset % count]


static func _compose(look: String, actor: String, index: int) -> Image:
	var job := look.get_slice("@", 1) if look.contains("@") else ""
	var suit := "job_" + job if JOBS.has(job) else actor
	var head: Dictionary = _data.actors[actor]
	var body: Dictionary = _data.actors[JOBS.get(job, actor)]
	var i := str(index)
	var source := int(body.swaps.get(i, index))
	if body.poses.has(i) and not head.poses.has(i):
		source = int(body.poses[i][0])
	elif head.poses.has(i) and not body.poses.has(i):
		source = int(head.poses[i][1])
	var a: Array = head.anchors[source]
	var b: Array = body.anchors[index]
	var shift := Vector2i(roundi((b[2] - a[0]) / 4.0), roundi((b[3] - a[1]) / 4.0))
	var tile := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	var region := _rect(index)
	for part in ["outfit", "head", "front"]:
		var layer := _layer(actor if part == "head" else suit, part)
		if layer == null:
			return null
		if part == "head":
			tile.blend_rect(layer, _rect(source), shift)
		else:
			tile.blend_rect(layer, region, Vector2i.ZERO)
	return tile
