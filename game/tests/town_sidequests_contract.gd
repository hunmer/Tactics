extends SceneTree

const Quests = preload("res://scripts/campaign/town_sidequests.gd")
const Codec = preload("res://scripts/campaign/campaign_profile_codec.gd")
var failed := false


func _check(ok: bool, label: String) -> void:
	if not ok:
		printerr(label)
		failed = true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var session := root.get_node("CampaignSession")
	session.configure_store_dir("user://town_sidequests_contract")
	if not preload("res://tests/fixtures/campaign_fixture.gd").setup().ok or not session.create_profile("河灯").ok:
		quit(1)
		return
	var profile_id: String = session.get_profile().id
	var old: Dictionary = session._state.duplicate(true)
	old.erase("sidequests")
	var saved: Dictionary = Codec.capture(old).record
	saved.erase("sidequests")
	_check(Codec.restore(saved).state.sidequests.is_empty(), "旧档默认无支线")
	_check(not Quests.valid({"13": {"state": "active", "paper": "npc_painter"}}), "拒绝错误材料")
	_check(not Quests.available("21", {"03": {"state": "A"}}, 6), "旧债 A 不开放修井")
	_check(Quests.available("21", {"03": {"state": "B"}}, 6), "旧债 B 开放修井")
	_check(not Quests.available("07", {}, 4) and Quests.available("07", {}, 5), "章回下限")
	_check(not Quests.available("03", {}, 13), "过期委托不再开放")
	_check(not Quests.available("45", {"07": {"state": "active"}}, 8), "接取不等于完成")
	_check(Quests.available("45", {"07": {"state": "A"}}, 8), "蓝灯连续任务")
	var elder := "npc_lantern_elder"
	session.town_quest_action(elder, "13", "accept")
	_check(session.get_profile().sidequests.is_empty(), "未到章节不可绕过按钮接取")
	session._state.completed_levels = ["plains_skirmish"]
	await _check_camp(session)
	var town = load("res://scripts/scenes/campaign_town.gd").new()
	var loaded := BattlefieldLoader.load_battlefield_inline({
		"id": "pinebrook_camp_56", "mapType": "scene", "rows": ["....", "....", "...."],
		"playerUnits": [{"class": "soldier", "x": 0, "y": 1}],
		"npcUnits": [
			{"class": "soldier", "name": "河灯老人", "asset_id": elder, "x": 0, "y": 0},
			{"class": "soldier", "name": "行脚商贩", "asset_id": "npc_traveling_peddler", "x": 1, "y": 1},
		],
	})
	town.chapter = loaded.chapter
	var layer := CanvasLayer.new()
	root.add_child(layer)
	town.dialogue_mount = layer.add_child
	root.add_child(town)
	await process_frame
	var journal = preload("res://ui/layouts/town_journal.tscn").instantiate()
	root.add_child(journal)
	journal.present({}, town.chapter.npcUnits)
	_check(journal.get_node("%Empty").visible and journal.list.get_child_count() == 0, "日志空列表")
	var tracker = town.get_node("TownTracker")
	var track = journal.get_node("%Track")
	_check(tracker is SrpgFrame and tracker.get_node("Border").theme_type_variation == &"SrpgHudPanel", "追踪使用组件库 HUD")
	_check(journal.get_node("Frame") is SrpgFrame and track is SrpgButton and journal.get_node("%Active").skin == &"SrpgTabActive", "日志使用组件库面板、按钮和页签")
	_check(not tracker.visible and not session.track_town_quest("13"), "不可追踪未接任务")
	var markers = town._markers
	var giver = town._unit_sprites[town.chapter.npcUnits[0].id]
	var vendor = town._unit_sprites[town.chapter.npcUnits[1].id]
	_check(markers.icons.get(giver) == markers.QUEST and markers.icons.get(vendor) == markers.SHOP, "可接委托与商店标记")
	town.interact()
	var modal = layer.get_child(0)
	_check(modal.model.choices[0].id == "13", "河灯选项")
	modal._choice_list.get_child(0).pressed.emit()
	layer.get_child(0).close("cancel")
	_check(not town._talking and session.get_profile().sidequests.is_empty(), "取消不接取")
	town.interact()
	layer.get_child(0)._choice_list.get_child(0).pressed.emit()
	layer.get_child(0).get_node("%Confirm").pressed.emit()
	layer.get_child(0).get_node("%Confirm").pressed.emit()
	_check(session.get_profile().sidequests["13"].state == "active", "弹窗接取")
	journal.present(session.town_quest_context().records, town.chapter.npcUnits)
	_check(journal.list.get_child_count() == 1 and journal.get_node("%QuestTitle").text == "补一盏河灯" and "河灯老人" in journal.get_node("%Giver").text and "0 / 3" in journal.get_node("%Description").text, "日志显示已接任务、委托人和进度")
	var lamp_row = journal.list.get_node("Quest_13")
	_check(lamp_row is SrpgButton and lamp_row.skin == &"SrpgPickerRow" and lamp_row.button_pressed, "任务列表使用选中行")
	track.pressed.emit()
	await process_frame
	await process_frame
	_check(tracker.get_global_rect().encloses(tracker.get_node("%Progress").get_global_rect()), "追踪框容纳进度文字")
	_check(journal.get_node("Frame").get_global_rect().encloses(track.get_global_rect()), "追踪按钮位于任务面板内")
	_check(lamp_row.icon != null and track.skin == &"SrpgPlaqueSecondary", "追踪旗标和取消按钮皮肤")
	_check(tracker.visible and tracker.get_node("%Goal").text == Quests.QUESTS["13"].goal and "0 / 3" in tracker.get_node("%Progress").text, "追踪目标和进度")
	track.pressed.emit()
	_check(not tracker.visible and session.get_profile().tracked_quest == "", "取消追踪")
	session.town_quest_action("npc_aman", "04", "accept")
	_check(session.track_town_quest("04"), "追踪另一项任务")
	journal.present(session.town_quest_context().records, town.chapter.npcUnits)
	_check("迟到的家书" in tracker.get_node("%Title").text and journal.get_node("%QuestTitle").text == "迟到的家书", "优先显示追踪中的任务")
	journal.list.get_node("Quest_13").pressed.emit()
	track.pressed.emit()
	_check("补一盏河灯" in tracker.get_node("%Title").text, "切换追踪")
	_check(session.track_town_quest("04"), "切回家书")
	session.town_quest_action("npc_aman", "04", "withdraw")
	_check(not tracker.visible, "撤回自动取消追踪")
	_check(session.track_town_quest("13"), "重新追踪河灯")
	_check(markers.icons.get(vendor) == (markers.SHOP | markers.QUEST), "取灯油与商店双标记")
	session.town_quest_action(elder, "13", "A")
	_check(session.get_profile().sidequests["13"].state == "active", "材料不齐不能结算")
	session.town_quest_action("npc_nun", "supply", "collect")
	session.town_quest_action("npc_merchant", "supply", "collect")
	session.leave_profile()
	_check(session.load_profile(profile_id).ok, "重读档案")
	_check(tracker.visible and "1 / 3" in tracker.get_node("%Progress").text and "灯油、画笔" in tracker.get_node("%Progress").text, "读档恢复追踪和剩余材料")
	_check(session.get_profile().sidequests["13"].paper == "npc_nun", "纸张三选一，重读保留")
	session.town_quest_action("npc_painter", "supply", "collect")
	town._talk(town.chapter.npcUnits[1])
	modal = layer.get_child(0)
	_check(modal.model.choices[0].id == "shop" and modal.model.choices[1].id == "supply", "商店与取灯油并存")
	modal._choice_list.get_child(1).pressed.emit()
	layer.get_child(0).close("cancel")
	_check(markers.icons.get(vendor) == markers.SHOP and markers.icons.get(giver) == markers.QUEST, "取油后仅保留商店，老人仍有任务")
	journal.present(session.town_quest_context().records, town.chapter.npcUnits)
	_check("3 / 3" in tracker.get_node("%Progress").text and "放灯地点" in tracker.get_node("%Progress").text, "追踪更新交付提示")
	_check("3 / 3" in journal.get_node("%Description").text and "放灯地点" in journal.get_node("%Description").text, "日志显示交付提示")
	_check("河灯老人" in Quests.journal(session.get_profile().sidequests), "委托簿指向交付人")
	session.town_quest_action(elder, "13", "wind")
	_check(not session.get_profile().sidequests["13"].has("sheltered"), "迎风不消耗灯纸")
	town._talk(town.chapter.npcUnits[0])
	layer.get_child(0)._choice_list.get_child(0).pressed.emit()
	layer.get_child(0)._choice_list.get_child(1).pressed.emit()
	layer.get_child(0)._choice_list.get_child(1).pressed.emit()
	_check("幸运坠饰 ×1" in layer.get_child(0).model.text, "B 结局首次发放坠饰")
	_check("祷词" in layer.get_child(0).model.text, "灯纸来源影响结局旁白")
	layer.get_child(0).close("cancel")
	_check(not tracker.visible and not session.track_town_quest("13"), "已完成任务自动停止且无法追踪")
	_check(not markers.icons.has(giver), "完成后回顾不显示任务标记")
	session.town_quest_action(elder, "13", "A")
	session.leave_profile()
	_check(session.load_profile(profile_id).ok and session.get_profile().sidequests["13"].state == "B", "结局唯一且持久")
	var party: Array = session.get_profile().roster
	_check(session.equip_item(party[0].id, "luckyPendant").ok, "读档后可穿戴河灯回礼")
	_check("幸运坠饰" not in session.town_quest_action(elder, "13", "B")
		and not session.equip_item(party[1].id, "luckyPendant").ok, "读档重复交谈不发第二件")
	journal.present(session.town_quest_context().records, town.chapter.npcUnits)
	_check(journal.list.get_child_count() == 0, "已完成任务移出进行中")
	journal.get_node("%Completed").pressed.emit()
	_check(journal.list.get_child_count() == 1 and "祷词" in journal.get_node("%Description").text, "日志回顾实际结局")
	journal.queue_free()
	town.studio_preview = true
	_check(town._quest_context().records.is_empty(), "预览不读正式进度")
	town._talk(town.chapter.npcUnits[0])
	layer.get_child(0)._choice_list.get_child(0).pressed.emit()
	layer.get_child(0).get_node("%Confirm").pressed.emit()
	_check("不写入冒险档案" in layer.get_child(0).get_node("%Body").text, "预览提示仍保留")
	layer.get_child(0).get_node("%Confirm").pressed.emit()
	_check(town._preview_quests["13"].state == "active" and session.get_profile().sidequests["13"].state == "B", "预览接取不覆盖存档")
	town.queue_free()
	layer.queue_free()
	session.delete_profile(profile_id)
	await process_frame
	quit(1 if failed else 0)


func _check_camp(session: Node) -> void:
	var path := ProjectSettings.globalize_path("res://").path_join("../game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/maps/39bc1e21-5e2b-48a1-b1db-ee66c86b96a7/").simplify_path()
	var doc := preload("res://scripts/studio/workspace_scenes.gd").read_document(path)
	var loaded := BattlefieldLoader.load_battlefield_inline(doc)
	_check(loaded.ok, loaded.get("error", "行营实图加载"))
	if not loaded.ok:
		return
	var town = load("res://scripts/scenes/campaign_town.gd").new()
	var layer := CanvasLayer.new()
	root.add_child(layer)
	town.chapter = loaded.chapter
	town.dialogue_mount = layer.add_child
	root.add_child(town)
	await process_frame
	_check(town._homes.size() == 7 and town._camp_guests.size() == 13, "行营七人常驻，十三人候场")
	var clerk: Dictionary
	for npc: Dictionary in town._present_residents:
		_check(town.grid.units.has(npc.id), npc.name + " 常驻落点")
		if npc.assetId == "npc_quartermaster":
			clerk = npc
	for q: Dictionary in Quests.QUESTS.values():
		_check(town._camp_guests.has(q.npc), "支线可邀请 " + q.title)
	_check(town._markers.icons.get(town._unit_sprites[clerk.id]) == town._markers.QUEST, "书记官提示可接委托")
	var host := preload("res://scripts/scenes/town_cutscene_host.gd").new(town)
	for guest: Dictionary in town._camp_guests.values():
		_check(town._free_cell(guest.home), guest.unit.name + " 会面地点可站立")
		_check(not host._route(town.hero, town.hero.position, guest.home, true).is_empty(), guest.unit.name + " 从出生点可接近")
	town._sync_guests(town._quest_context(), {"messenger": "前线信使"})
	_check(town._homes.has(town._camp_guests.npc_messenger.unit.id), "点卯信使到场")
	town._refresh_markers()
	town.grid.place_unit(town.hero, 15, 21)
	for id in ["04", "13"]:
		town._talk(clerk)
		layer.get_child(0)._choice_list.get_child(0).pressed.emit()
		var dialog = layer.get_child(0)
		var expected := ["04", "13", "dismiss"] if id == "13" else ["04", "13"]
		_check(dialog.model.choices.map(func(c): return c.id) == expected, "第二章只开放家书和河灯，可更换访客")
		dialog.close(id)
		layer.get_child(0).close("cancel")
		_check(town._homes.size() == 8 and town._homes.has(town._camp_guests[Quests.QUESTS[id].npc].unit.id), "邀请 " + id)
	var elder: Dictionary = town._camp_guests.npc_lantern_elder.unit
	town.grid.place_unit(town.hero, elder.position.x + 1, elder.position.y)
	town._talk(elder)
	layer.get_child(0).close("13")
	var offer := layer.get_child(0)
	_check(offer.get_node("%Cancel").visible and offer.get_node("%Confirm").text == "接下委托", "委托确认弹窗")
	offer.get_node("%Cancel").pressed.emit()
	_check(not town._talking and not town._quest_context().records.has("13"), "取消不接取委托")
	town._talk(elder)
	layer.get_child(0).close("13")
	layer.get_child(0).get_node("%Confirm").pressed.emit()
	var receipt := layer.get_child(0)
	_check(receipt.get_node("%Title").text == "已接下《补一盏河灯》" and "灯纸" in receipt.get_node("%Body").text, "接取后展示材料清单")
	receipt.get_node("%Confirm").pressed.emit()
	_check(not town._talking and layer.get_child_count() == 0, "关闭后恢复城镇操作")
	_check(town._homes.size() == 11, "河灯老人、画师和两名供纸人同时到场")
	for asset in ["npc_nun", "npc_merchant", "npc_quartermaster"]:
		var records := {"13": {"state": "active"}}
		Quests.apply(records, 2, asset, "supply", "collect")
		town._sync_guests({"records": records})
		_check(records["13"].paper == asset and town._homes.size() == 9, "任选纸张后只留老人和画师")
		town._refresh_markers()
	for supplier in ["npc_merchant", "npc_painter", "npc_traveling_peddler"]:
		session.town_quest_action(supplier, "supply", "collect")
	session.town_quest_action("npc_lantern_elder", "13", "shelter")
	var leader: String = session.get_profile().roster[0].id
	_check(not session.equip_item(leader, "luckyPendant").ok, "接取及收集材料不提前发奖")
	_check("幸运坠饰 ×1" in session.town_quest_action("npc_lantern_elder", "13", "A") and session.equip_item(leader, "luckyPendant").ok, "A 结局首次发放坠饰")
	_check("幸运坠饰" not in session.town_quest_action("npc_lantern_elder", "13", "B"), "改选另一结局不能重复领取")
	session.unequip_item(leader, "relic")
	_check(town._homes.size() == 7, "完成河灯恢复七人")
	session._state.gold = 500
	session._state.sidequests = {}
	var before: int = session.get_profile().inventory.size()
	_check(session.buy_item("mpPotion", 1).ok and session.get_profile().inventory.size() == before + 1 and session.get_profile().gold == 380, "商店买入")
	_check(session.sell_item("mpPotion", 1).ok and session.get_profile().inventory.size() == before and session.get_profile().gold > 380, "商店卖出")
	town.queue_free()
	layer.queue_free()
	await process_frame
