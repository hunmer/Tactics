extends SceneTree

const Resolver := preload("res://scripts/studio/seed_content_resolver.gd")
var failures := 0
var clips := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		printerr("BATTLE_VOICE_CONTRACT_FAIL ", label)
		failures += 1


func _check_clip(path: String) -> void:
	_check(not clips.has(path), "重复路径 " + path)
	var stream := Resolver.load_audio(path)
	_check(stream is AudioStreamOggVorbis and stream.get_length() > 0.0, path)
	clips[path] = true


func _run() -> void:
	var sfx: Node = load("res://scripts/battle/battle_sfx.gd").new()
	var registry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(sfx.VOICE_REGISTRY))
	var cast: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/character_art_registry.json"))
	for actor in cast.characters.values():
		if actor.has("class_id"):
			_check(registry.characters.has(actor.get("voice_id")), actor.name_cn)
	for entry in registry.characters.values():
		for key in ["sample", "battle_all", "reactions_all"]:
			_check_clip(entry.get(key, ""))
		_check(entry.voices.has_all(registry.meta.emo_order), entry.name_cn)
		for clip in entry.voices.values():
			_check_clip(clip.get("path", ""))

	var grid := GridSystem.new(0, 0, [])
	grid.units = {&"a": {"characterId": &"hero"}, &"b": {"characterId": &"best_friend"}}
	root.add_child(sfx)
	sfx.setup(grid)
	var impact := {"source_id": &"a", "target_id": &"b", "hit": true, "damage": 1, "has_pixel_audio": true}
	sfx.play_strike({"attacker_id": &"a", "impacts": [impact], "weapon_audio": true})
	sfx.play_impact(impact)
	for pair in [["ActionVoice", registry.characters.hero.voices.attack.path],
			["ReactionVoice", registry.characters.best_friend.voices.hurt.path]]:
		var player := sfx.get_node(pair[0]) as AudioStreamPlayer
		_check(player.playing and player.stream.resource_path == pair[1], pair[0])
		player.stop()
	impact.critical = true
	var critical: AudioStreamPlayer = sfx.play_strike_voice({"attacker_id": &"a", "impacts": [impact]})
	_check(critical != null and critical.playing and critical.stream.resource_path == registry.characters.hero.voices.critical.path,
		"角色暴击使用专属语音")
	_check(registry.units.has_all(["unit_male", "unit_female"]), "男女共用语音入库")
	_check(registry.unit_voice_ids.get("unit_wyvern_rider") == "unit_male", "飞龙骑兵男声")
	_check(registry.unit_voice_ids.get("unit_elf_archer") == "unit_female", "精灵弓手女声")
	for asset in registry.unit_voice_ids:
		_check(sfx._voice_id({"assetId": StringName(asset)}) == registry.unit_voice_ids[asset], asset)
	for id in registry.get("units", {}):
		var voices: Dictionary = registry.units[id].voices
		_check(voices.has_all(["attack", "hurt", "death"]), id)
		var rider := &"unit_elf_archer" if id == "unit_female" else &"unit_wyvern_rider"
		grid.units[&"a"] = {"assetId": rider, "classId": &"pegasusKnight", "faction": &"enemy"}
		impact.target_id = &"a"
		for slot in ["attack", "critical", "hurt", "death"]:
			var key: String = "attack" if slot == "critical" else slot
			var path := "res://assets/audio/voice/%s/%s.ogg" % [id, key]
			if slot != "critical":
				_check_clip(path)
			var player: AudioStreamPlayer
			if key == "attack":
				impact.critical = slot == "critical"
				player = sfx.play_strike_voice({"attacker_id": &"a", "impacts": [impact]})
			else:
				impact.died = slot == "death"
				sfx.play_impact(impact)
				player = sfx.get_node("ReactionVoice")
			_check(player != null and player.playing and player.stream.resource_path == path, id + "/" + slot)
			if player != null:
				player.stop()
	sfx.free()
	# 等混音线程释放连续 stop 的播放实例后再退出。
	await create_timer(0.4).timeout
	if failures == 0:
		print("BATTLE_VOICE_CONTRACT_OK clips=", clips.size())
	quit(int(failures > 0))
