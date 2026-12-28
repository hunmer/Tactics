## battle/battle_sfx.gd — 战斗音效（出手/受击 + 结算演出 cue + 程序化回退波形）
##
## 职责：
##   - 出手音：按事件动画/武器类型选拨剑/挥斧/突刺/放箭
##   - 受击/闪避/治疗/死亡/暴击/低血量警报音
##   - 结算演出 cue（胜利/失败/拾取/名牌/Boss 横幅）：优先真实素材（Sfx autoload），
##     缺失时回退程序化波形（22050Hz 固定波形，无 RNG、无外部资产依赖）
##
## 设计：从 scenes/battle.gd 抽出的 Node。自有 AudioStreamPlayer("PresentationAudio") 与
## 波形缓存 sound_cache；battle.gd 以别名变量 _presentation_audio/_presentation_sound_cache
## 引用同一实例（契约测试内省面）。grid 由 battle.gd 在 setup() 注入；不持有父场景引用。
##
## 公开 API（battle.gd 调用）：
##   setup(grid)
##   play_selection(unit)        # 角色选中时轮换两句出阵应答
##   play_strike(event)          # ActionAnim strike 相位出手音（BattleCameraKick 经回调触发）
##   play_impact(impact)         # impact 受击音（battle.gd _on_impact_presented 委托）
##   on_presentation_sound(cue)  # 结算演出 cue（battle.gd _on_presentation_sound 委托）

class_name BattleSfx
extends Node

const Resolver := preload("res://scripts/studio/seed_content_resolver.gd")
const VOICE_REGISTRY := "res://assets/audio/voice/voice_registry.json"

var _voices: Dictionary = {}
var _unit_voice_ids: Dictionary = {}
var _voice_cache: Dictionary = {}
var _next_selection: Dictionary = {}
# 同一角色可能每场只升一次，跨战斗保留轮换顺序。
static var _next_level_up: Dictionary = {}
var _action_voice: AudioStreamPlayer
var _reaction_voice: AudioStreamPlayer
var _item_reactions: Array[AudioStreamPlayer] = []
var _item_chorus: Tween
var grid: GridSystem
var audio_player: AudioStreamPlayer = null
var sound_cache: Dictionary = {}


func setup(p_grid: GridSystem) -> void:
	grid = p_grid
	audio_player = AudioStreamPlayer.new()
	audio_player.bus = &"Effects"
	audio_player.name = "PresentationAudio"
	add_child(audio_player)
	# 受击帧可能早于出手台词结束，双方分轨播放。
	_action_voice = _voice_player("ActionVoice")
	_reaction_voice = _voice_player("ReactionVoice")
	if FileAccess.file_exists(VOICE_REGISTRY):
		var registry: Variant = JSON.parse_string(FileAccess.get_file_as_string(VOICE_REGISTRY))
		if registry is Dictionary and registry.get("characters") is Dictionary:
			_voices = registry["characters"]
			_voices.merge(registry.get("units", {}))
			_unit_voice_ids = registry.get("unit_voice_ids", {})


func _voice_player(player_name: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.bus = &"Effects"
	add_child(player)
	return player


func _voice_id(unit: Dictionary) -> String:
	var asset := String(unit.get(&"assetId", ""))
	if asset.begins_with("unit_") or asset.begins_with("npc_"):
		return _unit_voice_ids.get(asset, "unit_male")
	var character := FreeCharacterSheet.character_for_unit(unit)
	var entry := FreeCharacterSheet.character_entry(character)
	return str(entry.get("voice_id", character))


func retreat_line(unit: Dictionary) -> String:
	var clip: Dictionary = _voices.get(_voice_id(unit), {}).get("voices", {}).get("death", {})
	return clip.get("line_zh", "我得先撤了……剩下的就拜托大家了。")


func play_retreat(unit: Dictionary) -> void:
	_play_voice(_reaction_voice, _voice_id(unit), "death")


func play_level_up(unit: Dictionary) -> void:
	var voice_id := _voice_id(unit)
	var slot: String = _next_level_up.get(voice_id, "level_up")
	if _play_voice(_action_voice, voice_id, slot) != null:
		_next_level_up[voice_id] = "level_up_2" if slot == "level_up" else "level_up"
	elif slot == "level_up_2":
		_play_voice(_action_voice, voice_id, "level_up")


func _play_voice(player: AudioStreamPlayer, voice_id: String, slot: String) -> AudioStreamPlayer:
	var path := str(_voices.get(voice_id, {}).get("voices", {}).get(slot, {}).get("path", ""))
	if path.is_empty():
		return null
	if not _voice_cache.has(path):
		_voice_cache[path] = Resolver.load_audio(path)
	if _voice_cache[path] != null:
		player.stream = _voice_cache[path]
		player.play()
		return player
	return null


func play_item_use(unit: Dictionary, throwable: bool) -> void:
	var id := _voice_id(unit)
	var slot := "attack" if throwable else "select"
	if not _voices.get(id, {}).get("voices", {}).has(slot):
		slot = "attack"
	_play_voice(_action_voice, id, slot)


func _stop_item_reactions() -> void:
	if _item_chorus != null:
		_item_chorus.kill()
		_item_chorus = null
	for player in _item_reactions:
		player.stop()


func play_item_damage(hp_deltas: Array) -> void:
	# 同时命中的同兵种可能共用一条录音，错开起音，避免被下一人截断或叠成同一声。
	_stop_item_reactions()
	var index := 0
	for change: Dictionary in hp_deltas:
		if change.delta >= 0:
			continue
		var target: Dictionary = change.unit
		var died: bool = change.get("died", false)
		if died and target.faction == &"player":
			continue # 我方退场对白由剧情接管。
		var id := _voice_id(target)
		var slot := "death" if died else "hurt"
		if index == 0:
			_play_voice(_reaction_voice, id, slot)
		else:
			if _item_chorus == null:
				_item_chorus = create_tween()
			if index > _item_reactions.size():
				_item_reactions.append(_voice_player("ItemReaction%d" % index))
			_item_chorus.tween_interval(0.13)
			_item_chorus.tween_callback(_play_voice.bind(_item_reactions[index - 1], id, slot))
		index += 1


func play_talk(clip: String) -> void:
	_stop_item_reactions()
	_reaction_voice.stop()
	if clip.is_empty():
		return
	_action_voice.stop()
	var path := preload("res://scripts/battle/battle_talk.gd").VOICE_DIR + clip + ".ogg"
	_reaction_voice.stream = Resolver.load_audio(path)
	if _reaction_voice.stream != null:
		_reaction_voice.play()


func play_selection(unit: Dictionary) -> void:
	var voice_id := _voice_id(unit)
	var slot: String = _next_selection.get(voice_id, "select")
	_play_voice(_action_voice, voice_id, slot)
	_next_selection[voice_id] = "select_2" if slot == "select" else "select"


## 地图演出仍在出手帧同时触发语音和武器音效。
func play_strike(event: Dictionary) -> void:
	play_strike_voice(event)
	play_weapon_sound(event)


func play_strike_voice(event: Dictionary) -> AudioStreamPlayer:
	var attacker_id := StringName(event.get(&"attacker_id", &""))
	var attacker: Dictionary = grid.units.get(attacker_id, {})
	# 地图模式一次出手包含反击；只按当前出手者判定暴击，跳过治疗和增益。
	var slot := ""
	for impact in event.get(&"impacts", []):
		if impact.get(&"source_id") != attacker_id:
			continue
		if impact.get(&"critical", false):
			slot = "critical"
			break
		if not impact.get(&"hit", false) or impact.get(&"damage", 0) > 0 or event.get(&"kind") == &"normal":
			slot = "attack"
	if slot.is_empty():
		return null
	var voice_id := _voice_id(attacker)
	if slot == "critical" and voice_id.begins_with("unit_"):
		slot = "attack"
	return _play_voice(_action_voice, voice_id, slot)


func play_weapon_sound(event: Dictionary) -> void:
	if event.get(&"weapon_audio", false):
		return
	var anim := String(event.get(&"anim", &"slash"))
	var cue := StringName()
	if anim == "projectile:arrow":
		cue = &"bow_release"
	elif anim == "slash":
		var attacker: Dictionary = grid.units.get(event.get(&"attacker_id", &""), {})
		var weapon_type := StringName(WeaponData.unit_weapon(attacker).get(&"type", &"sword"))
		match weapon_type:
			&"axe":
				cue = &"swing_axe"
			&"lance":
				cue = &"swing_lance"
			_:
				cue = &"swing_sword"
	if cue != StringName():
		Sfx.play(cue)


## 受击/闪避/治疗/死亡/暴击/低血量警报音；素材缺失时 Sfx 内部静默。
func play_impact(impact: Dictionary) -> void:
	# 图集只接管音效，角色语音仍按结算结果播放。
	var target: Dictionary = grid.units.get(StringName(impact.get(&"target_id", &"")), {})
	if impact.get(&"died", false):
		# 我方退场台词跟随地图对话，其他阵营仍在致死帧播放。
		if target.get(&"faction") != &"player":
			play_retreat(target)
	elif not impact.get(&"hit", false) and impact.get(&"healing", 0) == 0:
		_play_voice(_reaction_voice, _voice_id(target), "dodge")
	elif impact.get(&"damage", 0) > 0:
		_play_voice(_reaction_voice, _voice_id(target), "hurt")
	if impact.get(&"hit", false) and impact.get(&"damage", 0) > 0 and impact.get(&"weakness", false):
		Sfx.play(&"shield", 0.10)
	if AttackEvent.is_blocked(impact):
		Sfx.play(&"shield", 0.07)
		return
	if impact.get(&"has_pixel_audio", false):
		return
	if int(impact.get(&"healing", 0)) > 0:
		Sfx.play(&"heal")
		return
	if not bool(impact.get(&"hit", false)):
		Sfx.play(&"miss")
		return
	if bool(impact.get(&"died", false)):
		Sfx.play(&"unit_death")
		return
	if bool(impact.get(&"critical", false)):
		Sfx.play(&"crit")
		return
	var element := StringName(impact.get(&"element", &"physical"))
	if element == &"physical":
		var source: Dictionary = grid.units.get(StringName(impact.get(&"source_id", &"")), {})
		var weapon_type := StringName(WeaponData.unit_weapon(source).get(&"type", &"sword"))
		match weapon_type:
			&"axe":
				Sfx.play(&"hit_blunt")
			&"lance", &"bow":
				Sfx.play(&"hit_pierce")
			_:
				Sfx.play(&"hit_blade")
	else:
		Sfx.play(StringName("skill_" + String(element)))
	# 低血量警报：我方单位 HP ≤ 25%（Sfx 内部带 6s 冷却）
	var hp_after := int(impact.get(&"hp_after", 0))
	if hp_after > 0:
		var u: Dictionary = grid.units.get(StringName(impact.get(&"target_id", &"")), {})
		if not u.is_empty() and u.get(&"faction", &"") == &"player":
			var max_hp := EquipmentData.capacity_hp(u)
			if max_hp > 0 and hp_after * 4 <= max_hp:
				Sfx.play_low_hp()


func on_presentation_sound(cue: StringName) -> void:
	# 优先播放真实素材（assets/audio/sfx，经 Sfx autoload）；缺失时回退程序化波形。
	if Sfx.play(_cue_to_sfx(cue)):
		print("[Battle] PresentationSound cue=%s (sfx)" % String(cue))
		return
	if audio_player == null:
		return
	if not sound_cache.has(cue):
		sound_cache[cue] = _make_sound(cue)
	audio_player.stop()
	audio_player.stream = sound_cache[cue]
	audio_player.play()
	print("[Battle] PresentationSound cue=%s" % String(cue))


## 演出 cue → Sfx cue 映射（胜利/失败/拾取/名牌/Boss 横幅）。
func _cue_to_sfx(cue: StringName) -> StringName:
	match cue:
		&"defeat":
			return &"defeat"
		&"loot":
			return &"ui_chest"
		&"nameplate":
			return &"ui_select"
		&"boss":
			return &"skill_dark"
	return cue


## 固定波形，无 RNG、无外部资产依赖；各 cue 以音高/时长区分。
func _make_sound(cue: StringName) -> AudioStreamWAV:
	const SAMPLE_RATE := 22050
	var pitches := {
		&"nameplate": 660.0,
		&"boss": 180.0,
		&"victory": 880.0,
		&"chapter_end": 740.0,
		&"defeat": 130.0,
		&"loot": 980.0,
	}
	var duration := 0.30 if cue == &"boss" or cue == &"defeat" else 0.16
	var sample_count := int(SAMPLE_RATE * duration)
	var bytes := PackedByteArray()
	bytes.resize(sample_count * 2)
	var pitch := float(pitches.get(cue, 440.0))
	for index in range(sample_count):
		var t := float(index) / float(SAMPLE_RATE)
		var progress := t / duration
		var frequency := pitch
		if cue == &"victory" or cue == &"chapter_end":
			frequency *= 1.0 + 0.25 * floorf(progress * 3.0)
		elif cue == &"defeat":
			frequency *= 1.0 - 0.35 * progress
		var envelope := minf(1.0, t / 0.01) * pow(1.0 - progress, 2.0)
		var wave := sin(TAU * frequency * t) + 0.25 * sin(TAU * frequency * 2.0 * t)
		bytes.encode_s16(index * 2, int(clampf(wave * envelope * 10500.0, -32768.0, 32767.0)))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = bytes
	return stream
