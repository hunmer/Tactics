## 舞台代理是演出期间的 HP 来源，真实单位已提前结算。
extends Control

const Layout = preload("res://scripts/battle/immersive_stage_layout.gd")
const Adapter = preload("res://scripts/battle/srpg_battle_adapter.gd")
const Assets = preload("res://ui/srpg/srpg_assets.gd")

var _title_tween: Tween
var _fills: Dictionary


func _ready() -> void:
	_fills = {Layout.SIDE_ALLY: $Left/Health.get_theme_stylebox("fill"),
		Layout.SIDE_ENEMY: $Right/Health.get_theme_stylebox("fill")}
	resized.connect(_fit)
	_fit()
	reset()


func _fit() -> void:
	var factor := clampf((size.x - 52.0) / 800.0, 0.1, 1.0)
	$Left.scale = Vector2.ONE * factor
	$Right.scale = Vector2.ONE * factor
	$SkillBanner.scale = Vector2.ONE * minf(1.0, size.x / 440.0)


func reset() -> void:
	if _title_tween != null:
		_title_tween.kill()
	$SkillBanner.hide()
	hide()


func show_pair(units: Dictionary, impact: Dictionary) -> void:
	var left: Dictionary = units.get(impact.get("source_id"), {})
	var right: Dictionary = units.get(impact.get("target_id"), {})
	if Layout.side_of(left) == Layout.SIDE_ENEMY and Layout.side_of(right) == Layout.SIDE_ALLY:
		var swap := left
		left = right
		right = swap
	_card($Left, left, "left")
	_card($Right, right if left != right else {}, "right")
	show()


func _card(card: Panel, unit: Dictionary, side: String) -> void:
	card.visible = not unit.is_empty()
	if unit.is_empty():
		return
	var portrait: String = Adapter.portrait_for(unit).portrait
	var face := card.get_node("Portrait") as TextureRect
	face.texture = Assets.portrait(portrait)
	face.flip_h = Assets.should_flip(portrait, side)
	card.get_node("Name").text = unit.get("name", String(unit.id))
	var hp := int(unit.hp)
	var maximum := maxi(1, maxi(EquipmentData.capacity_hp(unit), int(unit.get("maxHp", hp))))
	var bar := card.get_node("Health") as ProgressBar
	bar.add_theme_stylebox_override("fill", _fills[Layout.side_of(unit)])
	bar.max_value = maximum
	bar.value = hp
	card.get_node("Hp").text = "HP  %d/%d" % [hp, maximum]
	card.get_node("Status").text = _status(unit)


func _status(unit: Dictionary) -> String:
	if unit.get("isDead", false):
		return "已倒下"
	var effects := PackedStringArray()
	for buff: Dictionary in unit.get("buffs", []):
		var turns := int(buff.get("turns", 0))
		if turns <= 0:
			continue
		var stat := String(buff.get("stat", ""))
		var label := String(BuffSystem.CONDITIONS.get(stat, buff.get("label", stat)))
		if not BuffSystem.CONDITIONS.has(stat):
			label += " %+d" % int(buff.get("value", 0))
		effects.append("%s · %d 回合" % [label, turns])
	return "状态正常" if effects.is_empty() else "   ".join(effects)


func announce(strike: Dictionary) -> void:
	var title := String(strike.get("_stage_label", ""))
	if strike.impacts[0].get("pincer", false):
		title = "追击"
	if title.is_empty():
		title = String(strike.get("skill_name", ""))
		var id := StringName(strike.get("skill_id", ""))
		if title.is_empty() and not id.is_empty():
			title = SkillData.skill_name(id)
	%SkillName.text = title if not title.is_empty() else "普通攻击"
	if _title_tween != null:
		_title_tween.kill()
	$SkillBanner.modulate.a = 1.0
	$SkillBanner.show()
	_title_tween = create_tween()
	_title_tween.tween_interval(0.52)
	_title_tween.tween_property($SkillBanner, "modulate:a", 0.0, 0.18)
	_title_tween.tween_callback($SkillBanner.hide)
