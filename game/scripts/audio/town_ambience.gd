extends Node
## 每种环境音只播放一轨，取最近声源，避免沿岸或人群中音量叠加。

const Resolver := preload("res://scripts/studio/seed_content_resolver.gd")
const Layout := preload("res://scripts/core/building_layout.gd")
const TERRAIN_RADIUS := 6
const CHATTER_RADIUS := 5
var chatter: AudioStreamPlayer
var water: AudioStreamPlayer
var fire: AudioStreamPlayer
var leaves: AudioStreamPlayer
var birds: AudioStreamPlayer
var crickets: AudioStreamPlayer
var _fires := PackedVector2Array()
var _trees := PackedVector2Array()
var _last_pos := Vector2.INF
var _water_gain := 0.0
var _woods_gain := 0.0
var _meadow_gain := 0.0
var _fire_gain := 0.0


func _ready() -> void:
	chatter = _layer("chatter")
	water = _layer("water")
	fire = _layer("fire")
	leaves = _layer("leaves")
	birds = _layer("birds")
	crickets = _layer("crickets")


func setup(chapter: Dictionary) -> void:
	_last_pos = Vector2.INF
	_fires.clear()
	_trees.clear()
	var assets: Dictionary = chapter.get("user_assets", {})
	for entry: Dictionary in chapter.get("buildings", []):
		var id := String(entry.asset_id)
		var tags: Array = assets.get(id, {}).get("tags", [])
		if "fire" in tags or id.ends_with("_campfire") or (id.ends_with("_fireplace") and not id.ends_with("_cold_fireplace")):
			for cell in Layout.occupied_cells(entry, assets):
				_fires.append(Vector2(cell))
		elif "tree" in tags or id == "pine_pine" or id.ends_with("_tree"):
			for cell in Layout.occupied_cells(entry, assets):
				_trees.append(Vector2(cell))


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
	for player: AudioStreamPlayer in [chatter, water, fire, leaves, birds, crickets]:
		player.stop()
		player.volume_linear = 0.0


func advance(pos: Vector2, chapter: Dictionary, quiet: bool, delta: float, night := 0.0, residents: Variant = null) -> void:
	if pos != _last_pos:
		_sample_ground(pos, chapter.map)
		_last_pos = pos
	var nearest := float(CHATTER_RADIUS)
	for npc: Dictionary in (chapter.get("npcUnits", []) if residents == null else residents):
		if not npc.get("isDead", false):
			nearest = minf(nearest, pos.distance_to(Vector2(npc.position)))
	var gain := 0.2 if quiet else 1.0
	_fade(chatter, gain * 0.32 * (1.0 - smoothstep(1.0, CHATTER_RADIUS, nearest)), delta)
	_fade(water, gain * 0.42 * _water_gain, delta)
	_fade(fire, gain * 0.40 * _fire_gain, delta)
	_fade(leaves, gain * 0.22 * _woods_gain, delta)
	_fade(birds, gain * 0.21 * (1.0 - night) * maxf(_woods_gain, 0.45 * _meadow_gain), delta)
	_fade(crickets, gain * 0.16 * night * maxf(_woods_gain, _meadow_gain), delta)


func _sample_ground(pos: Vector2, terrain: Array) -> void:
	var cell := Vector2i(pos.round())
	var stream := INF
	var woods := INF
	var meadow := INF
	var flame := INF
	for point in _fires:
		flame = minf(flame, pos.distance_squared_to(point))
	for point in _trees:
		woods = minf(woods, pos.distance_squared_to(point))
	for y in range(maxi(0, cell.y - TERRAIN_RADIUS), mini(terrain.size(), cell.y + TERRAIN_RADIUS + 1)):
		var row = terrain[y]
		for x in range(maxi(0, cell.x - TERRAIN_RADIUS), mini(row.size(), cell.x + TERRAIN_RADIUS + 1)):
			match row[x]:
				&"water": stream = minf(stream, pos.distance_squared_to(Vector2(x, y)))
				&"forest": woods = minf(woods, pos.distance_squared_to(Vector2(x, y)))
				&"grass": meadow = minf(meadow, pos.distance_squared_to(Vector2(x, y)))
	_water_gain = 1.0 - smoothstep(1.0, TERRAIN_RADIUS, sqrt(stream))
	_woods_gain = 1.0 - smoothstep(1.0, TERRAIN_RADIUS, sqrt(woods))
	_meadow_gain = 1.0 - smoothstep(1.0, TERRAIN_RADIUS, sqrt(meadow))
	_fire_gain = 1.0 - smoothstep(1.0, 5.0, sqrt(flame))


func _fade(player: AudioStreamPlayer, target: float, delta: float) -> void:
	if player.stream == null or (target == 0.0 and not player.playing):
		return
	player.volume_linear = move_toward(player.volume_linear, target, delta * 0.55)
	if player.volume_linear <= 0.0:
		player.stop()
	elif not player.playing:
		player.play()
