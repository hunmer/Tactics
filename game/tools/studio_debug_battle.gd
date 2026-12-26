## 每局用独立的无窗口进程，BattleRunner 的全局随机流与玩家进度互不影响。
extends SceneTree

const Loader := preload("res://scripts/core/battlefield_loader.gd")
const Roster := preload("res://scripts/campaign/campaign_roster.gd")
const Runner := preload("res://scripts/battle/automation/battle_runner.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or not args[1].is_valid_int():
		quit(2)
		return
	var loaded := _load_map(args[0])
	if not loaded.ok or loaded.chapter.playerUnits.is_empty() or loaded.chapter.enemyUnits.is_empty():
		quit(2)
		return
	# 与工作台试玩使用同一套阵容，不额外改变敌军等级和补给。
	var run := Runner.run({
		"version": 1, "id": loaded.chapter.id, "source": "studio", "seed": args[1].to_int(),
		"chapter": loaded.chapter, "factions": {&"player": {"mode": &"ai"}, &"enemy": {"mode": &"ai"}},
		"overrides": {}, "limits": {"max_turns": 50, "max_steps": 2000},
		"stop_after_steps": 0, "assertions": [],
	})
	if not run.ok or run.exit_code not in [0, 3]:
		quit(1)
		return
	var outcome: Dictionary = run.result.outcome
	var positions: Array = []
	if str(outcome.stop_reason) in ["max_turns", "max_steps"]:
		for unit: Dictionary in run.result.final_units:
			if not unit.is_dead:
				positions.append({"faction": unit.faction, "x": unit.x, "y": unit.y})
	print("STUDIO_DEBUG_BATTLE " + JSON.stringify({
		"seed": run.result.seed, "reason": outcome.stop_reason, "steps": outcome.steps,
		"positions": positions,
		"turns": mini(outcome.turns, run.result.limits.max_turns), "details": _trace(run),
	}))
	quit(0)


func _load_map(path: String) -> Dictionary:
	var loaded := Loader.load_battlefield(path)
	if not loaded.ok or not loaded.chapter.has("deploymentLimit") or loaded.chapter.get("initialRoster", []).is_empty():
		return loaded
	var team := Roster.build_initial_from_chapter(loaded.chapter)
	if not team.ok:
		return team
	return Roster.deploy(loaded.chapter, team.roster, team.inventory, team.templates)


func _trace(run: Dictionary) -> Array[String]:
	var names := {}
	var count := {"player": 0, "enemy": 0}
	for unit: Dictionary in run.result.final_units:
		count[unit.faction] += 1
		names[unit.id] = "%s%d·%s" % ["我" if unit.faction == "player" else "敌", count[unit.faction], unit.name.left(20)]
	var lines: Array[String] = []
	for unit: Dictionary in run.result.initial_units:
		lines.append("开场 %s (%d,%d)" % [names[unit.id], unit.x, unit.y])
	for event: Dictionary in run.events:
		var who := "第%d回合 %s" % [event.turn, names.get(event.actor, "")]
		match event.type:
			&"move":
				lines.append("%s 移动 (%d,%d) → (%d,%d)" % [who, event.from.x, event.from.y, event.to.x, event.to.y])
			&"attack":
				var hit := "%d 伤害" % event.damage if event.hit else "未命中"
				lines.append("%s 攻击 %s · %s" % [who, names[event.target], hit])
			&"skill":
				lines.append("%s 施放 %s" % [who, SkillData.skill_name(event.skill)])
			&"item":
				lines.append("%s 使用 %s" % [who, ItemData.item_name(event.item)])
			&"death":
				lines.append("%s 阵亡" % who)
			&"reinforce":
				lines.append("%s增援 %s (%d,%d)" % [who, names[event.unit.id], event.unit.pos[0], event.unit.pos[1]])
	if not run.result.outcome.defeat_reason.is_empty():
		lines.append(run.result.outcome.defeat_reason)
	return lines
