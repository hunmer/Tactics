extends Node
## 战场自己持有循环声，避免占用短音效池。仅在首次遇到对应天气时解码。

const Resolver := preload("res://scripts/studio/seed_content_resolver.gd")
const PATH := "res://assets/audio/ambience/amb_weather_%s.ogg"
var rain: AudioStreamPlayer
var winter: AudioStreamPlayer
var thunder: AudioStreamPlayer
var active := false


func _player(key: String, looping: bool) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = key
	player.bus = &"Effects"
	player.volume_linear = 0.0
	var source := Resolver.load_audio(PATH % key) as AudioStreamOggVorbis
	if source != null:
		var stream := source.duplicate() as AudioStreamOggVorbis
		stream.loop = looping
		player.stream = stream
	add_child(player)
	return player


func advance(mode: String, intensity: float, delta: float) -> void:
	if mode == "rain" and rain == null:
		rain = _player("rain", true)
		thunder = _player("thunder", false)
	if mode == "snow" and winter == null:
		winter = _player("winter", true)
	if rain != null:
		_fade(rain, 0.44 * intensity if mode == "rain" else 0.0, delta)
		if mode != "rain" and thunder.playing:
			_fade(thunder, 0.0, delta)
	if winter != null:
		_fade(winter, 0.34 * intensity if mode == "snow" else 0.0, delta)
	active = (rain != null and (rain.playing or thunder.playing)) or (winter != null and winter.playing)


func _fade(player: AudioStreamPlayer, target: float, delta: float) -> void:
	if player.stream == null or (target == 0.0 and not player.playing):
		return
	var gain := move_toward(player.volume_linear, target, delta * 0.48)
	if gain <= 0.0:
		player.stop()
		player.volume_linear = 0.0
		return
	player.volume_linear = gain
	if not player.playing:
		player.play()


func roll(distance: float) -> void:
	if thunder != null and thunder.stream != null:
		thunder.volume_linear = lerpf(0.85, 0.56, distance)
		thunder.pitch_scale = lerpf(1.04, 0.91, distance)
		thunder.play()
