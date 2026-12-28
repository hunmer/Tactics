## game_sfx.gd — 全局音效管理（autoload: Sfx）
## 统一播放 assets/audio/sfx 身份的素材：UI 点击/Hover、战棋战斗、回合切换、
## 胜负、升级、地形脚步声（实体经 seed_content_resolver 解析：种子域优先、
## 保留域回退导入管线）。按钮声通过 SceneTree.node_added 自动挂接，
## 各场景无需逐个 connect。金币声独立播放，其余走固定播放器池，无每帧分配。

extends Node

const Resolver := preload("res://scripts/studio/seed_content_resolver.gd")
const SFX_ROOT := "res://assets/audio/sfx"
const POOL_SIZE := 10
const UI_ATTACH_META := &"_sfx_ui_attached"

## cue -> [相对路径, 音量dB, 音高随机半音, 可选起播秒数, 可选基础音高]
const CUES := {
	&"emote_alert": ["tactics/sfx_emote_alert.wav", -12.0, 0.0],
	&"emote_anger": ["tactics/sfx_emote_anger.wav", -13.0, 0.0],
	&"emote_silence": ["tactics/sfx_emote_silence.wav", -6.0, 0.0],
	&"emote_question": ["tactics/sfx_emote_question.wav", -15.0, 0.0],
	&"ui_grid": ["tactics/sfx_grid.wav", -15.0, 0.25],
	&"ui_route": ["tactics/sfx_route.wav", -17.0, 0.0],
	&"zero": ["tactics/sfx_zero.wav", -11.0, 0.3],
	&"shield": ["tactics/sfx_shield.wav", -9.0, 0.25],
	&"door": ["tactics/sfx_door.wav", -6.0, 0.25],
	&"spotlight": ["tactics/sfx_spotlight.wav", -9.0, 0.0],
	&"immersive_push": ["tactics/sfx_immersive_push.wav", -9.0, 0.0],
	&"step_wood": ["tactics/sfx_wood.wav", -10.0, 1.25],
	&"step_stone": ["tactics/sfx_stone.wav", -8.0, 1.25],
	&"ui_page": ["tactics/sfx_page.wav", -10.0, 0.25],
	&"ui_text": ["tactics/sfx_text.wav", -24.0, 0.5],
	&"ui_quest": ["tactics/sfx_quest.wav", -13.0, 0.0],
	&"ui_coin_gain": ["tactics/shop_coin_gain.wav", -1.0, 0.0],
	&"ui_coin": ["tactics/shop_coin_pay.wav", -1.0, 0.0],
	&"ui_chest": ["tactics/sfx_chest.wav", -10.0, 0.0],
	&"ui_rare": ["tactics/sfx_rare.wav", -8.0, 0.0],
	&"ui_forge": ["tactics/sfx_forge.wav", -6.0, 0.35],
	&"ui_bond": ["tactics/sfx_bond.wav", -11.0, 0.0],
	&"ui_join": ["tactics/sfx_join.wav", -10.0, 0.0],
	&"ui_star_unlock": ["ui/sfx_ui_star_unlock.wav", -2.0, 0.0],
	&"ui_confirm": ["ui/sfx_ui_confirm.mp3", -8.0, 0.4],
	&"ui_hover": ["ui/sfx_ui_cursor.mp3", -17.0, 0.3],
	# 跳过光标素材约 0.18 秒的前导静音，低音表示按下。
	&"ui_focus": ["ui/sfx_ui_cursor.mp3", 2.0, 0.3, 0.17, 1.1],
	&"ui_press": ["ui/sfx_ui_cursor.mp3", 5.0, 0.3, 0.17, 0.72],
	&"ui_cancel": ["ui/sfx_ui_cancel.mp3", -10.0, 0.3],
	&"ui_select": ["ui/sfx_ui_select.mp3", -12.0, 0.3],
	&"ui_error": ["ui/sfx_ui_error.mp3", -8.0, 0.0],
	&"ui_menu_open": ["ui/sfx_ui_menu_open.mp3", -10.0, 0.3],
	&"ui_menu_close": ["ui/sfx_ui_menu_close.mp3", -10.0, 0.3],
	&"ui_equip": ["ui/sfx_ui_equip.wav", -8.0, 0.3],
	&"ui_exp_gain": ["ui/sfx_ui_exp_gain.wav", -4.0, 0.0],
	&"ui_levelup": ["ui/sfx_ui_levelup.wav", -6.0, 0.0],
	&"ui_turn_end": ["ui/sfx_ui_turn_end.mp3", -8.0, 0.0],
	&"turn_player": ["system/sfx_turn_start_player.mp3", -8.0, 0.0],
	&"turn_enemy": ["system/sfx_turn_start_enemy.mp3", -8.0, 0.0],
	&"victory": ["tactics/sfx_battle_victory.wav", -4.0, 0.0],
	&"chapter_end": ["system/sfx_victory.wav", -4.0, 0.0],
	&"battle_coin_reward": ["tactics/sfx_battle_coin_reward.wav", -7.0, 0.0],
	&"death_scatter": ["tactics/sfx_battle_scatter.wav", -7.0, 0.0],
	&"defeat": ["system/sfx_defeat.mp3", -6.0, 0.0],
	&"promote": ["tactics/sfx_promote.wav", -6.0, 0.0],
	&"save": ["tactics/sfx_save.wav", -10.0, 0.0],
	&"low_hp": ["system/sfx_low_hp_alarm.mp3", -10.0, 0.0],
	&"swing_sword": ["combat/sfx_sword_swing.wav", -8.0, 0.6],
	&"swing_axe": ["combat/sfx_axe_swing.mp3", -8.0, 0.6],
	&"swing_lance": ["combat/sfx_lance_swing.mp3", -8.0, 0.6],
	&"bow_draw": ["combat/sfx_bow_draw.mp3", -14.0, 0.4],
	&"bow_release": ["combat/sfx_bow_release.mp3", -8.0, 0.4],
	&"counter": ["combat/sfx_counter.mp3", -8.0, 0.3],
	&"crit": ["combat/sfx_crit.wav", -4.0, 0.0],
	&"heal": ["combat/sfx_heal.mp3", -8.0, 0.3],
	&"hit_blade": ["combat/sfx_hit_blade.mp3", -6.0, 0.5],
	&"hit_blunt": ["combat/sfx_hit_blunt.mp3", -6.0, 0.5],
	&"hit_pierce": ["combat/sfx_hit_pierce.mp3", -6.0, 0.5],
	&"skill_fire": ["combat/sfx_skill_fire.mp3", -7.0, 0.3],
	&"skill_water": ["combat/sfx_skill_water.mp3", -7.0, 0.3],
	&"skill_wind": ["combat/sfx_skill_wind.wav", -7.0, 0.3],
	&"skill_earth": ["combat/sfx_skill_earth.mp3", -7.0, 0.3],
	&"skill_light": ["combat/sfx_skill_light.wav", -7.0, 0.3],
	&"skill_dark": ["combat/sfx_skill_dark.mp3", -7.0, 0.3],
	&"miss": ["combat/sfx_miss.mp3", -10.0, 0.4],
	&"unit_damaged": ["combat/sfx_unit_damaged.mp3", -8.0, 0.5],
	&"unit_death": ["combat/sfx_unit_death.mp3", -7.0, 0.2],
	&"step_plain": ["terrain/sfx_step_plain.mp3", -15.0, 1.5],
	&"step_forest": ["terrain/sfx_step_forest.mp3", -15.0, 1.5],
	&"step_snow": ["terrain/sfx_step_snow.mp3", -15.0, 1.5],
	&"step_water": ["terrain/sfx_step_water.mp3", -15.0, 1.5],
	&"step_mountain": ["terrain/sfx_step_mountain.mp3", -15.0, 1.5],
	&"step_fort": ["terrain/sfx_step_fort.mp3", -15.0, 1.5],
}

var _coin_player := AudioStreamPlayer.new()
var _pool: Array[AudioStreamPlayer] = []
var _streams := {}
var _pool_cursor := 0
var _last_play_at := {}  # cue -> 时间戳（节流用）
var _low_hp_cooldown_until := 0.0
var ambience := preload("res://scripts/audio/map_ambience.gd").new()
var _pitch_rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(ambience)
	_coin_player.bus = &"Effects"
	add_child(_coin_player)
	get_node("/root/CampaignSession").feedback_requested.connect(play)
	for index in POOL_SIZE:
		var player := AudioStreamPlayer.new()
		player.name = "SfxPlayer%d" % index
		add_child(player)
		_pool.append(player)
	# 全局 UI 按钮声：任何 BaseButton 入树即挂接，无需各场景手动 connect。
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	if get_tree() != null:
		get_tree().node_added.disconnect(_on_node_added)


## 播放一个 cue；素材缺失或被节流时返回 false（调用方可回退）。
func play(cue: StringName, throttle_seconds: float = 0.0, pitch_scale := 1.0) -> bool:
	# 注意不能写成 `var entry: Array =`：CUES.get 未命中返回 Nil，类型化赋值会先报
	# SCRIPT ERROR 再中断函数，下面的 null 检查就成了死代码（未映射 cue 的回退路径必踩）。
	var entry = CUES.get(cue)
	if entry == null:
		return false
	var stream: AudioStream = _get_stream(String(entry[0]))
	if stream == null:
		return false
	var now := Time.get_ticks_msec() / 1000.0
	if throttle_seconds > 0.0 and _last_play_at.has(cue) \
			and now - float(_last_play_at[cue]) < throttle_seconds:
		return false
	_last_play_at[cue] = now
	var player := _coin_player
	if cue not in [&"ui_coin", &"ui_coin_gain"]:
		player = _pool[_pool_cursor]
		_pool_cursor = (_pool_cursor + 1) % _pool.size()
		player.bus = &"System" if String(cue).begins_with("ui_") or cue == &"save" else &"Effects"
	player.stream = stream
	player.volume_db = float(entry[1])
	var pitch := float(entry[4]) if entry.size() > 4 else 1.0
	player.pitch_scale = pitch * pitch_scale * pow(2.0, _pitch_rng.randf_range(-float(entry[2]), float(entry[2])) / 12.0)
	player.play(float(entry[3]) if entry.size() > 3 else 0.0)
	return true


func play_route(steps: int) -> bool:
	# 每格升一个半音，长路线限定在一个八度内。
	return play(&"ui_route", 0.0, pow(2.0, clampi(steps - 1, 0, 12) / 12.0))


## 室内多数格的逻辑地形为 plain，按覆盖素材后缀区分木板和石砖。
func play_map_step(terrain_type: StringName, chapter: Dictionary, cell: Vector2i) -> bool:
	if chapter.get("indoor", false) and terrain_type != &"water":
		var tile: Dictionary = chapter.get("tile_overrides", {}).get("%d,%d" % [cell.x, cell.y], {})
		var material := String(tile.get("asset_id", "")).rsplit("_", true, 1)[-1]
		var stone := material in ["islab", "imarble", "blackstone", "flag", "stair", "stone", "brick"]
		if material.is_empty():
			stone = terrain_type in [&"fort", &"rocky", &"wall"]
		return play(&"step_stone" if stone else &"step_wood", 0.08)
	return play_step(terrain_type)


func play_step(terrain_type: StringName) -> bool:
	var cue := StringName("step_" + String(_step_category(String(terrain_type))))
	return play(cue, 0.08)


## 世界模式脚步：按 CellContext 的水域/生物群系/地貌推断（接受 Dictionary 或 CellContext）。
func play_world_step(context) -> bool:
	var is_water := false
	var biome := ""
	var landform := ""
	if context is Dictionary:
		is_water = bool(context.get("is_water", false)) or int(context.get("water_depth", 0)) > 0
		biome = String(context.get("biome_id", ""))
		landform = String(context.get("landform_id", ""))
	elif context != null:
		is_water = bool(context.is_water) or int(context.water_depth) > 0
		biome = String(context.biome_id)
		landform = String(context.landform_id)
	if is_water:
		return play(&"step_water", 0.08)
	if biome.contains("snow") or biome.contains("frost"):
		return play(&"step_snow", 0.08)
	if landform.contains("forest") or biome.contains("forest"):
		return play(&"step_forest", 0.08)
	if landform.contains("mountain") or landform.contains("rock") or biome.contains("rock"):
		return play(&"step_mountain", 0.08)
	return play(&"step_plain", 0.08)


## 低血量警报（带冷却），供战棋受伤后调用。
func play_low_hp() -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	if now < _low_hp_cooldown_until:
		return false
	_low_hp_cooldown_until = now + 6.0
	return play(&"low_hp")


func _step_category(terrain_type: String) -> String:
	match terrain_type:
		"forest":
			return "forest"
		"snow":
			return "snow"
		"water":
			return "water"
		"mountain", "rocky":
			return "mountain"
		"fort", "village", "wall":
			return "fort"
		_:
			return "plain"


func _get_stream(relative_path: String) -> AudioStream:
	if _streams.has(relative_path):
		return _streams[relative_path]
	var full_path := SFX_ROOT + "/" + relative_path
	var stream := Resolver.load_audio(full_path)
	if stream == null:
		push_warning("[Sfx] 素材缺失: " + full_path)
	_streams[relative_path] = stream
	return stream


func _on_node_added(node: Node) -> void:
	if not (node is BaseButton):
		return
	var button := node as BaseButton
	if button.has_meta(UI_ATTACH_META):
		return
	button.set_meta(UI_ATTACH_META, true)
	button.pressed.connect(func() -> void:
		if not button.disabled:
			play(&"ui_confirm"))
	if button.is_in_group(&"ui_focus_feedback"):
		# 鼠标进入也会触发聚焦。按列表记住上一次选项，首次自动聚焦和重复聚焦静音。
		button.focus_entered.connect(func() -> void:
			var list := button.get_parent()
			var previous: int = list.get_meta(&"_sfx_last_focus", 0)
			list.set_meta(&"_sfx_last_focus", button.get_instance_id())
			if previous != 0 and previous != button.get_instance_id():
				play(&"ui_focus"))
	else:
		button.mouse_entered.connect(func() -> void:
			if not button.disabled and button.is_visible_in_tree():
				play(&"ui_focus" if button.is_in_group(&"ui_press_feedback") else &"ui_hover", 0.05))
	button.button_down.connect(func() -> void:
		if button.is_in_group(&"ui_press_feedback") and not button.disabled and button.is_visible_in_tree():
			play(&"ui_press"))
	if button is OptionButton:
		(button as OptionButton).item_selected.connect(func(_index: int) -> void:
			play(&"ui_select"))
