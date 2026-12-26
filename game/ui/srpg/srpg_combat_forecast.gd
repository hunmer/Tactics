## srpg_combat_forecast.gd — 全幅底部对称战斗预测；纯展示，不计算命中/伤害/反击
class_name SrpgCombatForecast
extends Control

signal action_requested(action: String, payload: Dictionary)

const ComponentThemeScript = preload("res://ui/theme/component_theme.gd")
const UIThemeScript = preload("res://scripts/ui/ui_theme.gd")
const Assets = preload("res://ui/srpg/srpg_assets.gd")
const Ui = preload("res://ui/srpg/srpg_ui.gd")

var model: Dictionary = {}
var reduce_motion: bool = false
var _left_circle: SrpgMagicCircle
var _right_circle: SrpgMagicCircle
var _left_portrait: TextureRect
var _right_portrait: TextureRect
var _left_wing: PixelVBox
var _center: PixelVBox
var _right_wing: PixelVBox
var _content: PixelMargin
var _enter_tween: Tween


func _init() -> void:
	theme = ComponentThemeScript.create()
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	offset_top = -ComponentThemeScript.SRPG_FORECAST_HEIGHT
	offset_bottom = 0
	custom_minimum_size.y = ComponentThemeScript.SRPG_FORECAST_HEIGHT
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var layout := preload("res://ui/layouts/forecast.tscn").instantiate()
	add_child(layout)
	_left_circle = layout.get_node("%LeftCircle")
	_right_circle = layout.get_node("%RightCircle")
	_left_portrait = layout.get_node("%ForecastPortraitLeft")
	_right_portrait = layout.get_node("%ForecastPortraitRight")
	_content = layout.get_node("%ForecastContent")
	_left_wing = layout.get_node("%LeftWing")
	_center = layout.get_node("%Center")
	_right_wing = layout.get_node("%RightWing")
	_center.get_node("%Weapon_attacker").pressed.connect(_change_weapon)
	visible = false


func _change_weapon() -> void:
	action_requested.emit("battle.weapon", {"screen_id": "battle", "unit_id": str(model.attacker.get("id", ""))})


func show_forecast(value: Dictionary) -> void:
	model = value
	reduce_motion = bool(model.get("reduce_motion", false))
	_left_circle.reduce_motion = reduce_motion
	_right_circle.reduce_motion = reduce_motion
	visible = not model.is_empty()
	if not visible:
		return
	var attacker: Dictionary = model.get("attacker", {})
	var defender: Dictionary = model.get("defender", {})
	var left_color := _team_color(attacker, "ally")
	var right_color := _team_color(defender, "enemy")
	_left_circle.self_modulate = left_color
	_right_circle.self_modulate = right_color
	_update_portrait(_left_portrait, attacker, "left")
	_update_portrait(_right_portrait, defender, "right")
	_rebuild_wing(_left_wing, attacker, true, left_color)
	_rebuild_wing(_right_wing, defender, false, right_color)
	_update_center(attacker, defender, left_color, right_color)
	call_deferred("_play_enter")


func clear() -> void:
	model.clear()
	visible = false


func _update_portrait(rect: TextureRect, unit: Dictionary, side: String) -> void:
	var value := str(unit.get("portrait", unit.get("id", "")))
	rect.texture = Assets.portrait(value, true)
	rect.flip_h = Assets.should_flip(value, side)
	Ui.clear_children(rect)
	if rect.texture == null or bool(unit.get("portrait_placeholder", false)):
		var placeholder := Ui.label(str(unit.get("portrait_notice", "立绘未接入")), ComponentThemeScript.SRPG_CAPTION, true)
		placeholder.name = "PortraitPlaceholder"
		placeholder.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		placeholder.offset_left = -ComponentThemeScript.SRPG_FORECAST_BUST_WIDTH / 2
		placeholder.offset_right = ComponentThemeScript.SRPG_FORECAST_BUST_WIDTH / 2
		placeholder.offset_top = -ComponentThemeScript.SPACE_LG * 2
		placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		placeholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.add_child(placeholder)


func _team_color(unit: Dictionary, fallback_team: String) -> Color:
	return UIThemeScript.SRPG_BLOOD_RED if unit.get("team", fallback_team) == "enemy" else UIThemeScript.SRPG_LEY_BLUE


func _rebuild_wing(box: PixelVBox, unit: Dictionary, attacker: bool, team_color: Color) -> void:
	Ui.clear_children(box)
	var heading := Ui.hbox(ComponentThemeScript.SPACE_SM)
	box.add_child(heading)
	var role := Ui.label("先攻" if attacker else "后攻", ComponentThemeScript.SRPG_BLUE)
	role.add_theme_color_override("font_color", team_color)
	heading.add_child(role)
	heading.add_child(Ui.label(str(unit.get("name", "暂无单位")), ComponentThemeScript.SRPG_FORECAST_NAME))
	var class_text := "%s · Lv.%s" % [str(unit.get("class_name", "未接入职业")), str(unit.get("level", "—"))]
	if unit.has("mp") and unit.has("max_mp"):
		class_text += " · MP %s/%s" % [unit.get("mp"), unit.get("max_mp")]
	box.add_child(Ui.label(class_text, ComponentThemeScript.SRPG_CAPTION))
	var terrain: Dictionary = unit.get("terrain", {}) if unit.get("terrain", {}) is Dictionary else {}
	var terrain_text := str(unit.get("terrain", "地形未接入")) if not unit.get("terrain", {}) is Dictionary else str(terrain.get("name", "地形未接入"))
	if not terrain.is_empty():
		terrain_text += " · 防%s 避%s%%" % [str(terrain.get("def", "—")), str(terrain.get("avoid", "—"))]
	box.add_child(Ui.label(terrain_text, ComponentThemeScript.SRPG_CAPTION, true))
	if unit.has("position_bonus"):
		box.add_child(Ui.label(unit.position_bonus, ComponentThemeScript.SRPG_CAPTION, true))
	_update_icons(unit, attacker)


func _update_icons(unit: Dictionary, attacker: bool) -> void:
	var side := "attacker" if attacker else "defender"
	var weapon := _center.get_node("%Weapon_" + side) as Button
	weapon.icon = unit.get("weapon_icon")
	if weapon.icon == null:
		weapon.icon = Assets.ui_texture("icon_swords.png")
	weapon.disabled = not attacker or not bool(model.get("can_change_weapon", false))
	weapon.tooltip_text = str(unit.get("weapon", "武器未接入")) + ("" if weapon.disabled else " · 切换武器")
	var list := _center.get_node("%Icons_" + side) as HFlowContainer
	Ui.clear_children(list)
	(list.get_parent() as ScrollContainer).scroll_vertical = 0
	var skills: Array = unit.get("skills", [])
	if skills.is_empty():
		var empty := Ui.label("—", ComponentThemeScript.SRPG_MUTED)
		empty.tooltip_text = str(unit.get("skills_empty_text", "暂无战技"))
		empty.mouse_filter = Control.MOUSE_FILTER_PASS
		empty.name = "ForecastSkillsEmpty_%s" % side
		list.add_child(empty)
		return
	for value: Variant in skills:
		if not value is Dictionary:
			continue
		var skill: Dictionary = value
		var skill_id := str(skill.get("id", ""))
		var icon: Variant = skill.get("icon_texture")
		if icon == null:
			icon = skill.get("icon", "icon_crystal.png")
		var slot := Ui.button("", icon, ComponentThemeScript.SRPG_ICON_BUTTON)
		slot.flat = true
		slot.expand_icon = true
		slot.icon_size = 40
		slot.custom_minimum_size = Vector2(44, 44)
		slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		slot.name = "ForecastSkill_%s_%s" % [side, skill_id]
		var usable := bool(skill.get("usable", true))
		var selectable := bool(skill.get("selectable", false))
		slot.disabled = not usable or not selectable or skill_id.is_empty()
		var disabled_reason := str(skill.get("disabled_reason", ""))
		var select_hint := str(skill.get("select_hint", "确认预览阶段不可切换战技：请取消后经左侧战技菜单选择"))
		slot.tooltip_text = disabled_reason if not usable and not disabled_reason.is_empty() else select_hint
		if not slot.disabled:
			slot.tooltip_text = str(skill.get("desc", "选择战技"))
			slot.pressed.connect(func() -> void:
				action_requested.emit("battle.select_skill", {"screen_id": "battle", "unit_id": str(unit.get("id", "")), "skill_id": skill_id})
			)
		slot.tooltip_text = str(skill.get("name", skill_id)) + "\n" + slot.tooltip_text
		if usable:
			slot.add_theme_color_override("icon_disabled_color", Color.WHITE)
		var row := Ui.vbox(0)
		list.add_child(row)
		row.add_child(slot)
		var cost := "MP %d" % int(skill.get("mp_cost", 0))
		var detail := Ui.label(cost, ComponentThemeScript.SRPG_CAPTION)
		detail.name = "SkillCost"
		detail.custom_minimum_size.x = 48
		detail.clip_text = true
		detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if not usable:
			var remaining := int(skill.get("cooldown_left", 0))
			var reason := "冷却 %d" % remaining if remaining > 0 else disabled_reason.get_slice("（", 0)
			detail.text = cost + "\n" + (reason if not reason.is_empty() else "不可用")
			detail.theme_type_variation = ComponentThemeScript.SRPG_CAPTION
			detail.add_theme_color_override("font_color", Color("f1a48b"))
			detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		detail.tooltip_text = slot.tooltip_text
		detail.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(detail)


func _update_center(attacker: Dictionary, defender: Dictionary, left_color: Color, right_color: Color) -> void:
	_center.get_node("%ForecastSkillName").text = "技能  %s" % model.get("skill_title", "普通攻击")
	_center.get_node("%ForecastWeapon").text = "武器  %s" % attacker.get("weapon", "—")
	_center.get_node("%LeftCrit").text = "必杀 %s%%" % attacker.get("crit", "—")
	_center.get_node("%RightCrit").text = "必杀 %s%%" % defender.get("crit", "—")
	_center.get_node("%Advantage").text = str(model.get("advantage_text", "战斗预测"))
	_center.get_node("%LeftHit").text = "命中 %s%%" % attacker.get("hit", "—")
	_center.get_node("%RightHit").text = "命中 %s%%" % defender.get("hit", "—")
	_center.get_node("%Damage").text = "伤害 %s" % attacker.get("damage", "—")
	var left_gauge: SrpgForecastGauge = _center.get_node("%ForecastHpLeft")
	var right_gauge: SrpgForecastGauge = _center.get_node("%ForecastHpRight")
	var left_hp = attacker.get("remaining_hp", attacker.get("hp", 0))
	var right_hp = defender.get("remaining_hp", defender.get("hp", 0))
	left_gauge.set_values(float(attacker.get("hp", 0)), float(left_hp), float(attacker.get("max_hp", 1)), "left", left_color, reduce_motion)
	right_gauge.set_values(float(defender.get("hp", 0)), float(right_hp), float(defender.get("max_hp", 1)), "right", right_color, reduce_motion)
	_center.get_node("%Remaining").text = "%s  ↔  %s" % [left_hp, right_hp]
	_center.get_node("%Counter").text = str(model.get("counter_text", "反击数据由战斗系统提供"))


func _exit_tree() -> void:
	if _enter_tween != null:
		_enter_tween.kill()
		_enter_tween = null


func _play_enter() -> void:
	if _enter_tween != null and _enter_tween.is_valid():
		_enter_tween.kill()
	if reduce_motion:
		_content.modulate.a = 1.0
		return
	_content.modulate.a = 0.0
	_enter_tween = create_tween()
	_enter_tween.tween_property(_content, "modulate:a", 1.0, ComponentThemeScript.SRPG_TRANSITION_SECONDS)
