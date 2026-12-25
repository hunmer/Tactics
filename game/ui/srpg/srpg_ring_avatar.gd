## 行动序竖卡。阵营色用于卡底和血条，选中与已行动分别由箭头和立绘亮度表示。
class_name SrpgRingAvatar
extends SrpgButton

const Palette = preload("res://scripts/ui/ui_theme.gd")

var unit_id: String = ""


func set_unit(unit: Dictionary, active: bool = false) -> void:
	unit_id = str(unit.get("id", unit.get("uid", "")))
	var portrait_value := str(unit.get("portrait", unit_id))
	var portrait := $Window/Portrait as TextureRect
	portrait.texture = SrpgAssets.portrait(portrait_value, true)
	portrait.flip_h = SrpgAssets.should_flip(portrait_value, "left")
	var acted := bool(unit.get("acted", false))
	portrait.self_modulate = Color("909090") if acted else Color.WHITE
	$SelectionArrow.visible = active
	var fallback := Palette.SRPG_BLOOD_RED if unit.get("team") == "enemy" else Palette.SRPG_LEY_BLUE
	var color: Color = unit.get("hp_color", fallback)
	var base := get_theme_stylebox("normal").duplicate() as StyleBoxFlat
	base.border_color = color
	base.bg_color = Color("18131a").lerp(color, 0.86 if active else 0.58)
	$Frame.self_modulate = Color(1.45, 1.32, 1.0) if active else Color.WHITE
	add_theme_stylebox_override("normal", base)
	add_theme_stylebox_override("disabled", base)
	var hover := base.duplicate() as StyleBoxFlat
	hover.bg_color = base.bg_color.lightened(0.22)
	hover.border_color = color.lightened(0.22)
	add_theme_stylebox_override("hover", hover)
	add_theme_stylebox_override("pressed", hover)
	var focus := base.duplicate() as StyleBoxFlat
	focus.draw_center = false
	focus.border_color = hover.border_color
	add_theme_stylebox_override("focus", focus)
	var maximum := maxf(1.0, float(unit.get("max_hp", 1)))
	var hp := clampf(float(unit.get("hp", 0)), 0.0, maximum)
	var fill := $Window/Health/Fill as ColorRect
	fill.color = color
	fill.anchor_right = hp / maximum
	disabled = unit_id.is_empty() or hp <= 0.0 or unit.get("dead", false)
	tooltip_text = "%s · HP %d/%d" % [str(unit.get("name", "未命名单位")), int(hp), int(maximum)]
	if acted:
		tooltip_text += " · 已行动"
