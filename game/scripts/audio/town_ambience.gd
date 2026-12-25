extends Node
## 每种环境音只播放一轨，取最近声源，避免沿岸或人群中音量叠加。

const Resolver := preload("res://scripts/studio/seed_content_resolver.gd")
const WATER_RADIUS := 6
const CHATTER_RADIUS := 5
var chatter: AudioStreamPlayer
var water: AudioStreamPlayer


func _ready() -> void:
	chatter = _layer("chatter")
	water = _layer("water")


func _layer(key: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = key
	player.bus = &"Effects"
	player.volume_linear = 0.0
	var source := Resolver.load_audio("res://assets/audio/ambience/amb_town_%s.ogg" % key) as AudioStreamOggVorbis
	if source != null:
		var stream := source.duplicate() as AudioStreamOggVorbis
		stream.loop = true
		player.stream = stream
	add_child(player)
	return player


func stop() -> void:
	for player: AudioStreamPlayer in [chatter, water]:
		player.stop()
		player.volume_linear = 0.0


func advance(pos: Vector2, chapter: Dictionary, quiet: bool, delta: float) -> void:
	var nearest := float(CHATTER_RADIUS)
	for npc: Dictionary in chapter.get("npcUnits", []):
		if not npc.get("isDead", false):
			nearest = minf(nearest, pos.distance_to(Vector2(npc.position)))
	var gain := 0.2 if quiet else 1.0
	_fade(chatter, gain * 0.32 * (1.0 - smoothstep(1.0, CHATTER_RADIUS, nearest)), delta)
	var distance := _water_distance(pos, chapter.map)
	_fade(water, gain * 0.42 * (1.0 - smoothstep(1.0, WATER_RADIUS, distance)), delta)


func _water_distance(pos: Vector2, terrain: Array) -> float:
	var cell := Vector2i(pos.round())
	var nearest := float(WATER_RADIUS * WATER_RADIUS)
	for y in range(maxi(0, cell.y - WATER_RADIUS), mini(terrain.size(), cell.y + WATER_RADIUS + 1)):
		var row = terrain[y]
		for x in range(maxi(0, cell.x - WATER_RADIUS), mini(row.size(), cell.x + WATER_RADIUS + 1)):
			if row[x] == &"water":
				nearest = minf(nearest, pos.distance_squared_to(Vector2(x, y)))
	return sqrt(nearest)


func _fade(player: AudioStreamPlayer, target: float, delta: float) -> void:
	if player.stream == null or (target == 0.0 and not player.playing):
		return
	player.volume_linear = move_toward(player.volume_linear, target, delta * 0.55)
	if player.volume_linear <= 0.0:
		player.stop()
	elif not player.playing:
		player.play()
