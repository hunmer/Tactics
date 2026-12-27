## story_captions_overlay.gd — 复用 SRPG 对话视图播放章回 captions 幕（幕/lines
## 格式）。与 studio_dialogue_overlay（graph nodes 格式）并行：本通道消费
## StoryCaptions 解析产物，按 speakers.side 与 emotion 显示表情、narrator 居中，跳过/快
## 进走 srpg_dialogue_view 既有能力。纯表现层：不碰结算内核，素材缺失一律
## 降级（无立绘/不切 BGM）并 push_warning 登记，不阻断。
extends CanvasLayer

signal finished
signal speaker_changed(key: String, speaker: Dictionary)
signal choice_selected(choice_id: String)
## 地图舞台模式：本句已推进，以及玩家要求跳过整幕。
signal line_finished
signal skip_requested

const DialogueView = preload("res://ui/srpg/views/srpg_dialogue_view.gd")
const Captions := preload("res://scripts/story/story_captions.gd")
const Resolver := preload("res://scripts/studio/seed_content_resolver.gd")

const ImageService := preload("res://scripts/assets/user_asset_service.gd")
const GameBgm := preload("res://scripts/audio/game_bgm.gd")
const VOICE_REGISTRY := "res://assets/audio/voice/voice_registry.json"

## 表情图按 4 列 × 3 行排列，从左上角开始编号。未知情绪取第 0 格。
const EXPRESSION_CELLS := {
	"neutral": 0, "calm": 0, "serious": 0, "serene": 0,
	"smile": 1, "gentle": 1, "relieved": 1, "hopeful": 1, "sincere": 1,
	"happy": 2, "laugh": 2,
	"smirk": 3, "confident": 3,
	"sad": 4, "melancholy": 4, "tired": 4,
	"cry": 5, "despair": 5, "broken": 5, "pain": 5,
	"angry": 6, "fierce": 6, "fanatic": 6,
	"stern": 7, "cold": 7, "determined": 7,
	"shock": 8, "surprised": 8, "panic": 8, "awe": 8,
	"alert": 9, "suspicious": 9, "hesitant": 9,
	"shy": 10, "flustered": 11,
}

var battle_mode := false
## 地图舞台模式：背景是地图，台词由剧场逐句送来。两句之间对话框保留在底部，只停用推进。
var staged := false
var _background: TextureRect
var _previous: TextureRect
var _veil: ColorRect
var _transition: Tween
var _view: SrpgView
var _captions: Dictionary
var _scene: Dictionary
var _index: int = 0
var _end_label: String = "继续"
var _preview_options: Dictionary
var _done := false
var _portrait_cache: Dictionary
var _expressions: Dictionary
var _voice_queue: Array[AudioStream] = []
var _voice_player: AudioStreamPlayer
var _line_sfx := preload("res://scripts/story/story_sfx.gd").new()
var _voices: Dictionary
var _bgm_player: GameBgm
var _bgm_previous := {}


## 播放一幕：captions 为 StoryCaptions 解析产物，scene 为其中一幕 dict。
## end_label 为最后一行的推进按钮文案（战前幕可传“开始战斗”）。
## preview_options 仅由独立预览传入；可将流程分支显示在最后一行。
func play(captions: Dictionary, scene: Dictionary, end_label: String = "继续", preview_options: Dictionary = {}) -> void:
	layer = 40
	_captions = captions
	_scene = scene
	_index = maxi(0, int(preview_options.get("start_line", 0)))
	_end_label = end_label
	_preview_options = preview_options
	_view = DialogueView.new()
	add_child(_view)
	add_child(_line_sfx)
	if not battle_mode and not staged:
		_build_background()
		# 直接从某句开始时恢复上一张背景，不触发之前的台词、语音或转场。
		var lines: Array = scene.get("lines", [])
		for i in range(mini(_index, lines.size()) - 1, -1, -1):
			if lines[i].has("background"):
				_change_background(lines[i].background, {})
				if _background.texture != null:
					break
	_view.action_requested.connect(_on_action)
	_swap_bgm(str(scene.get("bgm", "")))
	if staged:
		_view.hide()
	else:
		_show_line()


func captions() -> Dictionary:
	return _captions


## 显示一句并等待推进（地图舞台模式）。said 来自 CutsceneScript.expand_say。
func say(said: Dictionary) -> void:
	if _done:
		return
	var lines: Array = _scene.get("lines", [])
	_index = said.line if said.line >= 0 else -1
	var line: Dictionary = lines[_index] if _index >= 0 else {"speaker": said.speaker_key, "text": said.text, "emotion": said.emotion}
	var speaker: Dictionary = said.speaker
	if speaker.is_empty() and said.get("handle") is UnitSprite3D:
		speaker = {"name": str(said.handle.unit.get("name", "")), "side": "left"}
	_view.show()
	_present(line, speaker)
	var marker: Node2D
	if said.get("handle") is UnitSprite3D and said.speaker_key != "narrator":
		marker = show_speaker(said.handle, said.get("emote", ""))
	await line_finished
	if is_instance_valid(marker):
		marker.free()
	if not _done:
		_view.pause_advance()


func show_speaker(sprite: UnitSprite3D, emote := "") -> Node2D:
	var marker := preload("res://scripts/story/story_emote.gd").new(sprite, emote)
	marker.name = "SpeakerMarker"
	marker.z_index = -1
	add_child(marker)
	return marker


func cancel_line() -> void:
	_stop_line_audio()
	line_finished.emit()


func _build_background() -> void:
	var layer_view := preload("res://ui/layouts/story_background.tscn").instantiate()
	_view.add_child(layer_view)
	_view.move_child(layer_view, 0)
	_previous = layer_view.get_node("Previous")
	_background = layer_view.get_node("Background")
	_veil = layer_view.get_node("Veil")


## 手动收尾（外部不再等待时安全调用；幂等）。
func stop() -> void:
	_finish()


func _show_line() -> void:
	var lines: Array = _scene.get("lines", [])
	if _index >= lines.size():
		_finish()
		return
	var line: Dictionary = lines[_index]
	_present(line, _captions.get("speakers", {}).get(str(line.get("speaker", "")), {}))


func _present(line: Dictionary, speaker: Dictionary) -> void:
	_end_transition()
	if _background != null and line.has("background"):
		_change_background(line.background, line.get("transition", {}))
	var last: bool = _index == _scene.get("lines", []).size() - 1
	var speaker_key := str(line.get("speaker", ""))
	speaker_changed.emit(speaker_key, speaker)
	var model := {
		"typewriter": true,
		"history_portrait": speaker.get("portrait", ""),
		"chapter_title": str(_scene.get("title", "")),
		"speaker": "" if speaker_key == "narrator" else Captions.speaker_display_name(speaker),
		"text": str(line.get("text", "")),
		"can_skip": true,
		"battle_mode": battle_mode,
		"fade_portraits": not battle_mode,
		"advance_text": _end_label if last else "继续",
	}
	if not _preview_options.is_empty():
		model["show_back"] = false
		if last:
			model["choices"] = _preview_options.get("choices", [])
	elif last and _scene.has("choices"):
		model["choices"] = _scene["choices"]
		model["show_skip"] = false
	var color: Variant = speaker.get("color", null)
	if color is Color:
		model["speaker_color"] = color
	var side := str(speaker.get("side", "center"))
	var portrait := _resolve_speaker_portrait(speaker, line.get("emotion", "neutral")) if side != "center" else null
	if side == "left":
		if portrait != null:
			model["left_texture"] = portrait
		model["active_side"] = "left"
	elif side == "right":
		if portrait != null:
			model["right_texture"] = portrait
		model["active_side"] = "right"
	# center（含旁白）：无立绘、双侧不高亮。
	_view.set_model(model)
	_stop_line_audio()
	_play_voice(speaker_key, line)
	_line_sfx.play_cue(line.get("sfx", ""), _voice_player != null and _voice_player.playing)
	_view.focus_first()


## 没有换景指令或图片不可用时，沿用当前幕的上一张背景。
func _change_background(id: String, effect: Dictionary) -> void:
	var path: String = _captions.get("backgrounds", {}).get(id, "")
	var image := Image.new()
	if path.is_empty() or not FileAccess.file_exists(path) or ImageService.decode_image_bytes(FileAccess.get_file_as_bytes(path), image).is_empty():
		push_warning("会话背景图不可用：%s" % id)
		return
	_previous.texture = _background.texture
	_background.texture = ImageTexture.create_from_image(image)
	if effect.is_empty():
		_previous.texture = null
		return
	var seconds := float(effect.duration_ms) / 1000.0
	_transition = create_tween()
	match effect.type:
		"crossfade":
			_background.modulate.a = 0.0
			_transition.tween_property(_background, "modulate:a", 1.0, seconds)
		"fade_black", "fade_white":
			_background.hide()
			_veil.color = Color.BLACK if effect.type == "fade_black" else Color.WHITE
			_veil.modulate.a = 0.0
			_veil.show()
			_transition.tween_property(_veil, "modulate:a", 1.0, seconds * 0.5)
			_transition.tween_callback(_background.show)
			_transition.tween_property(_veil, "modulate:a", 0.0, seconds * 0.5)
		"slide_left", "slide_right":
			_background.position.x = _background.size.x * (-1.0 if effect.type == "slide_left" else 1.0)
			_transition.tween_property(_background, "position:x", 0.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_transition.finished.connect(_end_transition)


## 快进时立即落到目标背景，避免上一句的 Tween 覆盖下一句。
func _end_transition() -> void:
	if _transition == null:
		return
	_transition.kill()
	_transition = null
	_previous.texture = null
	_background.position = Vector2.ZERO
	_background.modulate.a = 1.0
	_background.show()
	_veil.hide()


func _play_next_voice() -> void:
	if not _voice_queue.is_empty():
		_voice_player.stream = _voice_queue.pop_front()
		_voice_player.play()


func _stop_line_audio() -> void:
	_line_sfx.stop()
	_voice_queue.clear()
	if _voice_player != null:
		_voice_player.stop()


func _play_voice(speaker: String, line: Dictionary) -> void:
	var slot := str(line.get("voice_slot", ""))
	var voice_ja := str(line.get("voice_ja", ""))
	var parts: Variant = line.get("voice_ja_parts", [])
	if not parts is Array:
		parts = []
	if speaker == "narrator" or (slot.is_empty() and voice_ja.is_empty() and parts.is_empty()):
		return
	if _voice_player == null:
		_voice_player = AudioStreamPlayer.new()
		_voice_player.finished.connect(_play_next_voice)
		_voice_player.bus = &"Effects"
		add_child(_voice_player)
		_view.voice_player = _voice_player
		if FileAccess.file_exists(VOICE_REGISTRY):
			var registry: Variant = JSON.parse_string(FileAccess.get_file_as_string(VOICE_REGISTRY))
			if registry is Dictionary and registry.get("characters") is Dictionary:
				_voices = registry["characters"]
	# 先验证整组，缺段时回退原整句，避免说半句再重播。
	var loaded := {}
	for part in parts:
		if not part is String or not part.begins_with("audio/voice/story_ja/") or ".." in part or "\\" in part:
			_voice_queue.clear()
			break
		if not loaded.has(part):
			loaded[part] = Resolver.load_audio("res://assets/" + part)
		if loaded[part] == null:
			_voice_queue.clear()
			break
		_voice_queue.append(loaded[part])
	if not _voice_queue.is_empty():
		_play_next_voice()
		return
	_voice_player.stream = null
	if voice_ja.begins_with("audio/voice/story_ja/") and not voice_ja.contains(".."):
		_voice_player.stream = Resolver.load_audio("res://assets/" + voice_ja)
	if _voice_player.stream == null and not slot.is_empty():
		var path := str(_voices.get(speaker, {}).get("voices", {}).get(slot, {}).get("path", ""))
		if not path.is_empty():
			_voice_player.stream = Resolver.load_audio(path)
	if _voice_player.stream != null:
		_voice_player.play()


func _on_action(action: String, payload: Dictionary) -> void:
	if _done:
		return
	match action:
		"dialogue.skip":
			if staged:
				_stop_line_audio()
				skip_requested.emit()
				return
			# 抉择幕不能跳过抉择本身：直接翻到末行给出选项。
			if _preview_options.is_empty() and _scene.has("choices"):
				_index = (_scene["lines"] as Array).size() - 1
				_show_line()
				return
			_finish()
		"dialogue.advance":
			if not (_view.model.get("choices", []) as Array).is_empty():
				return
			if staged:
				cancel_line()
				return
			_index += 1
			_show_line()
		"dialogue.choice":
			var choice_id := str(payload.get("choice_id", ""))
			for choice: Dictionary in _view.model.get("choices", []):
				if choice["id"] == choice_id:
					choice_selected.emit(choice_id)
					if staged:
						cancel_line()
						return
					_finish()
					return


## 缓存网格及单格引用，重复使用同一表情时不会重新触发动画。
func _resolve_speaker_portrait(speaker: Dictionary, emotion: String) -> Texture2D:
	var path := str(speaker.get("expression_sheet", ""))
	var sheet := _portrait_texture(path)
	if sheet != null and sheet.get_width() * 3 == sheet.get_height() * 4 and sheet.get_width() % 4 == 0:
		var cell: int = EXPRESSION_CELLS.get(emotion.strip_edges().to_lower(), 0)
		var key := "%s#%d" % [path, cell]
		if not _expressions.has(key):
			var size := sheet.get_width() / 4
			var frame := AtlasTexture.new()
			frame.atlas = sheet
			frame.region = Rect2(cell % 4 * size, floori(cell / 4.0) * size, size, size)
			frame.filter_clip = true
			_expressions[key] = frame
		return _expressions[key]
	return _portrait_texture(str(speaker.get("portrait", "")))


func _portrait_texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if not _portrait_cache.has(path):
		_portrait_cache[path] = Resolver.load_texture(path)
		if _portrait_cache[path] == null:
			push_warning("story: 角色图片不可用：%s" % path)
	return _portrait_cache[path]


## 幕 BGM：bgm 为素材 id（约定 res://assets/audio/bgm/<id>.mp3）。缺失登记
## 警告不阻断；存在则经 Bgm autoload（Music 总线）切曲，幕毕恢复原曲。
func _swap_bgm(bgm_id: String) -> void:
	if bgm_id.is_empty():
		return
	var bgm := get_node_or_null("/root/Bgm") as GameBgm
	if bgm == null:
		return
	var previous := bgm.capture()
	if bgm.switch_track(GameBgm.story_track(bgm_id)):
		_bgm_player = bgm
		_bgm_previous = previous


func _restore_bgm() -> void:
	if is_instance_valid(_bgm_player):
		_bgm_player.restore(_bgm_previous)
	_bgm_player = null
	_bgm_previous = {}


func _exit_tree() -> void:
	_restore_bgm()


func _finish() -> void:
	if _done:
		return
	_done = true
	if staged:
		line_finished.emit()
	_end_transition()
	_stop_line_audio()
	if _view != null:
		_view.hide()
	_restore_bgm()
	finished.emit()
	queue_free()
