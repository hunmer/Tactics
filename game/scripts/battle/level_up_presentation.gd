## battle/level_up_presentation.gd — 场内升级薄演出（升级弹窗）
##
## 纯表现层：只消费调用方传入的 unit 与 levels（BattleActionResolver.gain_exp
## 顶层的 [{level:int, gains:{statKey:{from,to}}}] 列表），展示单位名 / 等级跨度 /
## 中文九属性最终值与累计增量；绝不重算经验、不改写结算结果或 RNG。
## 音效不直连 Sfx：发出 sound_requested(&"ui_levelup")，由宿主（battle.gd
## _on_presentation_sound → BattleSfx.on_presentation_sound）走真实素材链播放。
##
## 生命周期：play() 为协程，直到弹窗收尾才返回（调用方 await 即得"演出结束"）。
## 收尾路径任意一条即结束且只发一次 finished 信号（幂等）：
##   - Space / Enter / KpEnter / Escape / 左键（_input，与 ResultPresentation 同款）
##   - "继续" 按钮
##   - AUTO_CLOSE_DURATION 超时兜底（防卡回合状态机）
##   - options.skip（敌方/托管跳过演出）：只发音效不弹窗，立即返回
##   - cancel()：宿主退出（_exit_tree）时的静默清理
## 空 levels 不展示（play 立即返回，不发信号）。
##
## 公开 API（battle.gd 装配层调用）：
##   play(unit, levels, options) -> void   # 协程；options 同 turn_director
##                                          # get_action_anim_options 的 {skip:bool}
##   skip() / cancel() / is_playing() -> bool
##   signal finished(skipped: bool)        # 每次实际展示的弹窗恰好一次
##   signal sound_requested(cue: StringName)
## 静态纯函数（契约测试直测文本）：stat_label / level_range_text / gain_lines。
class_name BattleLevelUpPresentation
extends Control

const CharacterNames := preload("res://scripts/story/character_names.gd")

const COIN_DROP := preload("res://assets/ui/coins/coin-drop.png")
const COIN_COLLECT := preload("res://assets/ui/coins/coin-collect.png")
const COLLECT_START := 40  # 落地后立即衔接，跳过原素材末尾的消失段。
const GATHER_FRAMES := 12
# 掉落图集第 40～51 帧中，中央金币两侧各两组金币的横向像素范围。
const COIN_SPANS := [Vector2i(14, 45), Vector2i(46, 66), Vector2i(88, 109), Vector2i(112, 146)]
const COLLECT_FRAMES := 66  # 后九帧全透明。
const COIN_FPS := 30.0
# battle_coin_reward 的连响与收尾提示，按收集动画的相对帧计。
const COUNT_START := 15
const COUNT_END := 49

signal finished(skipped: bool)
signal sound_requested(cue: StringName)
signal voice_requested(unit: Dictionary)
## 内部收尾信号：play 协程挂起点；带 skipped 语义（超时=自然收尾 false）。
signal _session_closed(skipped: bool)

## 超时兜底：任何路径下弹窗至多停留此时长，保证回合状态机不被卡死。
const AUTO_CLOSE_DURATION := 2.5

## 属性键 → 中文短名（与 scripts/scenes/campaign_format.gd STAT_LABELS 同源一致）。
const STAT_LABELS := {
	&"hp": "HP", &"mp": "MP", &"str": "力", &"mag": "魔", &"skl": "技",
	&"spd": "速", &"luk": "运", &"def": "防", &"res": "魔防",
}
## 成长行固定展示顺序（九键；未知键按插入序追加，键名原样显示）。
const _STAT_ORDER: Array[StringName] = [
	&"hp", &"mp", &"str", &"mag", &"skl", &"spd", &"luk", &"def", &"res",
]

const ComponentThemeScript = preload("res://ui/theme/component_theme.gd")

const BattleAdapter := preload("res://scripts/battle/srpg_battle_adapter.gd")
const Assets := preload("res://ui/srpg/srpg_assets.gd")
const _TITLE_FONT_SIZE: int = ComponentThemeScript.FONT_BODY + ComponentThemeScript.SPACE_XS / 2

var _phase_label: Label
var _generation := 0
var _active := false
var _dialogue: Control = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func is_playing() -> bool:
	return _active


## 升级弹窗协程：levels 为 resolver.gain_exp 顶层 levels 列表。
## options.skip=true（敌方/托管跳过演出）时只发音效、不弹窗、立即返回。
func play(unit: Dictionary, levels: Array, options: Dictionary = {}) -> void:
	if _active:
		skip()  # 串场防御：先收尾上一场，保证 finished/协程各自恰一次
	_generation += 1
	var gen := _generation
	if levels.is_empty():
		return
	sound_requested.emit(&"ui_levelup")
	if bool(options.get(&"skip", false)) or not is_inside_tree():
		return
	_show(unit, levels)
	voice_requested.emit(unit)
	var closed_info: Array = []
	var handler := func(did_skip: bool) -> void:
		if closed_info.is_empty():
			closed_info.append(did_skip)
	_session_closed.connect(handler)
	# 超时兜底：无论输入路径如何，AUTO_CLOSE_DURATION 后强制自然收尾。
	var timer := get_tree().create_timer(AUTO_CLOSE_DURATION)
	timer.timeout.connect(func() -> void:
		if _generation == gen:
			_finish(false))
	while closed_info.is_empty() and _generation == gen:
		await _session_closed
	_session_closed.disconnect(handler)


func skip() -> void:
	_finish(true)


## 宿主退出（battle.gd _exit_tree）静默清理：作废在途时间轴并收尾一次。
func cancel() -> void:
	_generation += 1
	_finish(true)


func _finish(skipped: bool) -> void:
	if not _active:
		return  # 幂等：skip/超时/按钮多路径只收尾一次
	_active = false
	if _dialogue != null and is_instance_valid(_dialogue):
		_dialogue.visible = false
	finished.emit(skipped)
	_session_closed.emit(skipped)


## 与 ResultPresentation 同款跳过输入：演出期 Space/Enter/KpEnter/Esc/左键。
## set_input_as_handled 阻断事件继续传给宿主输入路由。
func _input(event: InputEvent) -> void:
	if not is_playing():
		return
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel") or event.is_action_pressed("tactics_pan"):
		get_viewport().set_input_as_handled()
		skip()
	elif event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
			get_viewport().set_input_as_handled()
			skip()


func _ensure_widgets() -> void:
	if is_instance_valid(_dialogue):
		return
	_dialogue = preload("res://ui/layouts/level_up.tscn").instantiate()
	_dialogue.theme = ComponentThemeScript.create()
	_dialogue.get_node("%ContinueButton").pressed.connect(skip)
	_dialogue.hide()
	add_child(_dialogue)


func _show(unit: Dictionary, levels: Array) -> void:
	_ensure_widgets()
	bind_layout(_dialogue, unit, levels)
	_dialogue.visible = true
	_active = true


## 战斗与画廊共用。连升只占一张卡，未增长项保留单位基础值。
static func bind_layout(layout: Control, unit: Dictionary, levels: Array) -> void:
	var display_name := CharacterNames.display(String(unit.get(&"name", unit.get(&"id", "未知单位"))))
	layout.get_node("%LevelTitle").text = display_name
	layout.get_node("%UnitName").text = display_name
	layout.get_node("%ClassName").text = BattleAdapter.class_name_of(unit)
	layout.get_node("%ClassIcon").texture = ProfessionVisual.profession_icon(unit.get("classId", &""))
	layout.get_node("%LevelRange").text = level_range_text(levels)
	layout.get_node("%LevelUpBadge").level = int(levels.back().level)
	var portrait := BattleAdapter.portrait_for(unit, true)
	layout.get_node("%LevelPortrait").texture = Assets.portrait(portrait.portrait, true)
	var stats: Dictionary = unit.get("stats", {}).duplicate()
	var deltas := {}
	var keys := _STAT_ORDER.duplicate()
	for entry in levels:
		var gains: Dictionary = entry.get("gains", {})
		for key in gains:
			if not keys.has(key):
				keys.append(key)
			var change: Dictionary = gains[key]
			stats[key] = int(change.to)
			deltas[key] = int(deltas.get(key, 0)) + int(change.to) - int(change.from)
	layout.get_node("%GainsText").text = "没有属性成长" if deltas.is_empty() else "我又变强了！"
	var columns := [layout.get_node("%StatsLeft"), layout.get_node("%StatsRight")]
	for column in columns:
		for child in column.get_children():
			column.remove_child(child)
			child.queue_free()
	for i in keys.size():
		var key: StringName = keys[i]
		var row := layout.get_node("%StatTemplate").duplicate() as Control
		row.unique_name_in_owner = false
		row.name = key
		row.get_node("Cells/Caption").text = stat_label(key)
		row.get_node("Cells/Value").text = str(stats.get(key, "—"))
		var delta := int(deltas.get(key, 0))
		row.get_node("Cells/Delta").text = "+%d ↑" % delta if delta > 0 else ""
		columns[0 if i * 2 < keys.size() else 1].add_child(row)
		row.show()
	layout.get_node("%GainsScroll").scroll_vertical = 0


# ---------- 静态纯函数（文本组装，契约测试直测） ----------

## 属性键 → 中文短名；未知键原样返回键名字符串。
static func stat_label(stat) -> String:
	var key := String(stat)
	return String(STAT_LABELS.get(key, key))


## 等级跨度行：levels 为空返回空串；多级连升合成 "Lv.a → Lv.b"。
## 起始等级 = 首条 level - 1（resolver 连续升级每条严格 +1），下限 1。
static func level_range_text(levels: Array) -> String:
	if levels.is_empty():
		return ""
	var first := int((levels[0] as Dictionary).get(&"level", 1))
	var last := int((levels[levels.size() - 1] as Dictionary).get(&"level", first))
	var from := maxi(1, first - 1)
	return "Lv.%d → Lv.%d" % [from, last]


## 成长文本行：每条 level 一段；单级直列 "力 4 → 5"，多级加 "▶ Lv.n" 段头；
## 零成长条目显示"没有属性成长"。九键固定序，未知键按插入序追加。
static func gain_lines(levels: Array) -> Array[String]:
	var lines: Array[String] = []
	var multi := levels.size() > 1
	for entry_value in levels:
		var entry := entry_value as Dictionary
		if entry == null:
			continue
		if multi:
			lines.append("▶ Lv.%d" % int(entry.get(&"level", 0)))
		var gains: Dictionary = entry.get(&"gains", {})
		var stat_lines: Array[String] = []
		for stat in _STAT_ORDER:
			if gains.has(stat):
				var change: Dictionary = gains[stat]
				stat_lines.append("%s %d → %d" % [
					stat_label(stat),
					int(change.get(&"from", 0)), int(change.get(&"to", 0))])
		for key in gains.keys():
			if not _STAT_ORDER.has(key):
				var change: Dictionary = gains[key]
				stat_lines.append("%s %d → %d" % [
					stat_label(key),
					int(change.get(&"from", 0)), int(change.get(&"to", 0))])
		if stat_lines.is_empty():
			lines.append("没有属性成长")
		else:
			lines.append_array(stat_lines)
	return lines


## 非阻塞回合提示。快速切换相位时立即撤下上一条。
func show_phase(player: bool, turn_number: int) -> void:
	if is_instance_valid(_phase_label):
		_phase_label.hide()
		_phase_label.queue_free()
	var tint := Color("164f73") if player else Color("8a3039")
	_phase_label = _strip("PhaseBanner", tint, 0.34, 72)
	_phase_label.text = "第 %d 轮    ·    %s回合开始" % [turn_number, "我方" if player else "敌方"]
	_phase_label.add_theme_font_size_override("font_size", 26)
	var tween := _phase_label.create_tween()
	tween.tween_property(_phase_label, "modulate:a", 1.0, 0.14).from(0.0)
	tween.tween_interval(0.72)
	tween.tween_property(_phase_label, "modulate:a", 0.0, 0.24)
	tween.tween_callback(_phase_label.queue_free)


func _strip(node_name: String, tint: Color, center_y: float, height: float) -> Label:
	var strip := Label.new()
	strip.name = node_name
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	strip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	strip.add_theme_color_override("font_color", Color.WHITE)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(tint, 0.92)
	style.border_color = tint.lightened(0.48)
	style.border_width_top = 2
	style.border_width_bottom = 2
	strip.add_theme_stylebox_override("normal", style)
	add_child(strip)
	strip.anchor_right = 1.0
	strip.anchor_top = center_y
	strip.anchor_bottom = center_y
	strip.offset_left = 0
	strip.offset_right = 0
	strip.offset_top = -height / 2
	strip.offset_bottom = height / 2
	return strip


## 独立于奖励栏播放，镜头移动时仍跟随阵亡格。两张图集均为 8 列，末行有空格。
func play_coin_drop(screen_position: Callable, gold: int) -> void:
	var fx := Sprite2D.new()
	fx.name = "CoinDrop"
	fx.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	fx.centered = false
	fx.texture = COIN_DROP
	fx.hframes = 8
	fx.vframes = 12
	fx.offset = Vector2(-80, -78)
	fx.position = screen_position.call()
	add_child(fx)

	# 收集图集的第 3～64 帧自带示例数字，覆盖为这名敌人的真实掉落。
	var count := Label.new()
	count.name = "CoinAmount"
	count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	count.text = "×0"
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count.position = Vector2(68, -88)
	count.size = Vector2(46, 22)
	var backing := StyleBoxFlat.new()
	backing.bg_color = Color("211d31")
	backing.set_corner_radius_all(3)
	count.add_theme_stylebox_override("normal", backing)
	count.hide()
	fx.add_child(count)

	# 落地后的四组侧边金币继续用原图集闪烁，中央金币接入收集光效。
	var sides: Array[Sprite2D] = []
	for _span in COIN_SPANS:
		var group := Sprite2D.new()
		group.texture = COIN_DROP
		group.region_enabled = true
		group.show_behind_parent = true
		group.hide()
		fx.add_child(group)
		sides.append(group)

	var tween := fx.create_tween()
	var total := COLLECT_START + COLLECT_FRAMES
	tween.tween_method(func(t: float) -> void:
		fx.position = screen_position.call()
		var frame := mini(int(t), total - 1)
		if frame < COLLECT_START:
			fx.frame = frame
			return
		if fx.texture != COIN_COLLECT:
			fx.texture = COIN_COLLECT
			fx.vframes = 10
			fx.offset = Vector2(-60, -102)
		fx.frame = frame - COLLECT_START
		count.visible = fx.frame >= 3 and fx.frame <= 64
		if count.visible:
			var progress := clampf(inverse_lerp(COUNT_START, COUNT_END, t - COLLECT_START), 0.0, 1.0)
			count.text = "×%d" % floori(gold * progress)
		if fx.frame < GATHER_FRAMES:
			_gather_coins(sides, frame, (t - COLLECT_START) / GATHER_FRAMES)
		elif not sides.is_empty():
			for group in sides:
				group.queue_free()
			sides.clear()
	, 0.0, float(total), total / COIN_FPS)
	tween.tween_callback(fx.queue_free)


func _gather_coins(sides: Array[Sprite2D], frame: int, progress: float) -> void:
	var tile := Vector2(frame % 8, floori(frame / 8.0)) * Vector2(160, 88)
	for i in sides.size():
		var span: Vector2i = COIN_SPANS[i]
		var group := sides[i]
		group.region_rect = Rect2(tile + Vector2(span.x, 64), Vector2(span.y - span.x, 24))
		var start := Vector2((span.x + span.y) * 0.5 - 80, -2)
		group.position = start.lerp(Vector2(0, -16), progress * progress)
		group.position.y -= sin(progress * PI) * 9.0
		group.show()


## 单次交战合并展示，跨级时先填满旧等级再从零推进。
func show_rewards(unit: Dictionary, info: Dictionary, gold: int, items: Dictionary = {}) -> void:
	var amount := int(info.get("amount", 0))
	if amount <= 0 and gold <= 0:
		return
	var height := 76 if items.is_empty() else 122
	var strip := _strip("CombatRewards", Color("14273c"), 0.72, height)
	strip.add_theme_font_size_override("font_size", _TITLE_FONT_SIZE)
	if gold > 0:
		sound_requested.emit(&"battle_coin_reward")
		var coins := Label.new()
		coins.name = "GoldReward"
		coins.text = "金币 +%d" % gold
		coins.add_theme_color_override("font_color", Color("ffda76"))
		coins.mouse_filter = Control.MOUSE_FILTER_IGNORE
		strip.add_child(coins)
		coins.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		coins.position.y = 5 if amount > 0 else height * 0.5 - 14
	if not items.is_empty():
		var lines := PackedStringArray()
		for id in items:
			var item := ItemData.get_item(id)
			lines.append("%s · %s ×%d" % ["装备" if item.type == &"equip" else "道具", item.name, items[id]])
		var loot := Label.new()
		loot.name = "ItemRewards"
		loot.text = "    ".join(lines)
		loot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		loot.add_theme_color_override("font_color", Color("a2e4ff"))
		strip.add_child(loot)
		loot.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		loot.position.y -= 6
	var tween := strip.create_tween()
	tween.tween_property(strip, "modulate:a", 1.0, 0.1).from(0.0)
	if amount > 0:
		var bar := ProgressBar.new()
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.show_percentage = false
		bar.anchor_left = 0.32
		bar.anchor_right = 0.68
		bar.offset_top = height * 0.5 + 17
		bar.offset_bottom = bar.offset_top + 8
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color("74e9ca")
		bar.add_theme_stylebox_override("fill", fill)
		strip.add_child(bar)
		var start_level := int(unit.level) - (info.levels as Array).size()
		var start_exp := int(unit.exp) - amount
		for lv in range(start_level, int(unit.level)):
			start_exp += WeaponData.exp_to_next(lv)
		for lv in range(start_level, int(unit.level) + 1):
			var cap := WeaponData.exp_to_next(lv)
			var target := int(unit.exp) if lv == int(unit.level) else cap
			var line := "%s   Lv.%d     经验 +%d     %d / %d" % [
				CharacterNames.display(unit.name), lv, amount, target, cap]
			tween.tween_property(strip, "text", line.strip_edges(), 0.0)
			tween.tween_property(bar, "max_value", float(cap), 0.0)
			if target > start_exp:
				tween.tween_callback(func(): sound_requested.emit(&"ui_exp_gain"))
			tween.tween_property(bar, "value", float(target), 0.38).from(float(start_exp))
			start_exp = 0
	tween.tween_interval(1.1 if not items.is_empty() else (0.48 if amount > 0 else 0.8))
	tween.tween_property(strip, "modulate:a", 0.0, 0.15)
	await tween.finished
	strip.queue_free()
