## 舞台代理是演出期间的 HP 来源，真实单位已提前结算。
extends Control

const CharacterNames := preload("res://scripts/story/character_names.gd")

const Layout = preload("res://scripts/battle/immersive_stage_layout.gd")
const Adapter = preload("res://scripts/battle/srpg_battle_adapter.gd")
const Assets = preload("res://ui/srpg/srpg_assets.gd")

var _title_tween: Tween
var _fills: Dictionary
var _from_right := false
var _slide := 0.0
@onready var _banner: Panel = $SkillBanner
@onready var _banner_top := _banner.position.y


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
	_banner.scale = Vector2.ONE * factor
	_banner.position.y = $Left.position.y + (_banner_top - $Left.position.y) * factor
	_slide_card(_slide)


func _slide_card(progress: float) -> void:
	_slide = progress
	var width := _banner.size.x * _banner.scale.x
	var x := lerpf(-width - 10.0, $Left.position.x, progress)
	_banner.position.x = size.x - width - x if _from_right else x


func reset() -> void:
	if _title_tween != null:
		_title_tween.kill()
	_banner.hide()
	hide()


func show_pair(units: Dictionary, impact: Dictionary) -> void:
	var left: Dictionary = units.get(impact.get("source_id"), {})
	var right: Dictionary = units.get(impact.get("target_id"), {})
	_from_right = Layout.side_of(left) == Layout.SIDE_ENEMY
	var weapon := WeaponData.unit_weapon(left)
	var weapon_id: StringName = weapon.get(&"id", WeaponData.DEFAULT_WEAPON_BY_TYPE.get(weapon.get(&"type"), &""))
	var equipment := EquipmentData.get_entry(weapon_id)
	%WeaponIcon.texture = EquipmentIcons.get_texture(equipment.icon_id) if not equipment.is_empty() else Assets.ui_texture("icon_swords.png")
	if Layout.side_of(left) == Layout.SIDE_ENEMY and Layout.side_of(right) == Layout.SIDE_ALLY:
		var swap := left
		left = right
		right = swap
	_card($Left, left, "left")
	_card($Right, right if left != right else {}, "right")


func _card(card: Panel, unit: Dictionary, side: String) -> void:
	card.visible = not unit.is_empty()
	if unit.is_empty():
		return
	var portrait: String = Adapter.portrait_for(unit).portrait
	var face := card.get_node("Portrait") as TextureRect
	var texture := Assets.portrait(portrait)
	# 竖版半身像从顶部取正方形，避免居中裁掉头顶。
	if texture != null and texture.get_height() > texture.get_width():
		var crop := AtlasTexture.new()
		crop.atlas = texture
		crop.region = Rect2(Vector2.ZERO, Vector2.ONE * texture.get_width())
		texture = crop
	face.texture = texture
	face.flip_h = Assets.should_flip(portrait, side)
	card.get_node("Name").text = CharacterNames.display(unit.get("name", String(unit.id)))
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


func announce(strike: Dictionary, animate := true) -> void:
	var title := String(strike.get("_stage_label", ""))
	if strike.impacts[0].get("pincer", false):
		title = "追击"
	if title.is_empty():
		title = String(strike.get("skill_name", ""))
		var id := StringName(strike.get("skill_id", ""))
		if title.is_empty() and not id.is_empty():
			title = SkillData.skill_name(id)
	%SkillName.text = title if not title.is_empty() else "普通攻击"
	if not animate:
		return
	if _title_tween != null:
		_title_tween.kill()
	_banner.layout_direction = Control.LAYOUT_DIRECTION_RTL if _from_right else Control.LAYOUT_DIRECTION_LTR
	$SkillBanner/Wash.flip_h = _from_right
	$SkillBanner/Wash.self_modulate = Color("c13541") if _from_right else Color("176ebd")
	%SkillName.add_theme_font_size_override("font_size", clampi(260 / maxi(1, %SkillName.text.length()), 18, 32))
	_slide_card(0.0)
	_banner.show()
	_title_tween = create_tween()
	_title_tween.tween_method(_slide_card, 0.0, 1.0, 0.10).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func is_announcing() -> bool:
	return _title_tween != null and _title_tween.is_running()


# 实际出手后再倒计时退场。
func finish_announcement() -> void:
	if not _banner.visible:
		return
	_title_tween.kill()
	_slide_card(1.0)
	_title_tween = create_tween()
	_title_tween.tween_interval(0.48)
	_title_tween.tween_method(_slide_card, 1.0, 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_title_tween.tween_callback(_banner.hide)
