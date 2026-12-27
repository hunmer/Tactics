## 行动序手牌。卡底和纹章标明国籍，血条区分敌我。
class_name SrpgRingAvatar
extends SrpgButton

const Palette = preload("res://scripts/ui/ui_theme.gd")
const MAX_TILT := 0.9

var unit_id: String = ""
var reduce_motion := false
var _tilt_target := 0.0


func _ready() -> void:
	super._ready()
	set_process(false)
	gui_input.connect(_on_card_input)
	mouse_exited.connect(func(): _tilt_target = 0.0)


func _has_point(point: Vector2) -> bool:
	# 抵消卡片旋转，避免指针在边缘反复进出。
	return Rect2(position, size).has_point(get_transform() * point)


func _on_card_input(event: InputEvent) -> void:
	if disabled or reduce_motion or not event is InputEventMouseMotion:
		return
	if event.button_mask != 0 or is_zero_approx(event.relative.x):
		return
	_tilt_target = clampf(_tilt_target + event.relative.x * MAX_TILT / 10.0, -MAX_TILT, MAX_TILT)
	set_process(true)


func _process(delta: float) -> void:
	rotation_degrees = lerpf(rotation_degrees, _tilt_target, 1.0 - exp(-32.0 * delta))
	_tilt_target *= exp(-12.0 * delta)
	if absf(rotation_degrees) < 0.01 and absf(_tilt_target) < 0.01:
		rotation_degrees = 0.0
		_tilt_target = 0.0
		set_process(false)


func set_unit(unit: Dictionary, active: bool = false) -> void:
	unit_id = str(unit.get("id", unit.get("uid", "")))
	var nation := str(unit.get("nation", ""))
	var class_id := StringName(unit.get("class_id", ""))
	$Window/Emblem.texture = SrpgAssets.nation_emblem(nation)
	$Frame/Profession.texture = ProfessionVisual.profession_icon(class_id) if class_id != &"" else null
	var portrait_value := str(unit.get("portrait", unit_id))
	var portrait := $Window/Portrait as TextureRect
	portrait.texture = SrpgAssets.portrait(portrait_value, true)
	portrait.flip_h = SrpgAssets.should_flip(portrait_value, "left")
	var acted := bool(unit.get("acted", false))
	portrait.self_modulate = Color("909090") if acted else Color.WHITE
	$SelectionArrow.visible = active
	size_flags_vertical = SIZE_SHRINK_BEGIN if active else SIZE_SHRINK_END
	var fallback := Palette.SRPG_BLOOD_RED if unit.get("team") == "enemy" else Palette.SRPG_LEY_BLUE
	var color: Color = unit.get("hp_color", fallback)
	var base := get_theme_stylebox("normal").duplicate() as StyleBoxFlat
	base.bg_color = SrpgAssets.NATION_COLORS.get(nation, color.darkened(0.48))
	$Frame.self_modulate = Color(1.4, 1.4, 1.4) if active else Color.WHITE
	add_theme_stylebox_override("normal", base)
	add_theme_stylebox_override("disabled", base)
	var hover := base.duplicate() as StyleBoxFlat
	hover.bg_color = base.bg_color.lightened(0.22)
	add_theme_stylebox_override("hover", hover)
	add_theme_stylebox_override("pressed", hover)
	var maximum := maxf(1.0, float(unit.get("max_hp", 1)))
	var hp := clampf(float(unit.get("hp", 0)), 0.0, maximum)
	var fill := $Window/Health/Fill as ColorRect
	fill.color = color
	fill.anchor_right = hp / maximum
	disabled = unit_id.is_empty() or hp <= 0.0 or unit.get("dead", false)
	tooltip_text = "%s · HP %d/%d" % [str(unit.get("name", "未命名单位")), int(hp), int(maximum)]
	if acted:
		tooltip_text += " · 已行动"
