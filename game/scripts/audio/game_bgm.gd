## 根播放器始终代表当前曲目。仅在交叉淡化期间，子播放器续播上一首。
extends AudioStreamPlayer

const Resolver := preload("res://scripts/studio/seed_content_resolver.gd")
const PreviewCapture := preload("res://scripts/studio/preview_capture.gd")
const TRACK_PATH := "res://assets/audio/bgm/%s.mp3"
const VOLUME_DB := -24.0
const BATTLE_VOLUME_DB := -16.0
const STORY_PREVIEW_VOLUME_DB := -16.0
const FADE_SECONDS := 0.65
static var _story_tracks: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/story_tracks.json"))

var _test_muted := false
var _default_volume_db := VOLUME_DB
var _target_volume_db := VOLUME_DB
var _active_worlds := 0
var _tail := AudioStreamPlayer.new()
var _tail_id := ""
var _fade: Tween
var track_id := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	bus = &"Music"
	if CmdArgs.has_flag("story-flow-preview"):
		_default_volume_db = STORY_PREVIEW_VOLUME_DB
	_target_volume_db = _default_volume_db
	volume_db = _target_volume_db
	_tail.name = "FadingOut"
	_tail.bus = bus
	add_child(_tail)
	# Autoload 先于主场景就绪，启动时确定策略，避免预览切入战斗或剧情后重新响起。
	_test_muted = _test_launch(OS.get_cmdline_args()) and not CmdArgs.get_bool("test-bgm", false)
	# 无声 headless 不创建默认播放实例，录制与实际音频输出仍自动播放。
	var silent := DisplayServer.get_name() == "headless" and AudioServer.get_driver_name() == "Dummy"
	switch_track("bgm_menu_main", not silent or OS.has_feature("movie"))


static func _test_launch(args: PackedStringArray) -> bool:
	if CmdArgs.has_flag("preview-layout") or CmdArgs.get_bool("test-scene", false):
		return true
	for flag in PreviewCapture.FLAGS:
		if CmdArgs.has_flag(flag):
			return true
	for arg in args:
		var path := arg.replace("\\", "/").trim_prefix("--scene=")
		if path.begins_with("uid://"):
			path = ResourceUID.get_id_path(ResourceUID.text_to_id(path))
		if path.get_extension().to_lower() not in ["tscn", "scn"]:
			continue
		path = ProjectSettings.localize_path(path).trim_prefix("res://").trim_prefix("./")
		if path.begins_with("scenes/test/") or path.begins_with("tests/") or path.begins_with("ui/") \
				or path == "scenes/StoryFlowPreview.tscn":
			return true
	return false


static func story_track(id: String) -> String:
	# 工作台若补齐了同名实体，优先使用原曲。
	if _story_tracks.has(id) and not Resolver.exists(TRACK_PATH % id):
		return _story_tracks[id]
	return id


func capture() -> Dictionary:
	# Godot 暂停后 playing 为 false，播放实例仍然存在，须保留暂停点。
	return {"id": track_id, "target_db": _target_volume_db, "stream": stream, "playing": playing, "paused": stream_paused,
		"position": get_playback_position() if has_stream_playback() else 0.0}


func switch_track(id: String, start := true, battle := false) -> bool:
	var target_db := BATTLE_VOLUME_DB if battle else _default_volume_db
	if id == track_id and playing and not stream_paused:
		_set_same_track_volume(target_db)
		return true
	if _tail.playing and id == _tail_id:
		_replace(id, _tail.stream, start, false, 0.0, target_db)
		return true
	var source := Resolver.load_audio(TRACK_PATH % id) as AudioStreamMP3
	if source == null:
		push_warning("BGM 不可用（%s），保留当前音乐" % id)
		return false
	var next := source.duplicate() as AudioStreamMP3
	next.loop = not (id.begins_with("bgm_result_") or id.begins_with("bgm_end_") or id == "bgm_story_bloodrite")
	_replace(id, next, start, false, 0.0, target_db)
	return true


func _set_same_track_volume(target_db: float) -> void:
	if _target_volume_db == target_db:
		return
	if _fade != null:
		_fade.kill()
		_stop_tail()
	_target_volume_db = target_db
	volume_db = target_db


func restore(previous: Dictionary) -> void:
	if previous.is_empty():
		return
	if stream == previous.stream:
		_set_same_track_volume(previous.target_db)
		return
	_replace(previous.id, previous.stream, previous.playing or previous.paused, previous.paused, previous.position, previous.target_db)


func _replace(id: String, next: AudioStream, start: bool, paused: bool, position: float, target_db: float) -> void:
	# 保留曲目状态供剧情和战斗还原，不创建播放实例。
	if _test_muted:
		start = false
		paused = false
	if _fade != null:
		_fade.kill()
	# 刚进入一幕就跳过时，原曲可能尚未淡出。接回它当前的位置和音量，避免叠播。
	var gain := 0.0
	if _tail.playing and _tail.stream == next:
		gain = _tail.volume_linear
		position = _tail.get_playback_position()
		_stop_tail()
	# 快速跳幕时只保留较响的一路，避免刚淡入的曲子突然变成满音量。
	if not start or _active_worlds > 0:
		_stop_tail()
	elif playing and not stream_paused and (not _tail.playing or volume_db >= _tail.volume_db):
		_tail_id = track_id
		_tail.stream = stream
		_tail.volume_db = volume_db
		_tail.play(get_playback_position())
	track_id = id
	stream = next
	_target_volume_db = target_db
	volume_db = _target_volume_db
	if start and next != null:
		play(position)
	stream_paused = paused or _active_worlds > 0
	if _tail.playing or gain > 0.0:
		_fade = create_tween().set_parallel()
		_fade.tween_property(_tail, "volume_linear", 0.0, FADE_SECONDS)
		if playing and not stream_paused:
			volume_linear = gain
			_fade.tween_property(self, "volume_linear", db_to_linear(_target_volume_db), FADE_SECONDS)
		_fade.chain().tween_callback(_stop_tail)


func _stop_tail() -> void:
	_tail.stop()
	_tail.stream = null
	_tail_id = ""


func yield_to_world(world_audio: Node) -> void:
	world_audio.tree_exited.connect(_on_world_audio_exited, CONNECT_ONE_SHOT)
	_active_worlds += 1
	_stop_tail()
	stream_paused = true


func _on_world_audio_exited() -> void:
	_active_worlds -= 1
	stream_paused = _active_worlds > 0
