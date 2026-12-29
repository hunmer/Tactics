extends Label

var _cues: Array[Dictionary] = []
var _video: VideoStreamPlayer


func _ready() -> void:
	_video = get_parent() as VideoStreamPlayer
	load_srt("")


func load_srt(source: String) -> void:
	_cues.clear()
	var timing := RegEx.create_from_string(r"(?m)^(\d+):(\d\d):(\d\d)[,.](\d{3})\s+-->\s+(\d+):(\d\d):(\d\d)[,.](\d{3})")
	for block in source.replace("\r", "").split("\n\n", false):
		var stamp := timing.search(block)
		if stamp == null:
			continue
		var line := block.find("\n", stamp.get_end())
		if line >= 0:
			_cues.append({start = _seconds(stamp, 1), end = _seconds(stamp, 5), content = block.substr(line).strip_edges()})
	set_process(_video != null and not _cues.is_empty())
	show_at(0.0)


func _seconds(stamp: RegExMatch, i: int) -> float:
	return stamp.get_string(i).to_int() * 3600 + stamp.get_string(i + 1).to_int() * 60 \
		+ stamp.get_string(i + 2).to_int() + stamp.get_string(i + 3).to_int() / 1000.0


func _process(_delta: float) -> void:
	show_at(_video.stream_position)


func show_at(seconds: float) -> void:
	var caption := ""
	for cue in _cues:
		if seconds >= cue.start and seconds < cue.end:
			caption = cue.content
			break
	text = caption
	visible = not caption.is_empty()
