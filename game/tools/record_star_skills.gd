## record_game.py --driver res://tools/record_star_skills.gd --arg 1（批次 1 至 6）
extends "res://tools/record_game.gd"

const Stars := preload("res://scripts/core/skill_stars.gd")
const Rules := preload("res://scripts/systems/star_rules.gd")
const Backdrops := preload("res://scripts/battle/battle_backdrop.gd")
const StarFx := preload("res://scripts/battle/star_skill_fx.gd")
const SCENES := ["pine_wind_village", "elf_slave_camp", "cangji_rift",
	"black_iron_bastion", "ash_snow_road", "aelsa_cathedral"]

var _done := false
var _cues: Array[int] = []
var _finished := 0


func _record(args: PackedStringArray) -> void:
	var batch := int(args[0]) if args.size() == 1 else 0
	if batch < 1 or batch > SCENES.size() or change_scene_to_file("res://scenes/test/ImmersiveStagePreview.tscn") != OK:
		quit(1)
		return
	await scene_changed
	var demo = current_scene
	var stage: ImmersiveStage = demo.stage
	demo._controls.hide()
	demo._show_scene(Backdrops.scene_index_for_id(SCENES[batch - 1]))
	var caption = load("res://tools/StarSkillCaption.tscn").instantiate()
	demo.add_child(caption)
	caption.get_node("Batch").text = "星盘技能   %02d / %02d" % [batch, SCENES.size()]
	var presenter = load("res://scripts/battle/battle_action_presentation.gd").new()
	demo.add_child(presenter)
	var player = stage._ensure_fx_player()
	player.cue_reached.connect(func(node, _kind, _ordinal):
		if node is StarFx:
			_cues.append(frame))
	player.fx_finished.connect(func(node):
		if node is StarFx:
			_finished += 1)
	for n in range(9):
		var job: String = Stars.BOARDS.keys()[(batch - 1) * 3 + floori(n / 3.0)]
		var b: Dictionary = Stars.BOARDS[job]
		var branch := n % 3
		var id := StringName(b.active[branch])
		var prof := ProfessionData.get_profession(job)
		seed(1000 * batch + n)
		var u := UnitFactory.create_random_unit(&"player_0", prof.name, &"player", 1, Vector2i.ZERO, prof)
		u.characterId = StringName(String(prof.image).get_file().get_basename())
		if u.moveType == &"cavalry":
			u.mountId = "horse"
		elif job == "pegasusKnight":
			u.mountId = "pegasus"
		u.level = 20
		u.stats.skl = 200
		if not Stars.edit(u, Stars.node_id(b, branch, 1), false).ok:
			quit(1)
			return
		var sk := SkillData.for_unit(u, id)
		var other: Dictionary = demo._unit_for(&"hero" if sk.targetType == &"ally" else &"young_crusader", &"enemy", 0)
		# 援护对象也在画面右侧，实际结算使用友方阵营。
		stage.preview_formation({u.id: u, other.id: other})
		stage._anim.pixel_player = player
		var event := _resolve(u, other, sk)
		var fx: Dictionary = presenter.skill_atlas(id)
		if event.is_empty() or not fx.has("script_fx") or stage._slots.size() != 2:
			push_error("无法准备技能 " + id)
			quit(1)
			return
		event.pixel_fx = fx
		event.impacts = presenter._script_impacts(event.impacts)
		caption.get_node("Job").text = "%s   /   %s   ·   %s" % [prof.name, b.title, b.branches[branch]]
		caption.get_node("Job").modulate = Color(b.tint)
		caption.get_node("Skill").text = sk.name
		caption.get_node("Icon").texture = Stars.icon(b, 1 + 3 * branch)
		caption.get_node("Number").text = "%02d  /  09" % (n + 1)
		var start := frame
		_done = false
		_finished = 0
		_cues.clear()
		for i in range(roundi(0.5 * fps)):
			if not await capture_frame():
				return
		_cast(stage, event, sk.targetType == &"enemy" and sk.range[0] == 1)
		for i in range(10 * fps):
			if _done:
				break
			if not await capture_frame():
				return
		if not _done or _finished != event.impacts.size() or _cues.size() != _finished:
			push_error("%s 演出不完整 %d/%d/%d" % [id, _cues.size(), _finished, event.impacts.size()])
			quit(1)
			return
		for i in range(maxi(roundi(fps * 0.45), 3 * fps - (frame - start))):
			if not await capture_frame():
				return
		print("REEL ", JSON.stringify({start=start, end=frame, cues=_cues, job=prof.name, id=id, name=sk.name}))
	finish_recording()


func _resolve(u: Dictionary, t: Dictionary, sk: Dictionary) -> Dictionary:
	var id: StringName = sk.id
	t.faction = &"player" if sk.targetType == &"ally" else &"enemy"
	t.stats.hp = 300
	t.hp = 100
	var grid := GridSystem.new(5, 1, [[&"plain", &"plain", &"plain", &"plain", &"plain"]])
	grid.place_unit(u, 0, 0)
	grid.place_unit(t, 3 if id == &"star_rescue" else maxi(1, sk.range[0]), 0)
	if id in [&"star_charge", &"star_ride", &"star_retreat", &"star_dive"]:
		Rules.state(u).origin = Vector2i(4, 0)
	if id in [&"star_focus", &"star_missile", &"star_mass"]:
		Rules.state(u).layers = 3
	if id in [&"star_leech", &"star_drain", &"star_fury"]:
		u.hp = 2
	if sk.targetType == &"self":
		t = u
	if id == &"star_cleanse":
		BuffSystem.apply_buff(t, &"poison", -3, 2, "中毒")
	var mp := int(u.mp)
	var result: Dictionary = BattleActionResolver.resolve_skill(u, [t], id, {}, grid).skill
	if u.mp != mp - sk.mpCost or result.attack_event.impacts.is_empty():
		return {}
	return result.attack_event.duplicate()


func _cast(stage: ImmersiveStage, event: Dictionary, melee: bool) -> void:
	var anim := stage._anim
	if not await anim.prepare_event(event):
		return
	for i in range(event.impacts.size()):
		var strike := stage._build_strike_event(event, event.impacts[i], i)
		strike.pixel_fx = event.pixel_fx
		var approach := melee and ActionAnim.template_for(strike) == &"slash"
		await anim.run_strike(strike, approach, not approach)
	while anim.pixel_player.active_count() > 0:
		await process_frame
	anim.finish_event()
	_done = true
