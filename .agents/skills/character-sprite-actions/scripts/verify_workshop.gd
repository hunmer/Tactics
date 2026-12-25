## 在 Tactics 工程中只读比对插件原图与 Godot 实际合成的角色帧。
extends SceneTree

const Sheet = preload("res://scripts/characters/free_character_sheet.gd")
const PLUGIN := "res://../game-archive/game_data/plugins/.projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/outfit-preview/"


func _initialize() -> void:
	call_deferred("_verify")


func _verify() -> void:
	var base := ProjectSettings.globalize_path(PLUGIN)
	var data = JSON.parse_string(FileAccess.get_file_as_string(base + "workshop.json"))
	var meta = JSON.parse_string(FileAccess.get_file_as_string("res://data/outfit_frames.json"))
	if not data is Dictionary or not meta is Dictionary or data.actors.size() != 16 \
			or data.actions.size() != 32 or meta.actors.size() != data.actors.size():
		push_error("角色或动作清单不符合当前 16 人、32 动作规格")
		quit(1)
		return
	var seen := {}
	var count := 0
	for row in data.actions.size():
		var action: Dictionary = data.actions[row]
		var n: int = action.frames.size()
		if seen.has(action.id) or n < 1 or n > 16 or not meta.actions.has(action.id) \
				or int(meta.actions[action.id][0]) != row * 16 or int(meta.actions[action.id][1]) != n:
			push_error("动作行或帧数错误 " + str(action.id))
			quit(1)
			return
		seen[action.id] = true
		for i in n:
			if int(action.frames[i]) != row * 16 + i:
				push_error("帧序错误 " + str(action.id))
				quit(1)
				return
		count += n
	if count != 274 or not data.actors.has("best_friend"):
		push_error("缺少主角挚友或单人总帧数错误")
		quit(1)
		return
	seen.clear()
	var errors := 0
	var total := 0
	for actor: String in data.actors:
		if seen.has(actor) or not Sheet.layered(actor) or not Sheet.character_ids().has(StringName(actor)):
			push_error("重复或未接入分层的角色 " + actor)
			quit(1)
			return
		seen[actor] = true
		var img := Image.load_from_file(base + "cast/" + actor + "/workshop/original.png")
		if img == null or img.get_size() != Vector2i(1024, 2048):
			push_error("原图缺失或尺寸错误 " + actor)
			quit(1)
			return
		img.convert(Image.FORMAT_RGBA8)
		for action in data.actions:
			for i in action.frames.size():
				var index := int(action.frames[i])
				var pos := Vector2i(index % 16, floori(index / 16.0)) * 64
				var ref := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
				# 透明像素可能携带不同的 RGB，统一合成到透明底再比较。
				ref.blend_rect(img, Rect2i(pos, Vector2i(64, 64)), Vector2i.ZERO)
				var tex := Sheet.Outfits.frame(actor, action.id, i)
				if not tex or ref.is_invisible() or tex.get_image().get_data() != ref.get_data():
					if errors < 10:
						push_error("%s / %s / 帧 %d（从 0 开始）" % [actor, action.id, i])
					errors += 1
				total += 1
	print("角色=%d 帧=%d 差异=%d" % [seen.size(), total, errors])
	quit(0 if errors == 0 and total == 4384 else 1)
