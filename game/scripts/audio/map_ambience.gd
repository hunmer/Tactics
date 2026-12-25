## 全局保留正在淡出的音轨，场景销毁时仍可平滑换图。
extends Node

const Resolver := preload("res://scripts/studio/seed_content_resolver.gd")
const GAIN := 0.24
const FADE_SECONDS := 1.4
var _tracks := {}
var _active := &""
var _source_id := 0


static func landscape(chapter: Dictionary) -> StringName:
	if chapter.get("indoor", false):
		return &""
	var counts := {&"forest": 0, &"water": 0, &"wall": 0, &"fort": 0}
	var total := 0
	for row in chapter.get("map", []):
		total += row.size()
		for tile in row:
			if counts.has(tile):
				counts[tile] += 1
	if total == 0:
		return &""
	if (counts.wall + counts.fort) * 6 >= total:
		return &"castle"
	if counts.water * 8 >= total and counts.water >= counts.forest:
		return &"river"
	if counts.forest * 8 >= total:
		return &"forest"
	return &"plain"


func select(source: Node, key: StringName) -> void:
	_source_id = source.get_instance_id()
	if key == _active:
		return
	_active = key
	set_process(true)
	if key == &"" or _tracks.has(key):
		return
	var stream := Resolver.load_audio("res://assets/audio/sfx/tactics/amb_%s.ogg" % key) as AudioStreamOggVorbis
	if stream == null:
		return
	var player := AudioStreamPlayer.new()
	player.bus = &"Effects"
	player.volume_linear = 0.0
	var loop := stream.duplicate() as AudioStreamOggVorbis
	loop.loop = true
	player.stream = loop
	add_child(player)
	_tracks[key] = player
	player.play()


func release(source: Node) -> void:
	if _source_id == source.get_instance_id():
		select(source, &"")
		_source_id = 0


func stop_all() -> void:
	_source_id = 0
	_active = &""
	for player: AudioStreamPlayer in _tracks.values():
		player.stop()
		player.queue_free()
	_tracks.clear()
	set_process(false)



func _process(delta: float) -> void:
	var fading := false
	for key in _tracks.keys():
		var player: AudioStreamPlayer = _tracks[key]
		var goal := GAIN if key == _active else 0.0
		var gain := move_toward(player.volume_linear, goal, delta * GAIN / FADE_SECONDS)
		player.volume_linear = gain
		if gain == 0.0 and goal == 0.0:
			player.stop()
			player.queue_free()
			_tracks.erase(key)
		elif gain != goal:
			fading = true
	set_process(fading)
