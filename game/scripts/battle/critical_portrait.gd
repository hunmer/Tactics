## 暴击立绘独立于常规 HUD，技能观赏模式中也能从出手侧滑入。
extends Control

@onready var _card: Control = $Card
@onready var _bust: TextureRect = $Card/Fit/Bust
var _motion: Tween
var _right := false
var _bottom := 1.0


func play(unit: Dictionary, cinematic: bool, speed: float) -> void:
	reset()
	var path: String = SrpgBattleAdapter.portrait_for(unit, true).portrait
	_bust.texture = SrpgAssets.portrait(path, true)
	if _bust.texture == null:
		return
	_right = ImmersiveStageLayout.side_of(unit) == ImmersiveStageLayout.SIDE_ENEMY
	_bottom = 0.84 if cinematic else 1.0
	$Card/Fit.ratio = _bust.texture.get_width() / float(_bust.texture.get_height())
	_bust.flip_h = SrpgAssets.should_flip(path, "right" if _right else "left")
	$Card/Backing.scale.x = -1.0 if _right else 1.0
	$Card/Backing.position.x = _card.size.x if _right else 0.0
	$Card/Backing/Tint.color = Color("cd362e") if _right else Color("176ebd")
	_place(0.0)
	show()
	_motion = create_tween().set_speed_scale(speed)
	_motion.tween_method(_place, 0.0, 1.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


# 等待实际命中再退场，长距离接敌或箭矢飞行不会提前耗尽展示时间。
func finish(speed: float) -> void:
	if not visible:
		return
	_motion.kill()
	_place(1.0)
	_motion = create_tween().set_speed_scale(speed)
	_motion.tween_interval(0.48)
	_motion.tween_method(_place, 1.0, 0.0, 0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_motion.tween_callback(hide)


func _place(progress: float) -> void:
	var factor := minf(size.x * 0.35 / _card.size.x, size.y * 0.68 / _card.size.y)
	_card.scale = Vector2.ONE * factor
	var extent := _card.size * factor
	# 放大后允许外侧肩甲出框，内侧给原地拉弓的角色留出位置。
	var reveal := minf(extent.x, size.x * 0.275) * progress
	_card.position.x = size.x - reveal if _right else reveal - extent.x
	_card.position.y = size.y * _bottom - extent.y + 24.0 * factor * (1.0 - progress)
	_card.modulate.a = progress


func reset() -> void:
	if _motion != null:
		_motion.kill()
	hide()
	_bust.texture = null
