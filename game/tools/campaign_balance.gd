## 默认跑前五章。传入 -- 1 squire a 或 -- 1 squire b，按发布流程走完整条主线。
## 每个种子独立建档，使用正式出征、商店、结算、章节出口和存读档。
extends SceneTree

const Balance := preload("res://tools/difficulty_balance.gd")
const Session := preload("res://scripts/campaign/campaign_session.gd")
const Paths := preload("res://scripts/studio/archive_paths.gd")
const Config := preload("res://scripts/campaign/campaign_config.gd")
const Workspace := preload("res://scripts/studio/workspace_scenes.gd")
const Difficulty := preload("res://scripts/campaign/campaign_difficulty.gd")
const Runner := preload("res://scripts/battle/automation/battle_runner.gd")

var chapters := {}
var route := ""
var itinerary := Balance.CHAPTERS.slice(0, 5)
var flows := {}
var store_dir := "user://balance_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]


func _initialize() -> void:
	call_deferred("_main")


func _main() -> void:
	var args := OS.get_cmdline_user_args()
	var count := int(args[0]) if args.size() else 10
	var first := maxi(1, OS.get_environment("BALANCE_FIRST_SEED").to_int())
	var selected := args[1] if args.size() > 1 else ""
	if args.size() > 2:
		route = args[2]
		if route not in ["a", "b"]:
			quit(2)
			return
		itinerary = Balance.CHAPTERS.slice(0, 10)
		for i in range(10 if route == "a" else 11, Balance.CHAPTERS.size(), 2):
			itinerary.append(Balance.CHAPTERS[i])
	if count < 1 or (selected != "" and Difficulty.preset(selected).is_empty()) or not _configure():
		quit(2)
		return
	var capped := 0
	for preset: Dictionary in Difficulty.catalog().presets:
		if selected != "" and preset.id != selected:
			continue
		var wins := []
		wins.resize(itinerary.size())
		wins.fill(0)
		for sample in range(first, first + count):
			var session := Session.new()
			session.base_dir = store_dir
			var created := session.create_profile("连续测试", preset.id)
			var result := _play(session, sample, preset.id) if created.ok else created
			if created.ok and not session.delete_profile(created.profile_id).ok:
				result = {ok = false, error = "清理测试档失败"}
			session.free()
			if not result.get("ok", false):
				push_error("%s seed=%d %s" % [preset.id, sample, result.get("error", "模拟失败")])
				quit(1)
				return
			print("RUN ", JSON.stringify(result))
			for i in result.clears:
				wins[i] += 1
			capped += int(result.capped)
		print("%s seeds=%d-%d clears=%s full=%d/%d" % [preset.name, first, first + count - 1, wins, wins.back(), count])
	Config.clear_context()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(store_dir))
	quit(3 if capped else 0)


func _configure() -> bool:
	var root := Paths.data_root().path_join("projects").path_join(Paths.BUILTIN_PROJECT_ID)
	var folder := root.path_join("levels")
	var by_map := {}
	for file in DirAccess.get_files_at(folder):
		if not file.ends_with(".json"):
			continue
		var entry: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join(file)))
		if not entry is Dictionary or not entry.get("document") is Dictionary:
			push_error("关卡文件损坏 %s" % file)
			return false
		if entry.document.get("published", false):
			by_map[entry.document.mapId] = entry
	var levels := []
	var manifest := []
	var data := {version = 1, levels = levels}
	if not route.is_empty():
		var story: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(root.path_join("story.json"))).document
		data.opening = {flow = story.flows[0], nextFlows = story.flows.slice(1)}
		for group: Dictionary in story.flows:
			for node: Dictionary in group.nodes:
				if node.kind == "map":
					flows[node.refId] = group.id
	for key in itinerary:
		var map_dir := Workspace.map_directory(key)
		var entry: Dictionary = by_map.get(map_dir.get_file(), {})
		var loaded := Workspace.load_battle(key)
		if entry.is_empty() or not loaded.ok:
			push_error("缺少关卡或地图 %s" % key)
			return false
		for field in ["recruits", "departures", "absent", "weather", "time_of_day", "hours_per_turn"]:
			if entry.document.has(field):
				loaded.chapter[field] = entry.document[field]
		chapters[key] = loaded
		manifest.append({mapId = entry.document.mapId, path = key})
		levels.append({id = entry.id, name = key, source = key, rewards = entry.document.get("rewards", {})})
	var configured := Config.set_context(data, "balance",
		{source_loader = func(key): return chapters[key].duplicate(true), manifest_levels = manifest})
	if not configured.ok:
		push_error(configured.error)
	return configured.ok


func _play(session: Session, sample: int, preset: String) -> Dictionary:
	var record := {ok = true, preset = preset, seed = sample, clears = 0, capped = false, battles = []}
	for level in Config.levels():
		if not route.is_empty():
			var flow: String = flows[Workspace.map_directory(level.source).get_file()]
			var failure := _enter(session, flow)
			if failure != "" or session.story_position().level_id != level.id:
				return {ok = false, error = "进入 %s 失败 %s" % [flow, failure]}
		var recruit_error := session.complete_pending_recruit(level.id)
		if not recruit_error.is_empty():
			return {ok = false, error = recruit_error}
		var before := session.get_profile()
		var supplied := _restock(session, before)
		if not supplied.ok:
			return supplied
		var battle_seed := sample + 100000 * int(level.index)
		seed(battle_seed)
		var prepared := session.prepare_battle(level.id)
		if not prepared.ok:
			return prepared
		var chapter: Dictionary = prepared.chapter
		if chapter.id == &"map_11_cangji_rift" and chapter.victory.label != ("西岭旗台" if route == "a" else "东谷铁笼"):
			return {ok = false, error = "苍脊战场目标与剧情选项不符"}
		var row := {roster = before.roster.size(), gold = before.gold, spent = before.gold - session.get_profile().gold,
			repairs = supplied.repairs, items = 0, levels = 0, guests = 0, dead = 0}
		for u in chapter.playerUnits:
			row.items += u.items.size()
			if not u.get("storyGuest", false):
				row.levels += u.level
			row.guests += int(u.get("storyGuest", false))
		var run := Runner.run({
			"version": 1, "id": level.id, "source": level.source, "seed": battle_seed, "chapter": chapter,
			"factions": {
				&"player": {"mode": &"ai", "ai_pref": {"difficulty": "normal"}},
				&"enemy": {"mode": &"ai", "ai_pref": {"difficulty": prepared.difficulty}},
			},
			"overrides": {}, "limits": {"max_turns": 50, "max_steps": 2000},
			"stop_after_steps": 0, "assertions": [],
		})
		var outcome: Dictionary = run.result.outcome
		row.turns = outcome.turns
		row.result = outcome.stop_reason
		if not outcome.defeat_reason.is_empty():
			row.defeat_reason = outcome.defeat_reason
		for u in chapter.playerUnits:
			row.dead += int(u.isDead)
		record.battles.append(row)
		if run.exit_code == 3:
			record.capped = true
			break
		if run.exit_code != 0 or not outcome.battle_over:
			return {ok = false, error = run.result.error}
		var won: bool = outcome.winner == &"player"
		if not route.is_empty():
			print("ROUTE ", route, " ", level.source, " ", outcome.winner, " turn=", row.turns, " team=", row.roster, " levels=", row.levels)
			if won and level.source.begins_with("map_15"):
				session.record_story_choice("ch15" + route, "choice_destroy_scrolls" if route == "a" else "ending_3_fractured_pact")
		var settled := session.settle_battle(prepared.token, "win" if won else "lose", chapter)
		if not settled.ok:
			return settled
		if not won:
			break
		record.clears += 1
		var saved := session.get_profile()
		var restored := session.load_profile(before.id)
		if not restored.ok:
			return restored
		var after := session.get_profile()
		if after.gold != saved.gold or after.inventory != saved.inventory or after.roster != saved.roster \
				or after.story_cursor != saved.story_cursor:
			return {ok = false, error = "读档后金币、库存或队伍不一致"}
		var permanent := Difficulty.permanent_losses(preset, {})
		for u in chapter.playerUnits:
			if u.get("storyGuest", false):
				continue
			var index: int = after.roster.find_custom(func(member): return member.id == u.id)
			if (index < 0) != ((permanent and u.isDead) or u.name in settled.departures):
				return {ok = false, error = "阵亡结算不一致"}
			if index >= 0 and (after.roster[index].level != u.level or after.roster[index].exp != u.exp):
				return {ok = false, error = "经验未继承"}
		row.remaining = after.roster.size()
		row.inventory = after.inventory.size()
		row.upgrades = settled.level_ups.size()
		row.recruits = settled.recruits.size()
		row.lost = row.roster + row.recruits - row.remaining
		if after.roster.is_empty():
			return {ok = false, error = "胜利后队伍为空"}
	if not route.is_empty() and record.clears == itinerary.size():
		var flow := "ch15" + route
		if session.story_choices(flow).is_empty() or session.save_story_position("ch16", "play") != "" \
				or session.save_story_position("ch16", "end") != "" or session.story_position().stage != "end":
			return {ok = false, error = "最终抉择或尾声进度未保存"}
	return record


func _enter(session: Session, flow: String) -> String:
	if flow == "ch09":
		var camp := session.save_story_position("ch08", "play")
		if camp != "":
			return camp
	var failure := session.save_story_position(flow, "play")
	if failure != "":
		return failure
	if flow == "ch10":
		session.record_story_choice(flow, "intercept_convoy")
	if flow == "ch11":
		session.record_story_choice(flow, "route_a_crush_empire" if route == "a" else "route_b_crush_theocracy")
	return session.save_story_position(flow, "battle", "", "ch12" + route if flow == "ch11" else "")


## 优先维修受损武器，再按携带模板购买缺少的回复药，遵守限购与预算。
func _restock(session: Session, state: Dictionary) -> Dictionary:
	var budget := int(state.gold)
	if budget <= 0:
		return {ok = true, repairs = 0}
	for offer in session.weapon_offers():
		if offer.category != "repairs" or offer.price > budget:
			continue
		var repaired := session.purchase_weapon_offer(offer.id)
		if not repaired.ok:
			return repaired
		budget -= offer.price
	for id in ["hpPotion", "mpPotion"]:
		var need := 0
		for template in session._state.carry_templates:
			for item in template:
				if item.id == id:
					need += int(item.count)
		need -= state.inventory.filter(func(item): return item.id == id).size()
		if need <= 0:
			continue
		var shop := session.list_shop()
		if not shop.ok:
			return shop
		for item in shop.stock:
			if item.id == id and item.max_buyable > 0:
				var bought := session.buy_item(id, mini(need, item.max_buyable))
				if not bought.ok:
					return bought
	return {ok = true, repairs = state.gold - budget}
