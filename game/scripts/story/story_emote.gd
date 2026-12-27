## 章回舞台与战场共用的发言标记。挂在对白层，尺寸不随地图缩放。
extends Sprite2D

## 图集每种表情占三行，入场只播一次，随后循环浮动。
const EMOTES := ["alert", "question", "silence", "anger"]
const INTRO_FRAMES := 7
const LOOP_FRAMES := 47

var _speaker: UnitSprite3D
var _kind: String
var _first_frame: int
var _age := 0.0
var _sounded := false


func _init(speaker: UnitSprite3D, kind := "") -> void:
	_speaker = speaker
	visible = false
	var dots := preload("res://scripts/story/speaking.gd").new()
	# 气泡尾巴偏左，让尖端对准演员，左边留给剧本表情。
	dots.position.x = 20
	add_child(dots)
	var index := EMOTES.find(kind)
	if index < 0:
		return
	_kind = kind
	texture = preload("res://assets/markers/emotes.png")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hframes = 18
	vframes = 12
	offset = Vector2(-34, -5)
	_first_frame = index * (INTRO_FRAMES + LOOP_FRAMES)
	frame = _first_frame


func _process(delta: float) -> void:
	visible = false
	if not is_instance_valid(_speaker) or not _speaker.is_visible_in_tree():
		return
	var camera := _speaker.get_viewport().get_camera_3d()
	if camera == null:
		return
	var head := _speaker.global_position + Vector3.UP * _speaker.get_head_y()
	if camera.is_position_behind(head):
		return
	var anchor := camera.unproject_position(head)
	if not get_viewport_rect().has_point(anchor):
		return
	visible = true
	position = (anchor + Vector2(0, -28)).round()
	if _kind.is_empty():
		return
	if not _sounded:
		_sounded = true
		get_node("/root/Sfx").play(StringName("emote_" + _kind))
	var current := floori(_age * 30.0)
	if current >= INTRO_FRAMES:
		current = INTRO_FRAMES + (current - INTRO_FRAMES) % LOOP_FRAMES
	frame = _first_frame + current
	_age += delta
