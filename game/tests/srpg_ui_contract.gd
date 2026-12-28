## srpg_ui_contract.gd — SRPG 界面区域、四档布局（720 为清单附加档）、素材与 action 路由契约
extends SceneTree

const Screen = preload("res://ui/srpg/srpg_screen.gd")
const Assets = preload("res://ui/srpg/srpg_assets.gd")
const Ui = preload("res://ui/srpg/srpg_ui.gd")
const Difficulty = preload("res://scripts/campaign/campaign_difficulty.gd")

var _failures: Array[String] = []
var _characters: Array[String] = ["elwin", "kyle", "liya", "hilde", "seran", "morgan", "enemy_axe", "enemy_lancer", "boss_general"]
var _actions: Array[Dictionary] = []


class ResultSession extends Node:
	func get_profile() -> Dictionary:
		return {"roster": [{"id": "r_5", "characterId": "priest"}, {"id": "r_6", "characterId": "pegasus"}]}

	func get_last_result() -> Dictionary:
		return {"result": "win", "gold": 350, "first_clear": true, "persisted": true,
			"recruits": [{"id": "r_5", "name": "随军司祭"}, {"id": "r_6", "name": "天马斥候"}]}


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
		push_error(message)


func _run() -> void:
	var ui_font := preload("res://assets/fonts/pixel_theme.tres").default_font as FontVariation
	_check(ui_font != null and ui_font.base_font == preload("res://assets/fonts/fusion-pixel-12px-proportional-zh_hans.ttf"), "主题应使用缝合像素字体简体中文版")
	# 与 campaign_ui_contract 相同：隔离 Sfx 的全局按钮 lambda；headless 密集 pressed 会滞留 MP3 playback。
	var sfx := root.get_node_or_null("Sfx")
	if sfx != null and node_added.is_connected(Callable(sfx, "_on_node_added")):
		node_added.disconnect(Callable(sfx, "_on_node_added"))
	var items := preload("res://scripts/campaign/srpg_campaign_adapter.gd")._inventory_model([
		{"id": "hpPotion", "uses": 1}, {"id": "hpPotion", "uses": 2}])
	_check(items.size() == 1 and items[0].total_uses == 3 and items[0].count == 2, "同名物品合并时逐件累加剩余次数")
	var mage := SrpgCampaignAdapter._unit_model({"id": "mage", "classId": "mage", "attackRange": [1, 2],
		"skills": [&"fireball", &"blizzard", &"heal"]}, 0)
	_check(mage.skills.map(func(skill): return skill.element) == ["fire", "ice", "holy"],
		"整备技能保留火球术、暴风雪和治疗术的属性")
	_assert_world_map()
	var assets: Array = Assets.list_ui_assets()
	_check(assets.size() == 137, "SRPG UI asset count = %d, expected 137" % assets.size())
	for file_name: String in assets:
		_check(ResourceLoader.exists(Assets.UI_DIR.path_join(file_name)), "Missing UI asset: %s" % file_name)
	for icon: String in ["icon_swords.png", "icon_flags.png", "icon_hourglass.png", "icon_flame.png", "icon_crystal.png", "icon_shield.png", "icon_potion.png"]:
		_check(icon in assets, "Hard-coded icon absent: %s" % icon)
	for character: String in _characters:
		for kind: String in ["head", "bust"]:
			_check(ResourceLoader.exists(Assets.PORTRAIT_DIR.path_join("%s_%s.png" % [character, kind])), "Missing portrait: %s/%s" % [character, kind])
	var corner_host := Control.new()
	root.add_child(corner_host)
	var corner_flips := {"tl": [false, true], "tr": [true, true], "bl": [false, false], "br": [true, false]}
	for corner_name: String in corner_flips:
		Ui.corner(corner_host, corner_name)
		var corner := corner_host.get_child(corner_host.get_child_count() - 1) as TextureRect
		var expected: Array = corner_flips[corner_name]
		_check(corner.flip_h == expected[0] and corner.flip_v == expected[1], "Wrong corner flip: " + corner_name)
	corner_host.queue_free()
	for viewport: Vector2i in [Vector2i(1024, 640), Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1920, 1080)]:
		root.size = viewport
		var screen := Screen.new()
		screen.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		screen.size = Vector2(viewport)
		root.add_child(screen)
		screen.action_requested.connect(func(action: String, payload: Dictionary) -> void: _actions.append({"action": action, "payload": payload}))
		for id: String in Screen.SCREEN_IDS:
			screen.show_screen(id, _model(id))
			_silence_buttons(screen.get_view(id))
			await process_frame
			await process_frame
			await process_frame
			_check(screen.get_current_screen() == id, "Current screen mismatch: %s" % id)
			var view := screen.get_view(id)
			_check(view != null and view.is_visible_in_tree(), "View not visible: %s @ %s" % [id, viewport])
			if view == null:
				continue
			var bounds := Rect2(Vector2.ZERO, Vector2(viewport))
			_check(bounds.grow(1.0).encloses(view.get_global_rect()), "Root view out of bounds: %s @ %s (%s)" % [id, viewport, view.get_global_rect()])
			if id not in ["battle", "new_adventure", "title"]:
				_assert_footer(view, id, bounds)
			if id != "battle" and viewport.x == 1024:
				for control in view.find_children("*", "Control", true, false):
					if control is Label or control is Button:
						_check(control.get_theme_font("font") == ui_font, id + " 字体不一致 " + str(control.name))
			_assert_scroll_direction(view, id)
			await _assert_regions(view, id, viewport, bounds)
		_stop_audio(screen)
		screen.queue_free()
		await process_frame
	await _assert_phone_actions()
	_actions.clear()
	var routing_screen := Screen.new()
	root.add_child(routing_screen)
	routing_screen.action_requested.connect(func(action: String, payload: Dictionary) -> void: _actions.append({"action": action, "payload": payload}))
	routing_screen.show_screen("title", _model("title"))
	_silence_buttons(routing_screen.get_view("title"))
	await process_frame
	var key := InputEventKey.new()
	key.keycode = KEY_A
	key.pressed = true
	root.push_input(key)
	key.echo = true
	root.push_input(key)
	key.echo = false
	var start := routing_screen.get_view("title").find_child("StartButton", true, false) as Button
	start.disabled = true
	root.push_input(key)
	start.disabled = false
	key.ctrl_pressed = true
	root.push_input(key)
	_check(_actions.size() == 1, "Screen did not forward view action")
	if _actions.size() == 1:
		_check(_actions[0]["action"] == "title.start", "Wrong forwarded action")
		_check(_actions[0]["payload"].get("screen_id") == "title", "Missing screen_id")
	routing_screen.show_screen("prep", _model("prep"))
	_silence_buttons(routing_screen.get_view("prep"))
	await process_frame
	key.ctrl_pressed = false
	var shortcuts := {KEY_X: "prep.skilltree", KEY_S: "prep.shop", KEY_D: "prep.deploy", KEY_A: "prep.launch", KEY_R: "prep.town", KEY_B: "prep.back"}
	for code in shortcuts:
		_actions.clear()
		key.keycode = code
		root.push_input(key)
		_check(_actions.size() == 1 and _actions[0].action == shortcuts[code], "整备指令牌快捷键 " + shortcuts[code])
	var search := routing_screen.get_view("prep").find_child("InventorySearch", true, false) as LineEdit
	search.grab_focus()
	search.edit()
	_actions.clear()
	key.unicode = "a".unicode_at(0)
	key.keycode = KEY_A
	root.push_input(key)
	_check(search.text == "a" and _actions.is_empty(), "背包搜索时不触发出征 %s %s" % [search.text, _actions])
	_stop_audio(routing_screen)
	routing_screen.queue_free()
	await process_frame
	# headless 帧可能零耗时；等过渡 Tween 真正结束再退出，避免退出时持有脚本回调。
	await create_timer(0.25).timeout
	await process_frame
	if sfx != null and not node_added.is_connected(Callable(sfx, "_on_node_added")):
		node_added.connect(Callable(sfx, "_on_node_added"))
	call_deferred("_finish")


func _assert_paper(panel: Control, label: String) -> void:
	var style := panel.get_theme_stylebox("panel") as StyleBoxTexture
	_check(style != null and style.texture == preload("res://assets/ui/backgrounds/kraft_paper.png")
		and panel.mouse_filter == Control.MOUSE_FILTER_IGNORE, "难度纸纹不应拦截操作 " + label)


func _assert_footer(view: Control, id: String, bounds: Rect2) -> void:
	var row: BoxContainer
	for candidate in get_nodes_in_group("action_footer"):
		if view.is_ancestor_of(candidate):
			row = candidate
			break
	_check(row != null and view.is_ancestor_of(row), id + " 缺少底栏")
	if row == null:
		return
	var rect := row.get_global_rect()
	if id == "results":
		bounds = view.find_child("ResultsPanel", true, false).get_global_rect()
	_check(bounds.grow(1).encloses(rect) and rect.position.y > bounds.position.y + bounds.size.y * 0.7, id + " 底栏位置 " + str(rect))
	var description := row.get_child(0) as Control
	if id == "dialogue":
		_check(description.name == &"DialogueSpacer" and description.size.x > 60, "对白底栏左侧留空")
	else:
		_check(description is Label and not description.text.is_empty() and description.size.x > 60, id + " 左侧说明")
	var keys := []
	for child in row.get_children():
		if child is BaseButton and child.visible:
			var key_path := "Art/Key" if child is SrpgCommandTag else "Keycap/Key"
			_check(child.hotkey not in keys and child.get_node(key_path).text == child.hotkey, id + " 快捷键冲突或标注不一致")
			keys.append(child.hotkey)
			_check(child.global_position.x >= description.get_global_rect().end.x, id + " 按钮应在说明右侧")
	_check(not keys.is_empty(), id + " 缺少操作按钮")


func _assert_world_map() -> void:
	var dir := "user://world_map_contract"
	DirAccess.make_dir_recursive_absolute(dir.path_join("campaign"))
	var path := dir.path_join("campaign/world_map.png")
	Image.create(160, 90, false, Image.FORMAT_RGB8).save_png(path)
	var points := [
		{"text": "渡口", "x": 0.3, "y": 0.62, "mapId": "river"},
		{"text": "守城", "x": 0.3, "y": 0.62, "mapId": "fort"},
		{"text": "营地", "x": 0.9, "y": 0.5, "mapId": ""},
	]
	var world := preload("res://scripts/campaign/campaign_world_map.gd").read({
		"version_dir": dir, "campaign_document": {"worldMap": {"sha256": "test", "points": points}},
		"manifest": {"files": [{"path": "campaign/world_map.png", "sha256": "test"}],
			"levels": [{"id": "b1", "mapId": "river"}, {"id": "b2", "mapId": "fort"}]}})
	var data := _model("worldmap")
	data.world_map = world
	data.chapters.append({"id": "b2", "name": "锁定", "unlocked": false})
	var view := preload("res://ui/srpg/views/srpg_worldmap_view.gd").new()
	root.add_child(view)
	var events := []
	view.action_requested.connect(func(action, payload): events.append([action, payload.chapter_id]))
	view.set_model(data)
	var board := view._topology
	board.set_anchors_preset(Control.PRESET_TOP_LEFT)
	board.size = Vector2(800, 600)
	board._layout_nodes()
	_check(board._map_rect == Rect2(0, 75, 800, 450), "底图应等比居中")
	_check(board._markers.size() == 3, "世界地图应显示全部标注")
	if board._markers.size() == 3:
		var first: Button = board._markers[0].button
		var locked: Button = board._markers[1].button
		_check(first.text.is_empty() and not board._place_name.visible and not first.disabled and locked.disabled and board._markers[2].button.disabled, "按关联和解锁状态启用标注")
		_check(not first.get_rect().intersects(locked.get_rect()), "同一位置的标牌应错开")
		first.mouse_entered.emit()
		_check(board._place_name.visible and board._place_name.text == "渡口", "悬停显示地名")
		first.mouse_exited.emit()
		_check(not board._place_name.visible, "移开隐藏地名")
		first.mouse_entered.emit()
		_check(first.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND and not board._travel.target.is_empty(), "悬停应显示路线与手形光标")
		var start: Vector2 = board._travel.actor
		first.pressed.emit()
		board._travel._process(0.18)
		_check(board._travel.moving and board._travel.actor != start and board._travel._sprite.texture != null and events.is_empty(), "角色应沿路线行走且不直接出击")
		board._travel._process(2.0)
		_check(board._travel.actor == Vector2(0.3, 0.62) and is_instance_valid(board._brief) and events.is_empty(), "抵达后应先展示简报")
		if is_instance_valid(board._brief):
			_check(board._brief.find_child("ModalMessage", true, false).text.contains("区域简报"), "弹窗展示关卡简介")
			board._brief.close("cancel")
			_check(events.is_empty(), "取消应留在地图")
			first.pressed.emit()
			board._brief.find_child("Action_enter", true, false).pressed.emit()
			_check(events == [["map.enter", "b1"]], "确认后才进入关卡")
	view.free()
	var preview := preload("res://scenes/WorldMap.tscn").instantiate()
	preview.start_preview({"path": path, "points": points, "chapters": [
		{"id": "b1", "mapId": "river", "name": "渡口", "path": "level-0.json"}]})
	_check(preview._markers.size() == 3 and not preview._markers[0].button.disabled
		and preview._markers[1].button.disabled, "独立场景无需战役存档即可预览有效关卡")
	preview.free()
	var travel := preload("res://scripts/scenes/world_map_travel.gd").new()
	root.add_child(travel)
	var start := {"position": Vector2(0.1, 0.2), "key": "a", "routes": [
		{"to": "b", "via": [{"x": 0.2, "y": 0.3}, {"x": 0.3, "y": 0.4}]}]}
	var end := {"position": Vector2(0.4, 0.5), "key": "b"}
	travel.setup(start, [{"point": start}, {"point": end}], false)
	travel.resize_map(Rect2(0, 0, 1000, 500))
	travel.travel({"point": end})
	_check(travel._curve.point_count == 4 and travel._curve.get_point_position(1) == Vector2(200, 150), "行走应经过自定义途经点")
	travel._process(1.7)
	_check(travel.moving, "长路线应降低行走速度")
	_check(travel._sprite.texture == FreeCharacterSheet.atlas_cell(&"hero", 8, int(travel._time * 10) % 6) and travel._sprite.flip_h, "向右移动使用镜像侧面帧")
	travel.resize_map(Rect2(0, 0, 800, 400))
	travel._process(2.0)
	travel.hover({"point": start})
	_check(travel.actor == end.position and travel._curve.get_point_position(1).is_equal_approx(Vector2(240, 160)), "反向行走应倒序通过控制点")
	travel.travel({"point": start})
	travel._process(0.2)
	_check(travel._sprite.texture == FreeCharacterSheet.atlas_cell(&"hero", 8, int(travel._time * 10) % 6) and not travel._sprite.flip_h, "向左移动使用原始侧面帧")
	travel._process(4.0)
	travel.travel({"point": {"position": Vector2(0.1, 0.8), "key": "c"}})
	travel._process(0.1)
	_check(travel._sprite.texture == FreeCharacterSheet.atlas_cell(&"hero", 8, int(travel._time * 10) % 6), "纵向路线也只能使用侧面行走帧")
	travel.free()
	DirAccess.remove_absolute(path)


func _finish() -> void:
	if _failures.is_empty():
		print("SRPG_UI_CONTRACT PASS: %d screens × 4 sizes; mobile reflow and rotation; named bounds; scrolling; 16-unit horizontal scrolling; forecast skill slots; 137 UI + 18 portraits; prep.equip/action routing" % Screen.SCREEN_IDS.size())
		quit(0)
	else:
		print("SRPG_UI_CONTRACT FAIL: %d failures" % _failures.size())
		quit(1)


func _assert_regions(view: Control, id: String, viewport: Vector2i, bounds: Rect2) -> void:
	var label := "%s @ %s" % [id, viewport]
	match id:
		"title":
			var menu := _assert_inside(view, "MenuPanel", bounds, label)
			var dial := _assert_inside(view, "Astrolabe", bounds, label)
			var crest := _assert_inside(view, "Crest", bounds, label)
			if menu and dial and crest:
				_check(not menu.get_global_rect().intersects(dial.get_global_rect()), "主菜单与星盘分栏 " + label)
				for circle_name in ["Circle", "Circle2"]:
					var circle := dial.get_node(circle_name) as TextureRect
					var center := circle.get_global_transform() * circle.pivot_offset
					_check(center.distance_to(crest.get_global_rect().get_center()) < 2, "星盘与徽记同心 " + label)
			_assert_inside(view, "TitleMenu", bounds, label)
			var status := _assert_inside(view, "Status", bounds, label)
			if menu and status:
				var panel := menu.get_global_rect()
				var bottom := panel.end.y
				var keys := []
				for button_name in ["StartButton", "ContinueButton", "TitleSavesButton", "TitleStudioProjectsButton", "TitleSettingsButton"]:
					var button := _assert_inside(view, button_name, bounds, label)
					if button == null:
						continue
					var rect := button.get_global_rect()
					_check(rect.position.x >= panel.position.x and rect.end.x <= panel.end.x and rect.position.y >= bottom, "菜单应在标题下方依次排列 " + label)
					bottom = rect.end.y
					keys.append(button.get_node("Keycap/Key").text)
				_check(keys == ["A", "X", "L", "P", "S"], "标题快捷键 " + label)
				_check(absf((panel.position.y + bottom) * 0.5 - bounds.get_center().y) <= 1.0, "标题和菜单整体垂直居中 " + label)
				_check(bottom <= status.global_position.y and not status.text.is_empty(), "菜单不遮挡底部提示 " + label)
		"new_adventure":
			var cards := _assert_inside(view, "AdventureDifficultyCards", bounds, label)
			var detail := _assert_inside(view, "DifficultyDetails", bounds, label)
			var confirm := _assert_inside(view, "CreateAdventureButton", bounds, label)
			_assert_inside(view, "CustomDifficultyButton", bounds, label)
			if cards != null and detail != null and confirm != null:
				_check(cards.get_child_count() == 3, "Difficulty must show three cards: " + label)
				_assert_paper(detail.get_parent(), label)
				var baseline := cards.get_global_rect().end.y
				var common_top := -1.0
				for preset_id in ["squire", "regular", "veteran"]:
					var card := _assert_inside(view, "Difficulty_" + preset_id, bounds, label) as Button
					if card == null:
						continue
					_assert_paper(card.get_node("CardPaper"), label)
					var rect := card.get_global_rect()
					_check(absf(rect.end.y - baseline) <= 1.0, "Difficulty cards should share a baseline: " + label)
					_check(card.tooltip_text != "" and card.get_child_count() >= 2, "Difficulty card lost its emblem or ribbon")
					if preset_id == "squire":
						common_top = rect.position.y
					elif preset_id == "regular":
						_check(card.button_pressed and rect.position.y < common_top, "Recommended card should be selected and raised")
					else:
						_check(not card.button_pressed and is_equal_approx(rect.position.y, common_top), "Unselected card misaligned: " + label)
				_check(confirm.get_global_rect().position.y >= detail.get_global_rect().end.y, "Difficulty footer should be below details")
		"saves":
			_assert_inside(view, "SaveSlotsScroll", bounds, label)
			_assert_inside(view, "SaveSlot_profile_1", bounds, label)
			_assert_inside(view, "LoadSaveButton", bounds, label)
		"settings":
			_assert_inside(view, "SettingsBoard", bounds, label)
			var tab := _assert_inside(view, "SettingsTab_sound", bounds, label) as SrpgButton
			_check(tab != null and tab.skin == &"SrpgTabActive", "设置高亮当前页签 " + label)
			_assert_inside(view, "Volume_music_volume", bounds, label)
			_assert_inside(view, "Setting_music_volume_next", bounds, label)
		"worldmap":
			var detail := _assert_inside(view, "ChapterDetail", bounds, label)
			if detail != null:
				var frame := detail.get_theme_stylebox("panel", "SrpgPanel") as StyleBoxTexture
				_check(frame != null and is_equal_approx(frame.texture_margin_left, 30.0), "Chapter frame border differs from prototype: " + label)
				var facts := detail.find_child("ChapterFacts", true, false) as GridContainer
				_check(facts != null and facts.columns == 2 and facts.get_child_count() == 4, "Chapter fact cards missing: " + label)
			await _scroll_to_end(detail)
			_assert_inside(view, "EnterChapterButton", bounds, label)
		"shop":
			var catalog := _assert_inside(view, "ShopCatalog", bounds, label)
			var keeper := _assert_inside(view, "ShopKeeper", bounds, label) as TextureRect
			var commands := _assert_inside(view, "ShopCommands", bounds, label)
			var inspector := _assert_inside(view, "ShopDetails", bounds, label)
			_assert_inside(view, "ShopFunds", bounds, label)
			if catalog != null and keeper != null and inspector != null and commands != null:
				_check(keeper.texture != null and keeper.texture == Assets.portrait("res://assets/characters/busts/mystery_merchant.webp", true), "商店应显示神秘商店店主")
				var overlap := keeper.get_global_rect().end.y - inspector.global_position.y
				_check(overlap >= 0 and overlap <= 4, "店主立绘贴紧详情框 " + label)
				_check(commands.global_position.y >= inspector.get_global_rect().end.y, "商店操作应在详情下方")
				_check(inspector.get_global_rect().position.y >= catalog.get_global_rect().end.y, "Shop details should sit below the shelf")
				_assert_inside(view, "ShopBuy", commands.get_global_rect(), label)
				_assert_inside(view, "ShopSell", commands.get_global_rect(), label)
				_assert_inside(view, "ShopItemIcon", inspector.get_global_rect(), label)
				_assert_inside(view, "ShopBuyBalance", inspector.get_global_rect(), label)
				_assert_inside(view, "ShopSellBalance", inspector.get_global_rect(), label)
				_assert_inside(view, "ShopTabs", catalog.get_global_rect(), label)
			await _scroll_to_end(catalog)
			_assert_inside(view, "ShopItem_item_15", _scroll_rect(catalog), label)
		"prep":
			var header := view.find_child("Frame", true, false) as Control
			var backdrop := header.get_node("PrepHeaderHeading") as Label
			_check(not header.has_node("Border") and backdrop.scene_file_path == "res://ui/layouts/gradient_heading.tscn"
				and backdrop.get_theme_stylebox("normal") == preload("res://ui/layouts/prep_heading_silver.tres")
				and backdrop.text.is_empty() and backdrop.get_global_rect() == header.get_global_rect(),
				"整备页头无边框，银灰渐变铺满页头 " + label)
			var inner := header.get_global_rect().grow(-12)
			var banner := _assert_inside(view, "Banner04", inner, label) as TextureRect
			_check(banner.size.x == banner.size.y and banner.stretch_mode == TextureRect.STRETCH_SCALE, "整备徽记铺满正方形区域")
			var chapter := _assert_inside(view, "Chapter", inner, label)
			var stars := _assert_inside(view, "SkillTreeButton", inner, label)
			var shop := _assert_inside(view, "ShopButton", inner, label)
			_check(chapter.get_global_rect().end.x < stars.global_position.x
				and stars.get_global_rect().end.x < shop.global_position.x
				and absf(shop.get_global_rect().end.x - inner.end.x) <= 1
				and stars.get("hotkey") == "X" and shop.get("hotkey") == "S", "整备右上角依次显示星盘和商店 " + label)
			var compact := root.size.x < 1200 or root.size.y < 720
			for tag in [stars, shop]:
				var symbol := tag.get_node("Art/Symbol") as TextureRect
				_check(tag is SrpgCommandTag and symbol.is_visible_in_tree()
					and symbol.scale == Vector2.ONE and tag.size.x == (108 if compact else 144)
					and not tag.get_node("Art/Key").visible, "顶部使用图标指令牌 " + label)
			var footer := _assert_inside(view, "ActionFooter", bounds, label)
			for button_name in ["Back", "PrepTownButton", "PrepDeployButton", "PrepLaunchButton"]:
				var tag := _assert_inside(view, button_name, footer.get_global_rect(), label)
				_check(tag is SrpgCommandTag and tag.get_node("Art/Key").is_visible_in_tree()
					and tag.size.x == (126 if compact else 144)
					and tag.get_node("Art/Key").text == tag.get("hotkey"), "底部使用字母指令牌 " + label)
			for tag: SrpgCommandTag in view.find_children("*", "SrpgCommandTag", true, false):
				var caption := tag.get_node("Art/Caption") as Label
				_check(caption.get_theme_font("font").get_string_size(caption.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
					caption.get_theme_font_size("font_size")).x <= caption.size.x, "指令牌文字完整显示 " + caption.text)
			var roster := _assert_inside(view, "PrepRoster", bounds, label)
			_check(not roster.has_node("Border2") and roster.has_node("Background2"), "出击名单保留底纹并移除外框 " + label)
			var detail := _assert_inside(view, "PrepDetail", bounds, label)
			var inspector := _assert_inside(view, "PrepInspector", bounds, label)
			_check(detail.get_global_rect().end.x <= inspector.global_position.x, "整备中栏与右栏不重叠")
			for field in ["PrepPortrait", "PrepName", "PrepClass", "PrepHp", "PrepHpBar", "PrepMp", "PrepMpBar"]:
				_assert_inside(inspector, field, inspector.get_global_rect(), label)
			var frame := inspector.get_node("%PrepPortrait") as TextureRect
			_check(frame.size.x >= 76 and frame.size.x == frame.size.y and frame.texture.resource_path.ends_with("star_moon_c1.png"), "右栏等比展示 C1 圆框")
			_check(frame.get_node("Portrait").texture == Assets.portrait("elwin"), "右栏角色头像")
			var profile := inspector.get_node("%Profile") as VBoxContainer
			var divider := profile.get_node("PortraitDivider") as TextureRect
			_check(is_equal_approx(frame.global_position.y, profile.global_position.y)
				and divider.global_position.y - frame.get_global_rect().end.y <= 9, "头像靠顶，分隔线紧跟圆框")
			for bar_name in ["%PrepHpBar", "%PrepMpBar"]:
				var meter := inspector.get_node(bar_name) as ProgressBar
				var rim := meter.get_node("Accent") as NinePatchRect
				var slot := meter.get_parent() as MarginContainer
				_check(rim.texture.resource_path.ends_with("lily_b2.webp") and not rim.draw_center
					and meter.get_theme_stylebox("background") is StyleBoxEmpty
					and rim.get_global_rect() == slot.get_global_rect()
					and meter.get_rect() == Rect2(18, 5, slot.size.x - 36, 18)
					and meter.get_rect().position.x < rim.patch_margin_left * rim.scale.x, "红蓝条延伸到 B2 两端花饰下方 " + bar_name)
			var border := _assert_inside(detail, "PrepTabBorder", detail.get_global_rect(), label)
			_check(border.size.x == detail.get_node("%Tabs").size.x and border.get_node("Accent").texture.resource_path.ends_with("lattice_a2.png"), "整备页签下方通栏平铺 A2 花纹")
			_check(inspector.get_node("%PrepHpBar").value == 13 and inspector.get_node("%PrepHpBar").max_value == 20
				and inspector.get_node("%PrepMpBar").value == 0 and inspector.get_node("%PrepMpBar").max_value == 8, "右栏显示实际生命和已耗尽的法力")
			var ranks := _assert_inside(inspector, "PrepWeaponRanks", inspector.get_global_rect(), label)
			var main_rank := _assert_inside(ranks, "Primary", ranks.get_global_rect(), label)
			var other_rank := _assert_inside(ranks, "Secondary", ranks.get_global_rect(), label)
			_check(ranks.global_position.y >= inspector.get_node("%PrepMpBar").get_global_rect().end.y
				and main_rank.position.y == other_rank.position.y and main_rank.get_rect().end.x <= other_rank.position.x
				and absf(main_rank.size.x - other_rank.size.x) <= 1, "武器等级在法力条下分两列")
			_check(main_rank.get_node("Row/Icon").texture.resource_path.ends_with("/lance.svg")
				and main_rank.get_node("Row/Values/Level").text == "Lv.1"
				and other_rank.get_node("Row/Icon").texture.resource_path.ends_with("/bow.svg")
				and other_rank.get_node("Row/Values/Level").text == "Lv.3", "武器等级优先主武器及熟练度最高的其他类型")
			var seen := {}
			for cell in ranks.get_children():
				var icon := cell.get_node("Row/Icon") as TextureRect
				var kind := StringName(icon.texture.resource_path.get_file().get_basename())
				var bar := cell.get_node("Row/Values/Mastery") as ProgressBar
				seen[kind] = true
				var expected := int({&"lance": 10, &"sword": 29, &"bow": 30}.get(kind, 0))
				_check(cell.is_visible_in_tree() and ranks.get_global_rect().encloses(cell.get_global_rect())
					and icon.position.x == 0 and icon.get_global_rect().end.x < bar.global_position.x
					and bar.size.x >= 24 and cell.get_global_rect().encloses(bar.get_global_rect())
					and not bar.show_percentage and bar.value == expected and bar.max_value == WeaponData.MAX_MASTERY,
					"武器图标靠左，等级下方显示熟练度条 " + kind)
			_check(Enums.WEAPON_TYPES.all(func(kind): return seen.has(kind)), "整备显示全部武器类型")
			_check(view.find_child("PrepPartyMp", true, false) == null, "备战页不显示小队法力池")
			var item_detail := _assert_inside(view, "ItemDetail", detail.get_global_rect(), label)
			_check(item_detail.get_node("Row/Body/Heading").text == "契约补给·00 · ×2", "物品详情只显示名称和持有数量")
			var face := _assert_inside(view, "PrepRosterPreview_u0", _scroll_rect(roster), label) as TextureRect
			_check(face != null and face.texture == Assets.portrait("elwin"), "无表情表时回退到角色头像")
			var unit_row := roster.find_child("PrepUnit_u0", true, false) as Button
			var job_icon := _assert_inside(roster, "PrepProfession_u0", _scroll_rect(roster), label) as TextureRect
			_check(job_icon.texture == ProfessionVisual.profession_icon(&"knight")
				and job_icon.size.x >= 48 and job_icon.self_modulate.a < 0.6
				and job_icon.global_position.x >= face.get_parent().get_global_rect().end.x
				and unit_row.get_global_rect().encloses(job_icon.get_global_rect())
				and absf(job_icon.get_global_rect().get_center().y - unit_row.get_global_rect().get_center().y) <= 0.5,
				"职业徽记靠右淡化，垂直居中且完整显示")
			await _scroll_to_end(roster)
			var last_row := _assert_inside(roster, "PrepUnit_u11", _scroll_rect(roster), label)
			_assert_inside(last_row, "PrepProfession_u11", last_row.get_global_rect(), label)
			_first_scroll(roster).scroll_vertical = 0
			_check(view.find_child("Tabs", true, false).get_child_count() == 3
				and detail.has_node("%Tabs/warehouse") and view.find_child("wardrobe", true, false) == null,
				"整备展示单位、背包和仓库")
			_check(view.find_child("promotions", true, false) == null, "整备不再提供进化页签")
			_check(view.find_child("DeployCheck_u0", true, false) == null, "Prep roster must not offer a per-unit deploy toggle (all-out sortie): " + label)
			var grid := view.find_child("PrepInventoryGrid", true, false) as GridContainer
			var bag := _assert_inside(detail, "PrepInventory", detail.get_global_rect(), label)
			for heading_name in ["RosterHeading", "EquipmentHeading"]:
				_check_prep_heading(view, heading_name, label)
			var items_scroll := _assert_inside(bag, "InventoryScroll", bag.get_global_rect(), label) as ScrollContainer
			var equipment_scroll := _assert_inside(bag, "EquipmentScroll", bag.get_global_rect(), label) as ScrollContainer
			var stage := _assert_inside(bag, "OutfitStage", bag.get_global_rect(), label)
			var switch := _assert_inside(stage, "SwitchOutfit", stage.get_global_rect(), label) as Button
			_check(stage.get_global_rect().end.y <= equipment_scroll.global_position.y and switch.icon != null
				and switch.position.x > stage.size.x / 2 and switch.position.y < 8, "装备上方小人右上角可切换外观 " + label)
			var search := _assert_inside(bag, "InventorySearch", bag.get_global_rect(), label) as LineEdit
			var category := _assert_inside(bag, "InventoryFilter", bag.get_global_rect(), label) as OptionButton
			_check(items_scroll.get_global_rect().end.x < equipment_scroll.global_position.x
				and absf(items_scroll.size.x - 2 * equipment_scroll.size.x) <= 12
				and search.size.x >= 85 and search.get_global_rect().end.y <= items_scroll.global_position.y
				and category.get_global_rect().end.x <= search.global_position.x, "背包左侧搜索与物品，右侧装备 " + label)
			_check(grid != null, "Prep inventory must render a grid: " + label)
			if grid != null and items_scroll != null:
				_check(grid.get_child_count() == 10, "Inventory grid must hold 10 entries: " + label)
				_check(grid.columns >= 2 and grid.columns <= 6, "Inventory columns out of range: %d (%s)" % [grid.columns, label])
				_check(grid.get_global_rect().end.x <= items_scroll.get_global_rect().end.x + 1.0,
					"Inventory grid must not overflow the detail scroll: " + label)
				var tile := _assert_inside(view, "SelectEntry_item_0", items_scroll.get_global_rect(), label)
				_check(tile.tooltip_text.get_slice("\n", 0) == "契约补给·00 · ×2", "悬停标题只显示名称和持有数量")
				_check(tile.size.x == tile.size.y and tile.get_node("StackCount").text == "×2",
					"背包采用方格并标明持有数量 " + label)
				var art := _assert_inside(tile, "ItemIcon", tile.get_global_rect(), label)
				var amount := _assert_inside(tile, "StackCount", tile.get_global_rect(), label) as Label
				_check(art.get_global_rect().get_center().is_equal_approx(tile.get_global_rect().get_center()),
					"物品图标在格内居中 " + label)
				_check(amount.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT and amount.vertical_alignment == VERTICAL_ALIGNMENT_BOTTOM
					and (tile.get_global_rect().end - amount.get_global_rect().end).is_equal_approx(Vector2(5, 3)),
					"物品数量贴齐格子右下角 " + label)
				var last_cell := grid.get_child(grid.get_child_count() - 1) as Control
				if last_cell != null:
					items_scroll.ensure_control_visible(last_cell)
					await process_frame
					await process_frame
					_assert_inside(view, "SelectEntry_item_9", items_scroll.get_global_rect(), label)
			var slot := view.find_child("PrepSlot_weapon", true, false) as Button
			_assert_inside(view, "PrepSlot_weapon", equipment_scroll.get_global_rect(), label)
			_assert_inside(view, "PrepSlotIcon_weapon", equipment_scroll.get_global_rect(), label)
			_check(bag.get_node("%EquipmentSlots").get_child_count() == 4, "右栏显示四个装备槽")
			equipment_scroll.ensure_control_visible(view.find_child("PrepSlot_relic", true, false))
			await process_frame
			await process_frame
			_assert_inside(view, "PrepSlot_relic", equipment_scroll.get_global_rect(), label)
			equipment_scroll.scroll_vertical = 0
			if viewport == Vector2i(1024, 640):
				category.select(2)
				category.item_selected.emit(2)
				_check(grid.get_child_count() == 5 and item_detail.get_node("Row/Body/Heading").text == "个人背包 · 5 种物品", "分类筛选后清除隐藏物品详情")
				search.grab_focus()
				search.text = " 03 "
				search.text_changed.emit(search.text)
				_check(grid.get_child_count() == 1 and grid.has_node("SelectEntry_item_3") and search.has_focus(), "搜索名称与分类同时生效且保留输入焦点")
				await process_frame
				await process_frame
				var only_item := grid.get_child(0) as Control
				_check(only_item.size.x == only_item.size.y, "单个搜索结果保持方格")
				search.text = "02"
				search.text_changed.emit(search.text)
				_check(grid.get_child_count() == 0 and bag.get_node("%InventoryEmpty").is_visible_in_tree()
					and slot.is_visible_in_tree(), "无匹配物品时仍可换装")
				category.select(0)
				category.item_selected.emit(0)
				_check(grid.has_node("SelectEntry_item_2"), "切换分类保留搜索")
				search.text = "恢复生命"
				search.text_changed.emit(search.text)
				_check(grid.get_child_count() == 9 and not grid.has_node("SelectEntry_item_0"), "搜索物品效果")
				search.clear()
				search.text_changed.emit("")
				search.release_focus()
				await process_frame
				await process_frame
				_check(grid.get_child_count() == 10 and items_scroll.scroll_vertical == 0
					and item_detail.get_node("Row/Body/Heading").text == "契约补给·00 · ×2", "清空搜索恢复列表与所选物品详情")
				var first_cell := view.find_child("SelectEntry_item_0", true, false) as Control
				if first_cell != null:
					_actions.clear()
					# headless Dummy 音频驱动退出时可能滞留 MP3 playback；本契约只验证真实 pressed 路由，不播放音效。
					if first_cell is PixelButton:
						first_cell.click_sfx_enabled = false
					first_cell.emit_signal("pressed")
					_check(_actions.size() == 1 and _actions[0]["action"] == "prep.select_entry"
						and _actions[0]["payload"].get("entry_id") == "item_0", "Inventory cell emitted the wrong action")
				if slot != null:
					slot.pressed.emit()
					await process_frame
					var panel := _assert_inside(view, "PrepEquipPickerPanel", bounds, label)
					_assert_inside(view, "PrepPickerScroll", panel.get_global_rect() if panel != null else bounds, label)
					var pick := view.find_child("PrepPick_eq_long", true, false) as Button
					var change := pick.find_child("EquipmentChanges", true, false) as Label
					_check(change != null and change.text.contains("力量 +3") and change.text.contains("防御 -2"), "换装同时预览新增与失去的属性")
					_check(pick != null and not pick.disabled, "Weapon picker must offer the equippable entry: " + label)
					if pick != null:
						var picker_scroll := view.find_child("PrepPickerScroll", true, false) as ScrollContainer
						if picker_scroll != null:
							picker_scroll.ensure_control_visible(pick)
							await process_frame
						_actions.clear()
						if pick is PixelButton:
							pick.click_sfx_enabled = false
						pick.emit_signal("pressed")
						_check(_actions.size() == 1, "Real equipment row did not emit")
						if _actions.size() == 1:
							_check(_actions[0]["action"] == "prep.equip", "Real equipment row wrong action")
							_check(_actions[0]["payload"].get("entry_id") == "eq_long", "prep.equip missing entry_id")
							_check(not _actions[0]["payload"].has("item_id"), "prep.equip still has legacy item_id")
						await process_frame
						_check(view.find_child("PrepEquipPickerPanel", true, false) == null, "Picker must close after the equip request: " + label)
			var tabs := detail.get_node("%Tabs")
			var silver := preload("res://ui/layouts/prep_heading_silver.tres")
			var purple: StyleBox = tabs.get_node("inventory/Heading").get_theme_stylebox("normal")
			_check(purple != silver and tabs.get_node("units/Heading").get_theme_stylebox("normal") == silver,
				"进入背包时单位页签为浅灰色 " + label)
			tabs.get_node("warehouse").pressed.emit()
			await process_frame
			await process_frame
			var warehouse := _assert_inside(detail, "PrepWarehouse", detail.get_global_rect(), label)
			var stock := _assert_inside(warehouse, "StockScroll", warehouse.get_global_rect(), label)
			var stock_grid := warehouse.get_node("%StockList") as PixelGrid
			_check(not warehouse.get_node("Details").visible and stock.size.x == warehouse.size.x, "未选择时网格占满仓库 " + label)
			stock_grid.get_child(0).pressed.emit()
			await process_frame
			await process_frame
			var details := _assert_inside(warehouse, "Details", warehouse.get_global_rect(), label)
			_check(stock_grid.get_child_count() == 10 and warehouse.get_node("%Discard").get_global_rect().end.y == details.get_global_rect().end.y
				and stock.get_global_rect().end.x < details.global_position.x
				and not bag.visible and tabs.get_node("warehouse/Heading").get_theme_stylebox("normal") == purple,
				"仓库左列物品，右列详情，独立于背包筛选 " + label)
			tabs.get_node("units").pressed.emit()
			await process_frame
			await process_frame
			_check(tabs.get_node("units/Heading").get_theme_stylebox("normal") == purple
				and tabs.get_node("inventory/Heading").get_theme_stylebox("normal") == silver,
				"点击单位后紫色渐变跟随内容切换 " + label)
			for heading_name in ["StatsHeading", "SkillsHeading"]:
				_check_prep_heading(view, heading_name, label)
				var heading := view.find_child(heading_name, true, false) as Label
				var heading_icon := heading.find_child("HeadingIcon", true, false) as TextureRect
				var icon_file := "icon_shield.png" if heading_name == "StatsHeading" else "icon_flame.png"
				_check(heading_icon != null and heading_icon.texture == Assets.ui_texture(icon_file)
					and heading_icon.global_position.x == heading.global_position.x + 8
					and heading_icon.get_global_rect().get_center().y == heading.get_global_rect().get_center().y,
					heading_name + " 标题图标左对齐并垂直居中 " + label)
			var detail_scroll := _first_scroll(detail)
			_check(not bag.visible and detail_scroll.is_visible_in_tree(), "切换单位页隐藏背包工具栏")
			var grades := {"hp": "D", "mp": "D", "str": "A", "mag": "E", "skl": "D", "spd": "C", "luk": "B", "def": "A", "res": "S", "mov": "C"}
			for key in grades:
				var cell := view.find_child("PrepStat_" + key, true, false) as Control
				var badge := cell.find_child("Grade", true, false) as TextureRect
				_check(badge.tooltip_text.ends_with(grades[key] + " 级"), "按装备后总值评级 " + key)
				_check(cell.get_global_rect().encloses(badge.get_global_rect()) and
					cell.get_global_rect().end.x <= detail_scroll.get_global_rect().end.x + 1, "属性评级未被裁切 " + label + key)
			var hp_bonus := view.find_child("PrepStat_hp", true, false).find_child("Bonus", true, false) as Label
			_check(hp_bonus.text == "+2" and hp_bonus.get_tooltip() == "契约盾　生命 +1  力量 +1\n契约遗物　生命 +1",
				"生命加成只列出影响生命的装备及各自全部属性")
			if viewport == Vector2i(1024, 640):
				var motion := InputEventMouseMotion.new()
				motion.position = hp_bonus.get_global_rect().get_center()
				root.push_input(motion, true)
				_check(root.gui_get_hovered_control() == hp_bonus, "鼠标可悬停在绿色装备加成上")
				motion.position = Vector2.ZERO
				root.push_input(motion, true)
				_check(root.gui_get_hovered_control() != hp_bonus, "移开鼠标后结束加成悬停")
			var guard_row := view.find_child("PrepSkillRow_guard", true, false) as Control
			if guard_row != null and detail_scroll != null:
				detail_scroll.ensure_control_visible(guard_row)
				await process_frame
				await process_frame
			var flame_row := _assert_inside(view, "PrepSkillRow_flame", _scroll_rect(detail), label)
			_assert_inside(view, "PrepSkillRow_guard", _scroll_rect(detail), label)
			var element := _assert_inside(flame_row, "SkillElement", flame_row.get_global_rect(), label) as TextureRect
			_check(element.tooltip_text == "火属性" and (element.texture as AtlasTexture).region.position.x == 32
				and flame_row.get_global_rect().end.x - element.get_global_rect().end.x <= 10
				and element.global_position.y - flame_row.global_position.y <= 10
				and guard_row.find_child("SkillElement", true, false) == null, "技能右上角显示对应属性，缺失时留空 " + label)
			_check(flame_row.global_position.y == guard_row.global_position.y
				and flame_row.get_global_rect().end.x < guard_row.global_position.x
				and absf(flame_row.size.x - guard_row.size.x) <= 1, "技能卡每行两列等宽 " + label)
			for skill_label: Label in guard_row.find_children("*", "Label", true, false):
				_check(guard_row.get_global_rect().encloses(skill_label.get_global_rect()), "技能文字未溢出 " + label)
		"skilltree":
			var graph := _assert_inside(view, "SkillGraph", bounds, label) as SrpgSkillGraph
			if graph != null:
				_check(not is_equal_approx(graph.size.x, graph.size.y), "Skill graph test requires a non-square area: " + label)
				var left := graph.get_node_center("n1")
				var right := graph.get_node_center("n2")
				var center := Vector2(graph.size.x * 0.5, graph.size.y * 0.92)
				_check(is_equal_approx(center.distance_to(left), center.distance_to(right)), "Equal-ring nodes have unequal pixel radii: " + label)
				for point: Vector2 in [left, right]:
					_check(Rect2(Vector2.ZERO, graph.size).has_point(point), "Skill node center out of graph: " + label)
				var endpoints := graph.get_link_endpoints({"from": "n1", "to": "n2", "kind": "arc"})
				_check(endpoints.size() == 2 and endpoints[0] == left and endpoints[1] == right, "Arc endpoints differ from node centers: " + label)
				var button := graph.get_node("SkillNode_n2") as SrpgButton
				button.click_sfx_enabled = false
				button.pressed.emit()
				await process_frame
				_check(graph._path.has("n0") and graph._path.has("n1") and graph._path.has("n2"), "选中路径覆盖直线与弧线")
				_check(view.find_child("SkillState", true, false).text == "未解锁", "节点状态中文显示")
				_assert_inside(view, "SkillTitle", bounds, label)
		"dialogue":
			var panel := _assert_inside(view, "DialoguePanel", bounds, label)
			_assert_inside(view, "DialogueLeftPortrait", bounds, label)
			_assert_inside(view, "DialogueRightPortrait", bounds, label)
			var panel_bounds := panel.get_global_rect() if panel != null else bounds
			var scroll := _assert_inside(view, "DialogueTextScroll", panel_bounds, label) as ScrollContainer
			var controls := _assert_inside(view, "DialogueControls", panel_bounds, label)
			if controls != null:
				_assert_inside(controls, "DialogueAdvance", controls.get_global_rect(), label)
			var heading := view.find_child("DialogueHeading", true, false) as Label
			var body := view.find_child("DialogueText", true, false) as Label
			_check(heading != null and heading.get_theme_font_size("font_size") == 24, "Dialogue heading font size: " + label)
			_check(body != null and body.get_theme_font_size("font_size") == 24, "Dialogue body font size: " + label)
			if scroll != null and controls != null:
				_check(scroll.size.y >= 80 and scroll.get_global_rect().end.y <= controls.get_global_rect().position.y,
					"Dialogue body has no usable scroll area: " + label)
				var footer_rect := controls.get_global_rect()
				var wheel := InputEventMouseButton.new()
				wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
				wheel.pressed = true
				wheel.position = scroll.get_global_rect().get_center()
				root.push_input(wheel, true)
				await process_frame
				_check(scroll.scroll_vertical > 0, "Mouse wheel did not scroll dialogue: " + label)
				await _scroll_to_end(panel)
				var bar := scroll.get_v_scroll_bar()
				_check(absf(bar.value - (bar.max_value - bar.page)) < 1.0, "Dialogue could not reach last text: " + label)
				_check(controls.get_global_rect() == footer_rect, "Dialogue footer shifted during scrolling: " + label)
			var plaque := view.find_child("SpeakerPlaque", true, false) as Button
			_check(heading.text == "精灵族长" and plaque.is_visible_in_tree(), "只显示角色名称 " + label)
			var short_width := plaque.size.x
			view.set_model({"speaker": "旁白", "text": "夜幕降临"})
			_check(not plaque.is_visible_in_tree(), "旁白隐藏名牌 " + label)
			for side in ["left", "right"]:
				view.set_model({"speaker": "守卫".repeat(64),
					"active_side": side, "battle_mode": side == "right", "text": "测试台词"})
				await process_frame
				await process_frame
				var rect := plaque.get_global_rect()
				_check(rect.position.x >= panel_bounds.position.x + 29 and rect.end.x <= panel_bounds.end.x - 29
					and plaque.is_visible_in_tree() and rect.size.x > short_width and rect.end.y < scroll.get_global_rect().position.y,
					"长姓名应留在面板两侧金饰之间 " + label)
			view.set_model(_model(id))
			await process_frame
			await process_frame
			_check(is_equal_approx(plaque.size.x, short_width), "切回短姓名时名牌应收窄 " + label)
		"results":
			var panel := _assert_inside(view, "ResultsPanel", bounds, label)
			var scroll := _assert_inside(view, "ResultsScroll", panel.get_global_rect() if panel != null else bounds, label)
			var controls := _assert_inside(view, "ResultsControls", panel.get_global_rect(), label)
			_check(not view.find_child("Summary", true, false).visible and not view.find_child("Persistence", true, false).visible,
				"胜利隐藏奖励摘要、资金变化和已保存提示")
			var rows := view.find_child("Rewards", true, false)
			for i in 2:
				var row := rows.get_child(i)
				var portrait := row.find_child("RecruitPortrait", true, false) as TextureRect
				_check(portrait != null and portrait.texture != null and portrait.texture.get_width() == portrait.texture.get_height()
					and row.find_child("EntryName", true, false).text == ["西蒙", "莉洁"][i]
					and row.find_child("EntryValue", true, false).text == "新入队", "新增队员逐人展示头像、姓名和入队标记")
			_check(rows.get_child(2).find_child("EntryValue", true, false).text == "+350 G", "入队后保留金币奖励")
			var position := controls.global_position
			await _scroll_to_end(scroll)
			_check(scroll.scroll_vertical > 0 and controls.global_position == position
				and controls.global_position.y >= scroll.get_global_rect().end.y, "长结算滚动时底部操作保持可见")
			_check(rows.get_child(3).find_child("EntryName", true, false).text == "权威奖励·00", "奖励显示实际名称")
			_check(view.find_child("StatChanges", true, false) != null, "显示角色成长明细")
		"battle":
			var commands := _assert_inside(view, "BattleCommands", bounds, label)
			var side := _assert_inside(view, "BattleTurnControls", bounds, label)
			var forecast := _assert_inside(view, "BattleForecast", bounds, label)
			_assert_inside(view, "ForecastContent", forecast.get_global_rect() if forecast != null else bounds, label)
			_check(view.find_child("AttackButton", true, false) == null, "Forecast must not offer attack confirmation: " + label)
			for portrait_name in ["ForecastPortraitLeft", "ForecastPortraitRight"]:
				var bust := _assert_inside(view, portrait_name, bounds, label) as TextureRect
				if bust != null:
					_check(bust.texture != null and bust.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
						"Forecast bust must fit without cropping: %s / %s" % [portrait_name, label])
					_check(is_equal_approx(bust.get_global_rect().end.y, bounds.end.y),
						"Forecast bust must end at the viewport bottom: %s / %s" % [portrait_name, label])
			var forecast_bounds := forecast.get_global_rect() if forecast != null else bounds
			for wing in ["attacker", "defender"]:
				_assert_inside(view, "Weapon_" + wing, forecast_bounds, label)
			_check(not view.find_child("ForecastSkill", true, false).visible, "普攻只显示武器图标 " + label)
			_check(not view.get_node("BattleTurnOrderBar").visible and not view.get_node("BattleMinimap").visible, "预测时隐藏行动顺序和小地图 " + label)
			(view as SrpgBattleHud).clear_forecast()
			await process_frame
			await process_frame
			var turn_bar := _assert_inside(view, "BattleTurnOrderBar", bounds, label)
			var minimap := _assert_inside(view, "BattleMinimap", bounds, label)
			if turn_bar != null and commands != null:
				_check(commands.get_global_rect().end.y <= turn_bar.get_global_rect().position.y + 1.0, "Turn bar overlaps commands: " + label)
			if turn_bar != null and side != null:
				_check(side.get_global_rect().end.y <= turn_bar.get_global_rect().position.y + 1.0, "Turn bar overlaps turn controls: " + label)
			if turn_bar != null and minimap != null and minimap.visible:
				var bar_rect: Rect2 = turn_bar.get_global_rect()
				var map_rect: Rect2 = minimap.get_global_rect()
				_check(absf(bar_rect.end.y - map_rect.end.y) <= 1.0, "Turn order must align with the minimap bottom edge: " + label)
				_check(bar_rect.end.x <= map_rect.position.x + 1.0, "Turn order must clear the minimap horizontally: " + label)
			if side != null and forecast != null:
				_check(side.get_global_rect().end.y <= forecast.get_global_rect().position.y + 1.0, "Battle side overlaps forecast: %s (%s / %s)" % [label, side.get_global_rect(), forecast.get_global_rect()])
			if side != null:
				var inner_bounds := side.get_global_rect().grow(-8.0)
				_assert_inside(view, "BattleSidePhase", inner_bounds, label)
				var warning := _assert_inside(view, "ReinforcementWarning", inner_bounds, label) as Label
				_check(warning != null and warning.visible and "附近" in warning.text, "敌援警告可见 " + label)
				_check(minimap != null and not side.get_global_rect().intersects(minimap.get_global_rect()), "回合栏不遮挡小地图 " + label)
				var objective := view.find_child("BattleSideObjective", true, false) as Label
				_check(objective != null and objective.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS,
					"Long battle objective must truncate within turn controls: " + label)
				if objective != null:
					var objective_bounds := objective.get_global_rect()
					_check(objective_bounds.position.x >= inner_bounds.position.x and objective_bounds.end.x <= inner_bounds.end.x,
						"Battle objective extends beyond the frame horizontally: " + label)
			if viewport == Vector2i(1024, 640):
				var hud := view as SrpgBattleHud
				var browsing := _model("battle")
				browsing.erase("forecast")
				browsing["selected_unit_id"] = "u0"
				hud.set_model(browsing)
				_silence_buttons(view)
				await process_frame
				await process_frame
				var strip := hud.get_node("BattleTurnOrderBar/%TurnScroll") as ScrollContainer
				_check(hud.get_node("BattleTurnOrderBar/%BattleTurnOrder").get_child_count() == 16 and strip.scroll_horizontal == 0, "行动序单行展示全部单位，选中首位回到开头")
				_assert_card_tilt(hud.get_node("BattleTurnOrderBar/%BattleTurnOrder/TurnUnit_u0"))
				var wheel := InputEventMouseButton.new()
				wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
				wheel.pressed = true
				strip.gui_input.emit(wheel)
				var offset := strip.scroll_horizontal
				_check(offset > 0, "滚轮向右浏览行动序")
				hud.set_model(browsing)
				await process_frame
				await process_frame
				_check(strip.scroll_horizontal == offset, "同一选中单位刷新保留滚动位置")
				var changed: Dictionary = view.get("model").duplicate(true)
				changed["selected_unit_id"] = "u15"
				hud.set_model(changed)
				_silence_buttons(view)
				await process_frame
				await process_frame
				_assert_inside(view, "TurnUnit_u15", strip.get_global_rect(), "切换至末位时卡片自动滚入视野")
			_assert_inside(view, "TurnUnit_u15", turn_bar.get_global_rect() if turn_bar != null else bounds, label + " selected unit must stay visible")
			var turn_order := view.find_child("BattleTurnOrder", true, false) as Control
			if turn_order != null:
				for child in turn_order.get_children():
					var avatar := child as SrpgRingAvatar
					if avatar == null:
						continue
					var avatar_rect := avatar.get_global_rect()
					var portrait := avatar.get_node("Window/Portrait") as TextureRect
					var window := avatar.get_node("Window") as Control
					var fill := avatar.get_node("Window/Health/Fill") as ColorRect
					var active := avatar.unit_id == "u15"
					var enemy := avatar.unit_id.trim_prefix("u").to_int() % 2 == 1
					var faction := Color("b22222") if enemy else Color("408cff")
					_check(turn_order.get_global_rect().encloses(avatar_rect) and avatar_rect.size == Vector2(80, 120)
						and avatar.position.y == (0.0 if active else 8.0), "选中手牌上提，其余贴底 " + label)
					_check(portrait.material == null and window.clip_contents and portrait.size.y == window.size.y
						and portrait.size.x >= window.size.x and absf(portrait.get_rect().get_center().x - window.size.x / 2) < 1,
						"半身立绘等高居中，无圆形遮罩 " + label)
					_check(avatar.get_theme_stylebox("normal").border_width_left == 0 and fill.color == faction
						and fill.anchor_right == 1.0, "手牌无额外外框，底部保留敌我色血条 " + label)
					_check(avatar.get_node("SelectionArrow").visible == active, "选中箭头跟随单位 " + label)
			var end_turn := _assert_inside(view, "EndTurnButton", side.get_global_rect() if side != null else bounds, label) as Button
			_check(end_turn != null and end_turn.alignment == HORIZONTAL_ALIGNMENT_CENTER, "End turn text is not centered: " + label)



func _assert_card_tilt(card: SrpgRingAvatar) -> void:
	var motion := InputEventMouseMotion.new()
	var origin := card.position
	for direction in [1.0, -1.0]:
		motion.relative = Vector2(20.0 * direction, 0.0)
		card.gui_input.emit(motion)
		card._process(0.04)
		_check(card.is_processing() and card.rotation_degrees * direction > 0.0
			and absf(card.rotation_degrees) <= 0.9, "手牌随指针轻微左右倾斜")
		var local := card.get_transform().affine_inverse()
		_check(card._has_point(local * (origin + Vector2(0.5, 1)))
			and not card._has_point(local * (origin + Vector2(-0.5, 1))), "摇摆期间点击边界固定")
		if direction < 0:
			card.mouse_exited.emit()
		for frame in 36:
			if card.is_processing():
				card._process(1.0 / 60.0)
		_check(not card.is_processing() and card.rotation == 0.0 and card.position == origin,
			"停下或移出后回正，保持选中位置")
	card.reduce_motion = true
	card.gui_input.emit(motion)
	_check(not card.is_processing(), "减少动态时手牌不摇摆")
	card.reduce_motion = false


func _check_prep_heading(view: Node, heading_name: String, label: String) -> void:
	var heading := view.find_child(heading_name, true, false) as Label
	_check(heading != null and heading.scene_file_path == "res://ui/layouts/gradient_heading.tscn"
		and heading.get_theme_stylebox("normal") == preload("res://ui/layouts/prep_heading_silver.tres")
		and heading.is_visible_in_tree() and heading.size.y == 38, heading_name + " 使用银灰渐变标题栏 " + label)
	if heading != null:
		for child: Control in heading.get_children():
			_check(heading.get_global_rect().encloses(child.get_global_rect()), heading_name + " 内容在标题栏内 " + label)


func _assert_inside(root_node: Node, node_name: String, bounds: Rect2, label: String) -> Control:
	var control := root_node.find_child(node_name, true, false) as Control
	_check(control != null, "Missing named region %s: %s" % [node_name, label])
	if control == null:
		return null
	_check(control.is_visible_in_tree(), "Region invisible %s: %s" % [node_name, label])
	_check(bounds.grow(1.0).encloses(control.get_global_rect()), "Region out of bounds %s: %s rect=%s bounds=%s" % [node_name, label, control.get_global_rect(), bounds])
	return control


func _first_scroll(node: Node) -> ScrollContainer:
	if node is ScrollContainer:
		return node
	for child: Node in node.get_children():
		var found := _first_scroll(child)
		if found != null:
			return found
	return null


func _scroll_rect(node: Node) -> Rect2:
	var scroll := _first_scroll(node)
	return scroll.get_global_rect() if scroll != null else Rect2()


func _scroll_to_end(node: Node) -> void:
	if node == null:
		return
	var scroll := _first_scroll(node)
	if scroll == null:
		_check(false, "Expected scroll container under %s" % node.name)
		return
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
	await process_frame
	await process_frame


func _model(id: String) -> Dictionary:
	match id:
		"title":
			return {"can_continue": true, "profile_summary": {"name": "契约档案·较长的名称", "gold": 100, "completed_count": 2, "level_count": 6}}
		"new_adventure":
			return {"difficulty_options": Difficulty.catalog()["presets"], "default_difficulty": Difficulty.catalog()["default"], "can_create": true}
		"saves":
			return {"can_create": true, "profiles": [
				{"id": "profile_1", "name": _long("档案名称"), "loadable": true, "is_recent": true,
					"chapter_name": "边境之战", "completed_count": 1, "level_count": 5, "saved_at_text": "2026-12-02 13:14", "difficulty_label": "困难"},
			]}
		"settings":
			return {"can_change": true, "settings": [
				{"id": "music_volume", "tab": "sound", "label": "音乐音量", "description": "调整音乐音量。",
					"kind": "volume", "value": 100, "options": [{"id": 95, "label": "95%"}, {"id": 100, "label": "100%"}]},
			]}
		"worldmap":
			return {"chapters": [{"id": "b1", "name": "契约关·长简报", "region": "北境", "unlocked": true, "position": Vector2(0.4, 0.5), "summary": _long("区域简报"), "victory": _long("胜利条件"), "defeat": _long("失败条件"), "boss": "敌方统帅", "terrain_note": _long("地形")}], "selected_chapter_id": "b1"}
		"shop":
			var stock: Array[Dictionary] = []
			for index in range(16):
				stock.append({"id": "item_%d" % index, "name": "契约补给", "price": 10, "remaining": 2,
					"description": _long("补给说明"), "icon": Assets.ui_texture("icon_potion.png"), "can_buy": true})
			return {"stock": stock, "gold": 50, "back_text": "返回整备"}
		"evolution":
			return {"town": true, "chapter": {"name": "角色进化"}, "units": []}
		"prep":
			var units: Array = []
			var catalog: Array = []
			var inventory: Array = []
			for index: int in range(10):
				inventory.append({"id": "item_%d" % index, "name": "契约补给·%02d" % index, "description": "恢复生命" if index else _long("补给说明"),
					"type": "consumable" if index % 2 == 0 else "throwable",
					"count": 2 if index % 2 == 0 else 1, "icon": Assets.ui_texture("icon_potion.png" if index % 3 == 0 else "icon_scroll.png")})
			var skills: Array = [
				{"id": "flame", "name": "烈焰斩", "element": "fire", "type": "attack", "mp_cost": 3, "cooldown": 0, "range": [1, 2], "power": 8, "desc": _long("战技说明"), "icon": Assets.ui_texture("icon_flame.png")},
				{"id": "guard", "name": "铁壁", "type": "support", "mp_cost": 6, "cooldown": 2, "range": [0, 0], "power": 0, "desc": _long("战技说明"), "icon": Assets.ui_texture("icon_crystal.png")},
			]
			for index: int in range(12):
				units.append({"id": "u%d" % index, "name": "契约兵%02d" % index, "class_name": "重装近卫", "level": 8, "hp": 20, "max_hp": 20, "mp": 8, "max_mp": 8, "deployed": index < 4, "portrait": _characters[index % _characters.size()], "description": _long("角色描述"), "stats": {"力量": 12, "防御": 11, "速度": 8, "魔力": 6}, "equipment": _equipment(), "catalog": catalog, "skills": skills if index == 0 else []})
				units[index]["class_id"] = "knight"
				catalog.append({"id": "eq_long" if index == 0 else "eq_%d" % index, "name": "契约装备·%02d" % index, "description": _long("装备说明"), "can_equip": index == 0})
			inventory[0].merge({"max_uses": 3, "total_uses": 3})
			catalog[0]["stats"] = {"str": 3}
			var selected: Dictionary = units[0].duplicate(true)
			selected.hp = 13
			selected.mp = 0
			selected.weapon_ranks = SrpgCampaignAdapter._weapon_ranks(
				{"weaponMastery": {&"lance": 10, &"sword": 29, &"bow": 30}}, &"lance")
			selected.stats = {"hp": 19, "mp": 8, "str": 11, "mag": 0, "skl": 3, "spd": 6, "luk": 9, "def": 12, "res": 16, "mov": 5}
			selected.stat_bonuses = {"hp": 2, "str": 1, "def": 2}
			selected["equipment"]["weapon"]["stats"] = {"def": 2}
			selected["equipment"]["shield"]["stats"] = {"hp": 1, "str": 1}
			selected["equipment"]["relic"]["stats"] = {"hp": 1}
			selected["catalog"] = catalog
			return {"chapter": {"id": "b1", "name": "契约关"}, "units": units, "selected_unit_id": "u0", "selected_unit": selected, "active_tab": "inventory", "selected_entry_id": "item_0", "can_launch": true, "can_return_town": true, "deployment_limit": 4, "inventory": inventory, "warehouse": inventory}
		"skilltree":
			return {"unit_id": "u0", "unit_name": "契约兵", "nodes": [{"id": "n0", "name": "中心", "state": "unlocked", "r": 0.1, "deg": 90.0}, {"id": "n1", "name": "左支", "state": "available", "r": 0.6, "deg": 150.0}, {"id": "n2", "name": "右支", "state": "locked", "r": 0.6, "deg": 30.0}], "links": [{"from": "n0", "to": "n1", "kind": "line"}, {"from": "n1", "to": "n2", "kind": "arc"}], "selected_node_id": "n1", "can_unlock": true}
		"battle":
			var units: Array = []
			var order: Array = []
			var cells: Array = []
			for index: int in range(16):
				units.append({"id": "u%d" % index, "name": "单位%02d" % index, "portrait": _characters[index % _characters.size()], "hp": 20, "max_hp": 20, "team": "enemy" if index % 2 else "player"})
				order.append("u%d" % index)
				cells.append({"x": index % 8, "y": index % 7, "team": "enemy" if index % 2 else "player", "selected": index == 15})
			var minimap := {"columns": 8, "rows": 7, "cells": cells, "objective_cell": Vector2i(3, 2),
				"warning": "橙色三角附近或有敌方增援", "reinforcement_cells": [Vector2i(7, 6)]}
			return {"turn": 12, "phase": "玩家阶段", "objective": _long("胜利条件"), "units": units, "turn_order": order, "selected_unit_id": "u15", "commands": [{"id": "attack", "label": "攻击", "enabled": true}, {"id": "skill", "label": "技能", "enabled": true}, {"id": "item", "label": "物品", "enabled": true}, {"id": "wait", "label": "待机", "enabled": true}], "minimap": minimap, "can_end_turn": true, "can_undo": true, "can_host": true, "forecast": {"kind": "combat", "attacker": _combatant("a", "先攻单位"), "defender": _combatant("d", "后攻单位")}}
		"dialogue":
			return {"chapter_title": "契约对话", "speaker": "[精灵族长]", "speaker_title": "精灵族末代族长", "text": (_long("长篇对话") + "\n").repeat(3), "left_portrait": "kyle", "right_portrait": "liya", "can_advance": true, "can_skip": true}
		"results":
			var session := ResultSession.new()
			var results := SrpgCampaignAdapter.results_model(session)
			session.free()
			for index: int in range(18):
				results.rewards.append({"name": "权威奖励·%02d" % index, "label": "道具", "amount": index + 1})
				results.unit_gains.append({"name": "单位成长·%02d" % index, "level_before": 1, "level_after": 2, "level_up": true, "stat_deltas_text": _long("属性差分")})
			return results
		"uikit":
			return {"can_change": true, "settings": [{"id": "reduce_motion", "label": "减少动态", "kind": "bool", "value": false}, {"id": "difficulty", "label": "难度", "kind": "option", "options": ["normal", "hard"], "value": "normal"}, {"id": "volume", "label": "音量", "kind": "slider", "value": 0.8}], "assets": Assets.list_ui_assets(), "portraits": _characters}
	return {}


func _equipment() -> Dictionary:
	return {"weapon": {"id": "eq_long", "name": "契约武器", "can_unequip": true}, "shield": {"id": "shield", "name": "契约盾"}, "staff": {"id": "", "name": "空槽"}, "relic": {"id": "relic", "name": "契约遗物"}}


func _combatant(id: String, unit_name: String) -> Dictionary:
	return {"id": id, "name": unit_name, "class_name": "契约职业", "level": 9, "hp": 30, "max_hp": 30, "remaining_hp": 18, "damage": 12, "hit": 88, "crit": 9, "weapon": "契约长剑", "portrait": "elwin" if id == "a" else "enemy_lancer", "terrain": {"name": "平原", "def": 1, "avoid": 0}}


func _long(prefix: String) -> String:
	var result := ""
	for index: int in range(12):
		result += "%s%02d：这是一段用于验证换行、滚动和底部操作可达性的长文本。" % [prefix, index]
	return result


func _stop_audio(node: Node) -> void:
	if node is AudioStreamPlayer:
		node.stop()
		node.stream = null
	for child: Node in node.get_children():
		_stop_audio(child)


func _silence_buttons(node: Node) -> void:
	# headless Dummy 音频不支持可靠回收 MP3 playback；布局/滚动可能触发 hover，统一仅在本契约静音。
	if node is PixelButton:
		node.hover_sfx_enabled = false
		node.click_sfx_enabled = false
	for child: Node in node.get_children():
		_silence_buttons(child)


func _assert_scroll_direction(node: Node, id: String) -> void:
	if node is ScrollContainer:
		if id == "battle" and node.name == "TurnScroll":
			_check(node.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_SHOW_NEVER
				and node.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, "行动序只横向滚动且隐藏滚动条")
		else:
			_check(node.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, "Horizontal scroll in %s" % id)
	for child: Node in node.get_children():
		_assert_scroll_direction(child, id)


func _assert_phone_actions() -> void:
	var screen := Screen.new()
	root.add_child(screen)
	screen.action_requested.connect(func(action: String, payload: Dictionary) -> void: _actions.append({"action": action, "payload": payload}))
	screen.transition_enabled = false
	for pixels: Vector2i in [Vector2i(800, 500), Vector2i(667, 375), Vector2i(844, 390), Vector2i(1688, 780), Vector2i(390, 844), Vector2i(1024, 640), Vector2i(1920, 1080)]:
		root.size = pixels
		var phone := pixels.x < 1024
		var zoom := 1.25 if phone and pixels.x > pixels.y else 1.0
		_check(is_equal_approx(root.content_scale_factor, zoom), "横屏缩放比例 %s" % pixels)
		if pixels.x >= pixels.y:
			_check(is_equal_approx(screen.size.y, 800.0 / zoom), "横屏逻辑高度 %s @ %s" % [screen.size, pixels])
		for id: String in Screen.SCREEN_IDS:
			screen.show_screen(id, _model(id))
			var view := screen.get_view(id)
			_silence_buttons(view)
			await process_frame
			await process_frame
			await process_frame
			if id == "new_adventure":
				if phone and pixels.x > pixels.y:
					await _assert_regions(view, id, Vector2i(screen.size), screen.get_global_rect())
				continue
			var row := view.find_child("TitleActions" if id == "title" else "BattleTurnButtons", true, false) as BoxContainer
			for candidate in get_nodes_in_group("action_footer"):
				if view.is_ancestor_of(candidate):
					row = candidate
			var label := "%s @ %s" % [id, pixels]
			_check(row != null, "缺少操作栏 " + label)
			if row == null:
				continue
			_assert_body_layout(view, id, pixels, row)
			if phone and pixels.x > pixels.y and id in ["prep", "shop"]:
				if id == "shop":
					var shelf := view.find_child("ShopShelfScroll", true, false) as ScrollContainer
					_check(shelf.size.y >= 176, "货架应容纳两行 %s %s" % [label, shelf.size])
				await _assert_regions(view, id, Vector2i(screen.size), screen.get_global_rect())
				# 区域检查滚动到最后一项，恢复起点再测试下一尺寸。
				var region := "PrepDetail" if id == "prep" else "ShopCatalog"
				_first_scroll(view.find_child(region, true, false)).scroll_vertical = 0
			var stack := pixels.y > pixels.x and id not in ["battle", "dialogue"]
			_check(row.vertical == (id == "title" or (stack if phone else id == "battle")), "操作方向 " + label)
			if id == "title":
				_assert_inside(view, "Status", screen.get_global_rect(), label)
			var previous := Rect2()
			for button in row.get_children():
				if not button is BaseButton or not button.visible:
					continue
				var rect: Rect2 = button.get_global_rect()
				_check(screen.get_global_rect().grow(1).encloses(rect) and not previous.intersects(rect), "按钮越界或重叠 %s %s %s" % [label, rect, screen.size])
				previous = rect
				if id != "battle" and button is Button:
					_check(button.get_node("Keycap").visible != phone, "键帽 " + label)
				if phone:
					_check(rect.size.y >= (48 if id == "dialogue" else 80), "触控高度 " + label)
				if not button.disabled:
					button.grab_focus()
					_check(button.has_focus(), "焦点 " + label)
	screen.show_screen("shop", _model("shop"))
	var shop := screen.get_view("shop")
	_silence_buttons(shop)
	await process_frame
	await process_frame
	var greeting := shop.find_child("ShopGreeting", true, false) as AudioStreamPlayer
	shop.hide()
	_check(not greeting.playing, "离店停止欢迎语")
	shop.show()
	_check(greeting.playing and greeting.stream.get_length() > 0, "重新进店播放欢迎语")
	greeting.stop()
	var player := shop.find_child("ShopTradeVoice", true, false) as AudioStreamPlayer
	for selling: bool in [false, true]:
		var voices: Array = shop.SELL_VOICES if selling else shop.PURCHASE_VOICES
		_check(voices.size() == 4, "购买和卖出各有四句店主语音")
		for voice: AudioStream in voices:
			_check(voice.get_length() > 0 and voices.count(voice) == 1, "交易语音有效且不重复")
		for i in 8:
			var previous := player.stream
			shop.play_trade(100 + i if selling else 100 - i, selling)
			_check(not player.playing and player.stream in voices and player.stream != previous,
				"连续交易不重复播放上一句")
	shop.hide()
	_check(shop.find_child("TradeVoiceDelay", true, false).is_stopped(), "离店取消待播语音")
	shop.show()
	greeting.stop()
	shop.restore_trade_selection("item_2")
	_check(not greeting.playing, "切换商品不重播欢迎语")
	var selected := shop.find_child("ShopItem_item_2", true, false) as Button
	for pixels in [Vector2i(390, 844), Vector2i(844, 390), Vector2i(1920, 1080)]:
		root.size = pixels
		await process_frame
		await process_frame
		_check(selected.has_focus() and selected.button_pressed, "旋转时保留商品选择和焦点 %s" % pixels)
	_stop_audio(screen)
	screen.queue_free()
	await process_frame


func _assert_body_layout(view: Control, id: String, pixels: Vector2i, footer: Control) -> void:
	var phone := mini(pixels.x, pixels.y) <= 540
	if pixels.y > pixels.x:
		return
	var label := "%s @ %s" % [id, pixels]
	var regions := {
		"prep": ["PrepRoster", "PrepDetail", "PrepInspector"],
		"evolution": ["PrepRoster", "PrepDetail"],
		"shop": ["ShopFeedback", "ShopCatalog", "ShopDetails"],
		"worldmap": ["WorldMap", "ChapterDetail"],
		"skilltree": ["SkillGraph", "DetailScroll"],
		"saves": ["SaveSlotsScroll"],
		"settings": ["SettingsBoard"],
	}
	if not regions.has(id):
		return
	var previous := Rect2()
	for name: String in regions[id]:
		var panel := _assert_inside(view, name, view.get_global_rect(), label)
		if panel == null:
			continue
		var rect := panel.get_global_rect()
		_check(rect.has_area() and rect.end.y <= footer.global_position.y + 1, "主体不能遮挡底栏 " + label)
		if previous.has_area():
			if name == "ShopDetails":
				_check(previous.end.y <= rect.position.y + 1, "上下排列 " + label)
			else:
				_check(previous.end.x <= rect.position.x + 1, "左右排列 " + label)
		previous = rect
	if id == "prep":
		var roster := view.find_child("PrepRoster", true, false) as Control
		_check(roster.size.x == 360 if phone else roster.size.x <= 265, "整备名册宽度 " + label)
	if id == "shop":
		_check(view.find_child("ShopKeeper", true, false).is_visible_in_tree(), "店员立绘 " + label)
	if phone:
		var targets := {"prep": "PrepUnit_u0", "shop": "ShopItem_item_0", "saves": "SaveSlot_profile_1", "settings": "Setting_music_volume_next"}
		if targets.has(id):
			var target := _assert_inside(view, targets[id], view.get_global_rect(), label)
			_check(target != null and target.size.y >= 80, "主体触控高度 " + label)
