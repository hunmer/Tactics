## 各地图独立使用初始队伍，三档复用相同随机种子。
extends SceneTree

const Loader := preload("res://scripts/core/battlefield_loader.gd")
const Roster := preload("res://scripts/campaign/campaign_roster.gd")
const Difficulty := preload("res://scripts/campaign/campaign_difficulty.gd")
const Runner := preload("res://scripts/battle/automation/battle_runner.gd")
const Workspace := preload("res://scripts/studio/workspace_scenes.gd")
const CHAPTERS := ["ch01_silver_tear_ford", "ch02_trade_road_pass", "ch03_pine_wind_village",
	"ch04_elf_slave_camp", "ch05_wind_eroded_valley", "map_06_valley_fortress_assault",
	"map_07_valley_fortress_defense", "map_09_ash_sea_altar_ruins", "map_10_black_pine_gorge",
	"map_11_cangji_rift", "map_12a_east_highland_camp", "map_12b_east_front_outpost",
	"map_13a_north_slope_pass", "map_13b_outpost_valley", "map_14a_sacred_grove",
	"map_14b_black_iron_bastion", "map_15a_aelsa_cathedral", "map_15b_ash_snow_road"]
const FIXTURES := ["contract_ch01_silver_tear", "contract_ch02_trade_road", "building_demo", "lumina_glade"]


func _initialize() -> void:
	call_deferred("_main")


func _main() -> void:
	var args := OS.get_cmdline_user_args()
	var count := int(args[0]) if args.size() else 10
	if count < 1:
		quit(2)
		return
	var fixtures := args.size() == 2 and args[1] == "fixtures"
	var maps: Array = CHAPTERS
	if fixtures:
		maps = FIXTURES
	elif args.size() > 1:
		maps = Array(args.slice(1))
	var limits_hit := false
	for map_id in maps:
		var loaded := Workspace.load_battle(map_id) if not fixtures else Loader.load_battlefield(
			"res://tests/fixtures/battlefields/%s.json" % map_id)
		if not loaded.ok:
			push_error(loaded.error)
			quit(2)
			return
		for preset: Dictionary in Difficulty.catalog().presets:
			var prepared := _prepare(loaded.chapter, preset.id)
			var capped := _sample(map_id, prepared.chapter, preset, count) if prepared.ok else -1
			if capped < 0:
				push_error("%s %s %s" % [map_id, preset.name, prepared.get("error", "模拟失败")])
				quit(1)
				return
			limits_hit = limits_hit or capped > 0
	quit(3 if limits_hit else 0)


func _prepare(chapter: Dictionary, id: String) -> Dictionary:
	var selected := Loader.select_formation(chapter, id)
	if not selected.ok:
		return selected
	var team := Roster.build_initial_from_chapter(selected.chapter)
	if not team.ok:
		return team
	var inventory := Difficulty.initial_inventory(team.inventory, id)
	var prepared := Roster.deploy(chapter, team.roster, inventory, team.templates, id)
	if prepared.ok:
		Difficulty.apply_chapter(prepared.chapter, id, {})
	return prepared


func _sample(map_id: String, chapter: Dictionary, preset: Dictionary, count: int) -> int:
	var wins := 0
	var capped := 0
	var no_attacks := 0
	var turns := 0
	var deaths := 0
	var first := maxi(1, OS.get_environment("BALANCE_FIRST_SEED").to_int())
	for i in range(first, first + count):
		var battle := chapter.duplicate(true)
		var run := Runner.run({
			"version": 1, "id": map_id, "source": map_id, "seed": i, "chapter": battle,
			"factions": {
				&"player": {"mode": &"ai", "ai_pref": {"difficulty": "normal"}},
				&"enemy": {"mode": &"ai", "ai_pref": {"difficulty": preset.ai}},
			},
			"overrides": {}, "limits": {"max_turns": 50, "max_steps": 2000},
			"stop_after_steps": 0, "assertions": [],
		})
		var outcome: Dictionary = run.result.outcome
		if run.exit_code == 3:
			capped += 1
			print("%s %s seed=%d %s" % [map_id, preset.name, i, outcome.stop_reason])
			if not run.events.any(func(event): return event.type == &"attack"):
				no_attacks += 1
		elif run.exit_code != 0 or not outcome.battle_over:
			push_error("seed=%d %s %s" % [i, outcome.stop_reason, run.result.error])
			return -1
		wins += int(outcome.winner == &"player")
		turns += mini(outcome.turns, run.result.limits.max_turns)
		for unit: Dictionary in battle.playerUnits:
			deaths += int(unit.isDead)
	print("%s %s %dv%d 种子 %d–%d 胜 %d/%d (%.0f%%) 负 %d 超限 %d（其中无普攻 %d）平均回合 %.2f 平均阵亡 %.2f" % [
		map_id, preset.name, chapter.playerUnits.size(), chapter.enemyUnits.size(),
		first, first + count - 1, wins, count, 100.0 * wins / count, count - wins - capped, capped, no_attacks,
		float(turns) / count, float(deaths) / count])
	return capped
