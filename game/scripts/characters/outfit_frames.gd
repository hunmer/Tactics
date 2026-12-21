## 插件图层按需合成单帧。外观键只用于渲染，角色身份仍用于语音和立绘。
extends RefCounted

const Seed = preload("res://scripts/studio/seed_content_pack.gd")
## 定稿的 18 套职业服装均按主角的帧序和锚点生成。
const JOBS := {
	"swordsman": "hero", "knight": "hero", "archer": "hero", "mage": "hero",
	"berserker": "hero", "assassin": "hero", "lancer": "hero", "priest": "hero",
	"recruitKnight": "hero", "soldier": "hero", "pegasusKnight": "hero", "bishop": "hero",
	"swordmaster": "hero", "paladin": "hero", "sniper": "hero", "archmage": "hero",
	"warlord": "hero", "highPriest": "hero",
}
const ROWS := ["diag_se_hurt", "attack_left", "walk_front", "walk_sw", "diag_se_downed", "use_item",
	"walk_back", "run_front", "run_sw", "run_back", "idle_front", "idle_sw", "idle_back"]
const ALIASES := {
	"stand_front": "idle_front", "stand_back": "idle_back", "idle_breath": "idle_sw",
	"walk_down": "walk_front", "walk_up": "walk_back", "walk_left": "walk_sw",
	"run_down": "run_front", "run_up": "run_back", "run_left": "run_sw",
	"diag_se_idle": "idle_se", "diag_ne_idle": "idle_ne",
	"diag_se_run": "run_se", "diag_ne_run": "run_ne",
	"downed": "diag_se_downed", "gesture": "use_item",
}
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
		return frame(look, ROWS[row], column + 4 if row == 4 else column)
	if row >= 22:
		var offset := (row - 22) * 6 + column
		return frame(look, attack, offset) if offset < 16 else null
	var index := (row - 13) * 6 + column
	if index >= 50:
		return null
	var direction := "diag_se_" if index < 25 else "diag_ne_"
	index %= 25
	for action in ["idle", "run", "hurt", "downed"]:
		# 六列兼容图集的斜向段固定为 4、8、6、7 帧。
		var count := int({"idle": 4, "run": 8, "hurt": 6, "downed": 7}[action])
		if index < count:
			return frame(look, direction + action, index)
		index -= count
	return null


static func frame(look: String, action: String, offset: int) -> AtlasTexture:
	var actor := look.get_slice("@", 0)
	action = ALIASES.get(action, action)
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
