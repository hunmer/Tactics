## srpg_ring_avatar.gd — 行动序列用角色头像、选中箭头与阵营血条
class_name SrpgRingAvatar
extends SrpgButton

const UIThemeScript = preload("res://scripts/ui/ui_theme.gd")
const Assets = preload("res://ui/srpg/srpg_assets.gd")
const Ui = preload("res://ui/srpg/srpg_ui.gd")
const INSET := ComponentThemeScript.SPACE_XS
const ARROW_SPACE := 20

var unit_id: String = ""
var _ring: SrpgArtwork
var _portrait: TextureRect
var _marker: Polygon2D
var _status: SrpgPortraitStatus


func _init() -> void:
	skin = ComponentThemeScript.SRPG_ICON_BUTTON
	text = ""
	tooltip_text = "选择单位"
	_ring = Ui.node_portrait("", "ring_04.png", Color.WHITE, 0)
	_portrait = _ring.get_node("Portrait")
	_status = _ring.get_node("Status")
	add_child(_ring)
	_marker = Polygon2D.new()
	_marker.name = "SelectionArrow"
	_marker.color = Color(1.0, 0.82, 0.2)
	_marker.polygon = PackedVector2Array([
		Vector2(-3, 0), Vector2(3, 0), Vector2(3, 5), Vector2(8, 5),
		Vector2(0, 12), Vector2(-8, 5), Vector2(-3, 5),
	])
	_marker.hide()
	add_child(_marker)
	resized.connect(_layout_avatar)


func _ready() -> void:
	super._ready()
	_layout_avatar()


func _layout_avatar() -> void:
	_marker.position = Vector2(size.x * 0.5, 4)
	var diameter := maxf(0, minf(size.x - INSET * 2, size.y - ARROW_SPACE - INSET))
	_ring.size = Vector2.ONE * diameter
	_ring.position = Vector2((size.x - diameter) * 0.5, ARROW_SPACE)


func set_unit(unit: Dictionary, active: bool = false) -> void:
	unit_id = str(unit.get("id", unit.get("uid", "")))
	var portrait_value := str(unit.get("portrait", unit_id))
	_portrait.texture = Assets.portrait(portrait_value, false)
	_portrait.flip_h = Assets.should_flip(portrait_value, "left")
	var diameter := ComponentThemeScript.SRPG_RING_HEAD_ACTIVE if active else ComponentThemeScript.SRPG_RING_HEAD
	custom_minimum_size = Vector2(diameter, diameter + ARROW_SPACE + INSET)
	var team := str(unit.get("team", "ally"))
	_marker.visible = active
	var acted := bool(unit.get("acted", false))
	_portrait.self_modulate = Color("909090") if acted else Color.WHITE
	var fallback := UIThemeScript.SRPG_BLOOD_RED if team == "enemy" else UIThemeScript.SRPG_LEY_BLUE
	var color: Color = unit.get("hp_color", fallback)
	var maximum := maxf(1.0, float(unit.get("max_hp", 1)))
	var hp := clampf(float(unit.get("hp", 0)), 0.0, maximum)
	_ring.self_modulate = color
	_status.set_status(color, hp, maximum, active)
	disabled = unit_id.is_empty() or hp <= 0.0 or unit.get("dead", false)
	tooltip_text = "%s · HP %d/%d" % [str(unit.get("name", "未命名单位")), int(hp), int(maximum)]
	if acted:
		tooltip_text += " · 已行动"
