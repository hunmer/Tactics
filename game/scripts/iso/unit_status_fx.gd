## 战棋地图持续特效。每种图集只解码一次，单位各自保留播放进度。
extends RefCounted

const Library := preload("res://scripts/studio/pixel_effect_library.gd")
const STATUS := {
	"bleed": "bleeding", "charm": "charmed", "confuse": "confused", "curse": "cursed",
	"sleep": "sleep", "petrify": "petrified",
	"burn": "burning", "freeze": "frozen", "poison": "poisoned", "stun": "stunned", "silence": "cursed",
}
const LABELS := {
	"流血": "bleeding", "灼烧": "burning", "魅惑": "charmed", "混乱": "confused",
	"诅咒": "cursed", "冻结": "frozen", "加速": "haste", "石化": "petrified",
	"中毒": "poisoned", "狂怒": "rage", "睡眠": "sleep", "减速": "slowed", "眩晕": "stunned",
}

static var _sources: Dictionary = {}
static var _clips: Dictionary = {}
static var _loaded := false


static func effect_id(buff: Dictionary) -> String:
	if int(buff.get("turns", 0)) <= 0 or int(buff.get("value", 0)) == 0:
		return ""
	var stat := String(buff.get("stat", ""))
	var positive := int(buff.value) > 0
	var selected := String(buff.get("statusEffectId", ""))
	if selected.begins_with("fx_status_"):
		return selected
	var label := String(buff.get("label", ""))
	if LABELS.has(label):
		return "fx_status_" + LABELS[label]
	if STATUS.has(stat):
		return "fx_status_" + STATUS[stat]
	match stat:
		"regen":
			return "fx_heal"
		"spd":
			return "fx_status_haste" if positive else "fx_status_slowed"
		"str", "mag":
			return "fx_status_rage" if positive else "fx_status_cursed"
		"def", "res", "skl", "luk":
			return "fx_shield_block" if positive else "fx_status_cursed"
	return ""


static func _clip(id: String) -> Dictionary:
	if _clips.has(id):
		return _clips[id]
	if not _loaded:
		_loaded = true
		var effects: Dictionary = Library.load_skills().get("effects", {})
		for key: String in effects:
			if key.begins_with("fx_status_") or key in ["fx_shield_block", "fx_heal"]:
				_sources[key] = effects[key]
	var atlas := Library.build_atlas(_sources.get(id, {}))
	_sources.erase(id)
	if not atlas.ok:
		_clips[id] = {}
		return {}
	var frames := SpriteFrames.new()
	frames.set_animation_speed(&"default", atlas.fps)
	frames.set_animation_loop(&"default", id != "fx_status_petrified")
	var size := Vector2(atlas.frame_width, atlas.frame_height)
	var columns: int = atlas.columns
	for i in atlas.frame_count:
		var cell := AtlasTexture.new()
		cell.atlas = atlas.texture
		@warning_ignore("integer_division")
		cell.region = Rect2(Vector2(i % columns, i / columns) * size, size)
		frames.add_frame(&"default", cell)
	_clips[id] = {frames = frames, offset = Vector2(-atlas.pivot.x, atlas.pivot.y - atlas.frame_height)}
	return _clips[id]


static func refresh(parent: Node3D, active: Dictionary, buffs: Array, height: float) -> void:
	var wanted := {}
	for buff in buffs:
		var id := effect_id(buff)
		if id != "":
			wanted[id] = true
	for id in active.keys():
		if not wanted.has(id):
			active[id].hide()
			active[id].queue_free()
			active.erase(id)
	for id in wanted:
		if active.has(id):
			continue
		var clip := _clip(id)
		if clip.is_empty():
			continue
		var fx := AnimatedSprite3D.new()
		fx.name = id
		fx.sprite_frames = clip.frames
		fx.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		fx.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fx.centered = false
		fx.offset = clip.offset
		# status 源轮廓高 38px，脚点随单位移动。血条和状态数字仍绘制在上层。
		fx.pixel_size = height / 38.0
		fx.transparency = 0.25 if id.begins_with("fx_status_") else 0.55
		parent.add_child(fx)
		active[id] = fx
		fx.play()
