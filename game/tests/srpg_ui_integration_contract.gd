## tests/srpg_ui_integration_contract.gd — 新 SRPG UI（ui/srpg）接入真实冒险与战棋流程的契约。
##
## 运行：`godot --headless --path . --script res://tests/srpg_ui_integration_contract.gd`
## 用真实 CampaignSession（临时目录 user://srpg_ui_integration_tmp）替换同名 autoload，
## 从默认入口 Campaign.tscn（srpg_ui 默认 true）出发，**按真实新路径按钮的 payload** 驱动：
## ①无档标题 → 新建档案 → 战略地图（真实 6 关 / 解锁状态 / 胜利条件 / 战场简报）
## ②整备：真实名册 / 背包网格 + 选中条目 / 背包装备槽弹层「装备」payload(entry_id) 真实落盘 / 「卸下」
## ③整备 → 商店（兼容旧屏）→ ESC 回整备；星盘点亮、重置不消耗金币
## ④整备出击 → 直接出征（battle_requested + 真实出征快照，不经战前简报）→ B2 战场
## ⑤战场：全幅 HUD 模型 / 侧栏默认隐藏 / 相机不预留 / 头像真实立绘 / 预测条权威序列 /
##   详情卡可展开 / HUD 待机指令走真实状态机 / 放弃出征幂等结算 → 回冒险「结算」屏 → 继续
## ⑥设置：设置页写入真实 Settings，支持恢复默认。
extends SceneTree

const Workspace := preload("res://scripts/studio/workspace_scenes.gd")
const CharacterNames := preload("res://scripts/story/character_names.gd")

const CampaignScene = preload("res://scenes/Campaign.tscn")
const SessionScript = preload("res://scripts/campaign/campaign_session.gd")
const IsoProjection = preload("res://scripts/iso/iso_projection_3d.gd")
const AIDifficultyScript = preload("res://scripts/systems/ai_difficulty.gd")

const ROOT := "user://srpg_ui_integration_tmp"
const LEVEL0 := "plains_skirmish"
const CampaignFixture := preload("res://tests/fixtures/campaign_fixture.gd")
## 开发者偏好文件：headless 验收不得改写（StartupConfig 会随真实场景切换记录 last_scene；
## Settings 会随设置操作落盘）—— 测试前按字节备份，结束后无条件恢复。
const STARTUP_CFG := "res://config/startup.cfg"
const SETTINGS_CFG := "user://settings.cfg"

var failures := 0
var _battle_requested: Array = []
var _settings: Node
var _saved_immersive := false
var _saved_enemy_difficulty := &"normal"
var _saved_host_difficulty := &"normal"
var _saved_fullscreen := false
var _saved_volumes := {}
var _file_backups: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error(message)


func _buttons(node: Node) -> Array:
	var out: Array = []
	if node is Button:
		out.append(node)
	for c in node.get_children():
		out.append_array(_buttons(c))
	return out


func _button_by_text(node: Node, text: String) -> Button:
	for b in _buttons(node):
		if String(b.text).strip_edges() == text:
			return b
	return null


func _cleanup_dir() -> void:
	var dir := DirAccess.open(ROOT)
	if dir == null:
		return
	for f in dir.get_files():
		dir.remove(f)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ROOT))


func _read_bytes(abs_path: String) -> PackedByteArray:
	if not FileAccess.file_exists(abs_path):
		return PackedByteArray()
	return FileAccess.get_file_as_bytes(abs_path)


func _backup_file(res_path: String) -> void:
	_file_backups[res_path] = {
		"abs": ProjectSettings.globalize_path(res_path),
		"existed": FileAccess.file_exists(ProjectSettings.globalize_path(res_path)),
		"bytes": _read_bytes(ProjectSettings.globalize_path(res_path)),
	}


func _restore_file(res_path: String) -> void:
	if not _file_backups.has(res_path):
		return
	var backup: Dictionary = _file_backups[res_path]
	var abs_path := String(backup.get("abs", ""))
	if not bool(backup.get("existed", false)):
		if FileAccess.file_exists(abs_path):
			DirAccess.remove_absolute(abs_path)
		return
	var file := FileAccess.open(abs_path, FileAccess.WRITE)
	if file == null:
		push_error("[srpg_ui_integration] 无法恢复 %s（%d）" % [res_path, FileAccess.get_open_error()])
		failures += 1
		return
	file.store_buffer(backup.get("bytes", PackedByteArray()))
	file.close()


func _run() -> void:
	var _fixture: Dictionary = CampaignFixture.setup()
	if not bool(_fixture.get("ok", false)):
		print("FIXTURE_FAIL " + str(_fixture.get("error", "")))
		quit(1)
		return
	await process_frame
	_backup_file(STARTUP_CFG)
	_backup_file(SETTINGS_CFG)
	_settings = root.get_node_or_null("Settings")
	_expect(_settings != null, "Settings autoload 缺失")
	_saved_immersive = bool(_settings.get("battle_immersive_presentation")) if _settings != null else false
	_saved_enemy_difficulty = StringName(_settings.get("enemy_ai_difficulty")) if _settings != null else &"normal"
	_saved_host_difficulty = StringName(_settings.get("host_ai_difficulty")) if _settings != null else &"normal"
	if _settings != null:
		_saved_fullscreen = bool(_settings.get("fullscreen"))
		for key in ["music_volume", "effects_volume", "system_volume"]:
			_saved_volumes[key] = _settings.get_volume(key)
	# 真实会话（临时目录）替换同名 autoload：--script 模式下项目 autoload 仍会启动，
	# 不摘会被自动改名导致 UI 取到真实服务。
	var existing := root.get_node_or_null("CampaignSession")
	if existing != null:
		root.remove_child(existing)
		existing.free()
	# 隔离全局按钮音效（同 campaign_ui_contract：headless 下按钮密集 emit 只会造成 playback 泄漏）。
	var sfx := root.get_node_or_null("Sfx")
	if sfx != null and node_added.is_connected(Callable(sfx, "_on_node_added")):
		node_added.disconnect(Callable(sfx, "_on_node_added"))
	var session: Node = SessionScript.new()
	session.base_dir = ROOT
	session.name = "CampaignSession"
	root.add_child(session)
	session.feedback_requested.connect(sfx.play)

	_cleanup_dir()
	await _test_campaign_to_battle(session)
	_test_forecast_authority()
	await _test_skilltree_geometry(session)

	# Settings：通过 setter 还原内存和音量总线，再按字节恢复原始文件。
	if _settings != null:
		_settings.set_battle_immersive_presentation(_saved_immersive)
		_settings.set_ai_difficulty("enemy", _saved_enemy_difficulty)
		_settings.set_ai_difficulty("host", _saved_host_difficulty)
		_settings.set_fullscreen(_saved_fullscreen)
		for key in _saved_volumes:
			_settings.set_volume(key, _saved_volumes[key])
		if bool(_settings.get("battle_immersive_presentation")) != _saved_immersive \
				or StringName(_settings.get("enemy_ai_difficulty")) != _saved_enemy_difficulty or StringName(_settings.get("host_ai_difficulty")) != _saved_host_difficulty:
			failures += 1
			push_error("Settings 未完整还原")
	# 还原 Sfx 的全局按钮声挂接（Sfx._exit_tree 会再断开一次，需保持已连接）。
	if sfx != null and not node_added.is_connected(Callable(sfx, "_on_node_added")):
		node_added.connect(Callable(sfx, "_on_node_added"))
	_cleanup_dir()
	_restore_file(SETTINGS_CFG)
	_restore_file(STARTUP_CFG)
	if failures == 0:
		print("SRPG_UI_INTEGRATION_CONTRACT_OK")
	else:
		printerr("SRPG_UI_INTEGRATION_CONTRACT_FAILED: %d 处失败" % failures)
	quit(0 if failures == 0 else 1)


# ============================================================
# ①–⑤ 冒险 → 战场 → 冒险
# ============================================================
func _test_campaign_to_battle(session: Node) -> void:
	var campaign: Control = CampaignScene.instantiate() as Control
	if not campaign.has_signal("battle_requested"):
		_expect(false, "Campaign.tscn 未加载战役脚本")
		campaign.free()
		return
	root.add_child(campaign)
	current_scene = campaign
	campaign.battle_requested.connect(func(level_id: String) -> void: _battle_requested.append(String(level_id)))
	await process_frame
	await process_frame

	# ① 标题 → 原型难度选择 → 战前整备；冷启动先回菜单。
	_expect(bool(campaign.get("srpg_ui")), "默认入口应启用新 UI（srpg_ui=true）")
	_expect(campaign.call("srpg_screen_id") == "title", "无档应停在标题屏（实际 %s）" % str(campaign.call("srpg_screen_id")))
	_expect(campaign.find_child("Hub", true, false) != null and not (campaign.find_child("Hub", true, false) as Control).visible,
		"旧营地屏应保留为兼容入口且默认隐藏")
	var title_view: Control = campaign._srpg.get_view("title")
	_expect(title_view != null, "title 视图缺失")
	var start_btn: Button = title_view.find_child("StartButton", true, false) if title_view != null else null
	_expect(start_btn != null and not start_btn.disabled, "标题应有可用的 StartButton")
	if start_btn == null:
		return
	start_btn.pressed.emit()
	await process_frame
	var adventure_view: Control = campaign._srpg.get_view("new_adventure")
	_expect(campaign.call("srpg_screen_id") == "new_adventure" and adventure_view != null and adventure_view.visible,
		"title.start 应打开独立新冒险页")
	if adventure_view == null:
		return
	_expect(campaign.find_child("CampaignModal", true, false) == null
		and adventure_view.find_children("*", "LineEdit", true, false).is_empty(), "创建冒险无需输入名称")
	var back_event := InputEventAction.new()
	back_event.action = "ui_cancel"
	back_event.pressed = true
	campaign._unhandled_input(back_event)
	_expect(campaign.call("srpg_screen_id") == "title", "从标题进入的新冒险页按 Esc 返回标题")
	var title_saves := title_view.find_child("TitleSavesButton", true, false) as Button
	_expect(title_saves != null, "标题应有读取存档入口")
	title_saves.pressed.emit()
	var save_select: Control = campaign._srpg.get_view("saves")
	var new_button := save_select.find_child("NewSaveButton", true, false) as Button
	_expect(new_button != null and not new_button.disabled, "存档列表应保留新建入口")
	if new_button == null:
		return
	new_button.pressed.emit()
	_expect(adventure_view.visible and campaign._srpg.visible, "存档入口打开相同的新冒险页")
	campaign._unhandled_input(back_event)
	_expect(save_select.visible and campaign.call("srpg_screen_id") == "saves", "从存档列表进入的新冒险页按 Esc 返回存档列表")
	new_button.pressed.emit()
	await process_frame
	var regular := adventure_view.find_child("Difficulty_regular", true, false) as Button
	var veteran := adventure_view.find_child("Difficulty_veteran", true, false) as Button
	var squire := adventure_view.find_child("Difficulty_squire", true, false) as Button
	var customize := adventure_view.find_child("CustomDifficultyButton", true, false) as Button
	var create := adventure_view.find_child("CreateAdventureButton", true, false) as Button
	_expect(regular != null and veteran != null and squire != null and customize != null and create != null, "难度页应有三档、确认和自定义")
	if regular == null or veteran == null or squire == null or customize == null or create == null:
		return
	_expect(regular.button_pressed and not veteran.button_pressed and not squire.button_pressed, "默认推荐应为正常")
	var regular_entry: Dictionary = (adventure_view.get("_options") as Dictionary).get("regular", {})
	_expect(int(regular_entry.get("rules", {}).get("permadeath", 9)) == 1, "正常默认无永久阵亡（permadeath=1，章节结束归队）")
	squire.mouse_entered.emit()
	_expect(adventure_view.get("_preview_id") == "squire" and regular.button_pressed, "悬停预览不得修改档位选中态")
	squire.mouse_exited.emit()
	# 弹窗会归还焦点，按实际键盘操作切换档位。
	veteran.grab_focus()
	_expect(veteran.button_pressed and not regular.button_pressed, "显选困难后选中态切换")
	customize.pressed.emit()
	var editor := campaign.find_child("CampaignModal", true, false)
	_expect(editor != null, "自定义规则应打开独立弹窗")
	if editor == null:
		return
	_expect(editor.find_children("Rule_*", "Button", true, false).size() == 13, "应展示原型全部 13 个自定义选项")
	var death_rule := editor.find_child("Rule_permadeath_0", true, false) as Button
	var level_rule := editor.find_child("Rule_enemyLevel_4", true, false) as Button
	var undo_rule := editor.find_child("Rule_undo_1", true, false) as Button
	death_rule.pressed.emit()
	level_rule.pressed.emit()
	undo_rule.pressed.emit()
	(editor.find_child("Action_reset", true, false) as Button).pressed.emit()
	_expect((adventure_view.get("_overrides") as Dictionary).is_empty() and campaign.modal_open(), "恢复预设应清除覆盖并留在弹窗")
	death_rule.pressed.emit()
	level_rule.pressed.emit()
	undo_rule.pressed.emit()
	(editor.find_child("Action_apply", true, false) as Button).pressed.emit()
	create.pressed.emit()
	var locked := campaign.find_child("CampaignModal", true, false)
	_expect(locked != null and session.list_profiles().is_empty(), "难度确认前不得创建档案")
	if locked == null:
		return
	await process_frame
	await process_frame
	var divider := locked.find_child("ModalDivider", true, false) as Control
	var body := locked.find_child("ModalBody", true, false) as Control
	_expect(divider.size == Vector2(body.size.x, 16) and divider.position.x == body.position.x, "难度确认分隔线与正文等宽且高 16")
	(locked.find_child("Action_cancel", true, false) as Button).pressed.emit()
	_expect(veteran.button_pressed and (adventure_view.get("_overrides") as Dictionary).size() == 3, "重新选择应保留档位和自定义")
	create.pressed.emit()
	locked = campaign.find_child("CampaignModal", true, false)
	var loading := root.get_node("LoadingScreen")
	var star := loading.get_node("LoadingStar")
	var loading_started_at := Time.get_ticks_msec()
	(locked.find_child("Action_confirm", true, false) as Button).pressed.emit()
	_expect(loading.is_loading_shown() and star.get("progress") == 0.0, "锁定后应立即显示加载场景")
	var disk_session := SessionScript.new()
	disk_session.configure_store_dir(ROOT)
	var disk_profiles := disk_session.list_profiles()
	disk_session.free()
	_expect(disk_profiles.size() == 1 and bool(disk_profiles[0].get("loadable", false))
		and bool(disk_profiles[0].get("is_recent", false)), "创建按钮返回时新档应已落盘并标记为最近使用")
	campaign._unhandled_input(back_event)
	_expect(campaign.call("srpg_screen_id") == "new_adventure" and loading.is_loading_shown(), "过渡期间 Esc 不应退出建档")
	var saw_prep_progress := false
	var saw_complete_progress := false
	var loading_deadline := loading_started_at + 8000
	while loading.is_loading_shown() and Time.get_ticks_msec() < loading_deadline:
		await process_frame
		var value := float(star.get("progress"))
		saw_prep_progress = saw_prep_progress or (value > 0.0 and value < 1.0)
		saw_complete_progress = saw_complete_progress or (value == 1.0 and campaign.call("srpg_screen_id") == "prep")
	_expect(saw_prep_progress and saw_complete_progress and not loading.is_loading_shown(), "整备就绪后星形加载条应填满并退场")
	_expect(Time.get_ticks_msec() - loading_started_at >= 3000, "新冒险加载界面至少可见 3 秒")
	var profile: Dictionary = session.get_profile()
	_expect(str(profile.get("name", "")) == "冒险 001" and str(profile.get("difficulty_preset", "")) == "veteran"
		and profile.get("difficulty_overrides", {}) == {"permadeath": 0, "enemyLevel": 4, "undo": 1},
		"自动命名、所选档位和覆盖项应写入真实存档")
	_expect(campaign.call("_next_adventure_name", session) == "冒险 002", "后续自动名称应避开已有档案")
	_expect(campaign.call("srpg_screen_id") == "prep", "建档后应直接进入战前整备（实际 %s）" % str(campaign.call("srpg_screen_id")))
	var original_id := str(profile.get("id", ""))
	var second_profile: Dictionary = session.create_profile("冒险 002")
	_expect(bool(second_profile.get("ok", false)), "应创建第二个可用存档")
	var reopened: Dictionary = session.load_profile(original_id)
	_expect(bool(reopened.get("ok", false)), "应能切回第一个存档")
	campaign.free()
	session.configure_store_dir(ROOT)
	campaign = CampaignScene.instantiate() as Control
	root.add_child(campaign)
	current_scene = campaign
	campaign.battle_requested.connect(func(level_id: String) -> void: _battle_requested.append(String(level_id)))
	await process_frame
	_expect(campaign.call("srpg_screen_id") == "title" and session.get_profile().is_empty(), "冷启动停在标题，等待选择进度")
	campaign.call("_on_srpg_action", "title.continue", {})
	_expect(campaign.call("srpg_screen_id") == "worldmap"
		and str(session.get_profile().get("id", "")) == original_id, "继续应打开最后使用的存档并进入战略地图")

	# 战略地图：真实关卡 / 解锁状态 / 胜利条件 / 战场简报 / 资金。
	var wm: Dictionary = campaign.call("_build_srpg_model", "worldmap")
	var chapters: Array = wm.get("chapters", [])
	_expect(chapters.size() == 6, "战略地图应有真实 6 关（实际 %d）" % chapters.size())
	_expect(String(wm.get("current_chapter_id", "")) == LEVEL0, "默认当前关应为 %s（实际 %s）" % [LEVEL0, str(wm.get("current_chapter_id", ""))])
	_expect(int(wm.get("funds", -1)) == int(profile.get("gold", -1)), "资金应取真实档案金币")
	if chapters.size() >= 2:
		_expect(String(chapters[0].get("status", "")) == "available" and String(chapters[1].get("status", "")) == "locked",
			"关卡状态应为真实解锁态（首关 available、次关 locked）")
		_expect(String((chapters[0] as Dictionary).get("summary", "")) != "" and String((chapters[0] as Dictionary).get("victory", "")) != "",
			"关卡简报 / 胜利条件应来自真实战场数据")
	var worldmap_view: Control = campaign._srpg.get_view("worldmap")
	var enter_btn: Button = worldmap_view.find_child("EnterChapterButton", true, false) if worldmap_view != null else null
	_expect(enter_btn != null and not enter_btn.disabled, "战略地图应有可用的进入关卡按钮")
	if enter_btn == null:
		return
	enter_btn.pressed.emit()
	await process_frame
	_expect(campaign.call("srpg_screen_id") == "prep", "进入关卡应到整备屏（实际 %s）" % str(campaign.call("srpg_screen_id")))

	# ② 整备：真实名册 + 装备目录「装备」按钮 payload → 真实落盘。
	var prep: Dictionary = campaign.call("_build_srpg_model", "prep")
	var units: Array = prep.get("units", [])
	var roster: Array = profile.get("roster", [])
	_expect(units.size() == roster.size() and not units.is_empty(), "整备名册应等于真实档案 roster（%d vs %d）" % [units.size(), roster.size()])
	_expect(String(prep.get("selected_unit_id", "")) != "" and not (prep.get("selected_unit", {}) as Dictionary).is_empty(),
		"整备应默认选中首位单位")
	var confirmed_position := Vector2i(-1, -1)
	var prep_view: Control = campaign._srpg.get_view("prep")
	_expect(prep_view != null, "prep 视图缺失")
	if prep_view != null and not units.is_empty():
		var first_id := String(units[0].id)
		var roster_preview := prep_view.find_child("PrepRosterPreview_" + first_id, true, false)
		_expect(roster_preview is TextureRect and roster_preview.texture != null and roster_preview.texture.get_width() == 256,
			"名册应显示角色表情缩略图")
		var deploy_button := prep_view.find_child("PrepDeployButton", true, false) as SrpgCommandTag
		_expect(deploy_button != null and not prep.tabs.has("deploy"), "编队应使用独立按钮")
		deploy_button.pressed.emit()
		await process_frame
		var deployment_map: Control = campaign._modal_layer.get_child(-1)
		_expect(not deployment_map.column.has_node("Hint") and not deployment_map.column.get_node("Selected").visible,
			"编队初始隐藏操作说明和选格提示")
		var deploy_row := deployment_map.find_child("PrepUnit_" + first_id, true, false)
		var face := deploy_row.find_child("PrepRosterPreview_" + first_id, true, false) as TextureRect
		var profession := deploy_row.find_child("Profession", true, false) as Label
		_expect(face != null and face.texture != null and profession != null
			and profession.text == "Lv.%s · %s" % [units[0].level, units[0].class_name], "编队名册显示头像和职业")
		var deploy_preview := deployment_map.find_child("PrepDeployPreview_" + first_id, true, false)
		var deploy_sprite := deploy_preview.get_node_or_null("IdleSprite") as AnimatedSprite2D if deploy_preview != null else null
		var expected := FreeCharacterSheet.front_idle_frames(StringName(units[0].get("character_id", "")))
		_expect(deploy_sprite != null and deploy_sprite.sprite_frames == expected and deploy_sprite.is_playing()
			and expected.get_animation_loop(&"idle"), "编队地图保留正面待机动画")
		var pad := InputEventJoypadButton.new()
		for code in [JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_X]:
			pad.button_index = code
			pad.pressed = true
			root.push_input(pad, true)
			pad.pressed = false
			root.push_input(pad, true)
		_expect(deployment_map.gamepad_cursor in deployment_map.cells and deployment_map.selected == deployment_map.gamepad_cursor,
			"手柄切换部署格并完成选择")
		pad.button_index = JOY_BUTTON_X
		pad.pressed = true
		root.push_input(pad, true)
		pad.pressed = false
		root.push_input(pad, true)
		_expect(deployment_map.selected == Vector2i(-1, -1), "手柄再次确认取消选格")
		await process_frame
		var battle_zoom: float = IsoBoard.ZOOM_LEVELS[IsoBoard.DEFAULT_ZOOM_INDEX]
		var battle_height := FreeCharacterSheet.FRAME_HEIGHT * FreeCharacterSheet.pixel_size() * IsoProjection.TILE_PIXELS * battle_zoom
		_expect(is_equal_approx(deploy_sprite.get_global_transform().get_scale().y * expected.get_frame_texture(&"idle", 0).get_height(),
			battle_height), "编队待机帧高度应与战场默认倍率一致")
		var destination: Vector2i = deployment_map.plan[1].position
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		click.position = deployment_map.terrain.top_center_for(destination.x, destination.y)
		deployment_map.tiles.gui_input.emit(click)
		_expect(deployment_map.selected == destination, "选中高亮地块")
		var origin: Vector2i = deployment_map.plan[0].position
		click.position = deployment_map.terrain.top_center_for(origin.x, origin.y)
		deployment_map.tiles.gui_input.emit(click)
		_expect(deployment_map.plan[0].position == destination and deployment_map.plan[1].position == origin,
			"依次点击两个角色应互换位置")
		deployment_map.column.get_node("Confirm").pressed.emit()
		await process_frame
		_expect(campaign._deployment_plan[0].position == destination, "确认后保留换位")
		confirmed_position = destination
		var invalid_plan: Array = campaign._deployment_plan.duplicate(true)
		invalid_plan[0].position = invalid_plan[1].position
		var invalid := CampaignRoster.deploy(CampaignConfig.load_level_source(CampaignConfig.get_level(LEVEL0).source).chapter,
			roster, [], [], str(profile.get("difficulty_preset", "")), invalid_plan)
		_expect(not invalid.ok, "出征拒绝重叠站位")
		deploy_button.pressed.emit()
		await process_frame
		deployment_map = campaign._modal_layer.get_child(-1)
		_expect(deployment_map.plan[0].position == destination, "再次打开地图沿用确认站位")
		var empty := Vector2i(-1, -1)
		for cell: Vector2i in deployment_map.options.cells[first_id]:
			if not deployment_map.plan.any(func(row): return row.position == cell):
				empty = cell
				break
		_expect(empty.x >= 0, "默认阵型旁应有可部署空格")
		click.position = deployment_map.terrain.top_center_for(empty.x, empty.y)
		deployment_map.tiles.gui_input.emit(click)
		var move_button: Button = deployment_map.deployed.get_child(0)
		_expect(not move_button.disabled, "可移动至高亮空格")
		move_button.pressed.emit()
		_expect(deployment_map.plan[0].position == empty, "角色应移至选定空格")
		click.position = deployment_map.terrain.top_center_for(empty.x, empty.y)
		deployment_map.tiles.gui_input.emit(click)
		click.position = deployment_map.terrain.top_center_for(destination.x, destination.y)
		deployment_map.tiles.gui_input.emit(click)
		_expect(deployment_map.plan[0].position == destination, "先点角色再点空格应移动")
		deployment_map.column.get_node("Cancel").pressed.emit()
		await process_frame
		_expect(campaign._deployment_plan[0].position == destination, "取消保留上次确认结果")
		_expect(not prep.tabs.has("promotions") and not prep.selected_unit.has("promotions")
			and prep_view.find_child("JobList", true, false) == null and prep_view.find_child("ChangeJob", true, false) == null,
			"战前整备移除进化和转职")
		_expect(prep_view.find_children("PrepStat_*", "Control", true, false).size() == 10, "展示十项属性")
		for cell in prep_view.find_children("PrepStat_*", "Control", true, false):
			var art := cell.find_children("*", "TextureRect", true, false)
			_expect(art.size() == 2 and art[0].texture is AtlasTexture and art[1].texture is AtlasTexture
				and art[1].tooltip_text.ends_with("级"), "属性图标与评级 " + str(cell.name))
		_expect(prep_view.find_child("PrepPortrait", true, false).get_node("Portrait").texture == prep_view.find_child("PrepRosterPreview_" + first_id, true, false).texture, "右栏与名册使用相同角色")
		campaign.show_srpg("evolution")
		var evolution: Control = campaign._srpg.get_view("evolution")
		await process_frame
		await process_frame
		var branches := evolution.find_child("PromotionBranches", true, false) as VBoxContainer
		_expect(branches.get_child_count() == 5, "进化树应展示五条分支")
		var advanced := branches.get_node("Path_swordmaster") as Button
		advanced.button_pressed = true
		advanced.pressed.emit()
		await process_frame
		var locked_promotion := evolution.find_child("ConfirmPromotion", true, false) as Button
		_expect(locked_promotion.disabled and locked_promotion.text.contains("30"), "锁定分支展示熟练度缺口")
		_expect(evolution.find_child("PromotionStats", true, false).get_child_count() == 10, "允许提前比较十项能力")
		var tree_panel := evolution.find_child("PromotionTree", true, false) as Control
		var viewport_center := (tree_panel.get_parent().get_parent() as Control).get_global_rect().get_center()
		_expect(absf(tree_panel.get_global_rect().get_center().y - viewport_center.y) <= 1.0, "进化树在内容区域垂直居中")
		_expect(tree_panel.get_global_rect().encloses(locked_promotion.get_global_rect()) and tree_panel.get_global_rect().encloses(advanced.get_global_rect()), "进化树节点和确认按钮在面板内")
		locked_promotion.pressed.emit()
		_expect(session.get_profile().roster[0].classId == roster[0].classId, "锁定分支不可转职")
		campaign.show_srpg("prep")
		await process_frame
		session.get("_state").roster[0].weaponMastery = {&"sword": 30, &"bow": 30}
		prep_view._select_tab("inventory")
		var weapon_ranks := prep_view.find_child("PrepWeaponRanks", true, false)
		_expect(weapon_ranks.get_node("Primary/Row/Values/Level").text == "Lv.3"
			and weapon_ranks.get_node("Secondary/Row/Values/Mastery").ratio == 1.0
			and weapon_ranks.get_node("Secondary/Row/Icon").texture.resource_path.ends_with("/bow.svg"),
			"整备页读取当前角色的剑和弓熟练度")
		var switch := prep_view.find_child("SwitchOutfit", true, false) as Button
		var preview := prep_view.find_child("OutfitPreview", true, false) as Control
		_expect(preview.find_child("IdleSprite", true, false) != null and not switch.disabled, "装备上方展示可换装小人")
		switch.pressed.emit()
		var options := prep_view.find_child("Options", true, false) as VBoxContainer
		_expect(options != null and options.get_child_count() == FreeCharacterSheet.Outfits.JOBS.size() + 1, "换装列出原装和可用套装")
		if options != null:
			for row: Button in options.get_children():
				_expect(row.icon != null and not row.text.is_empty() and row.expand_icon
					and row.get_theme_constant("icon_max_width") >= 100 and row.custom_minimum_size.y >= 116,
					"换装菜单显示放大的小人缩略图与名称")
			options.get_node("PrepOutfit_" + str(roster[0].classId)).pressed.emit()
			await process_frame
			await process_frame
			var changed: Dictionary = session.get_profile().roster[0]
			_expect(changed.get("jobOutfit", false) and changed.classId == roster[0].classId, "点击服装立即保存且不改变职业")
			_expect(not prep_view.blocks_footer_input(null) and preview.get_meta("look")[1] == FreeCharacterSheet.look_for_unit(changed),
				"选中服装后收起菜单并刷新小人")
			switch.pressed.emit()
			prep_view.find_child("Mounts", true, false).pressed.emit()
			var mount := prep_view.find_child("PrepMount_wyvern08", true, false) as Button
			_expect(mount.icon != null and mount.text.contains("飞龙"), "坐骑显示缩略图与名称")
			mount.pressed.emit()
			await process_frame
			await process_frame
			if units.size() > 1:
				prep_view._select_unit(units[1].id)
				_expect(preview.get_meta("look")[0] == units[1].id, "切换队员同步小人")
				prep_view._select_unit(first_id)
			_expect(session.get_profile().roster[0].get("mountId") == "wyvern08" and preview.get_meta("look")[2] == "wyvern08", "坐骑切换后即时保存")
			# 飞龙限制可用武器，后续铁剑装备和商店用例恢复步行。
			switch.pressed.emit()
			prep_view.find_child("Mounts", true, false).pressed.emit()
			prep_view.find_child("PrepMount_default", true, false).pressed.emit()
			await process_frame
			await process_frame
			campaign.show_srpg("evolution")
			await process_frame
			var promote := evolution.find_child("ConfirmPromotion", true, false) as Button
			_expect(not promote.disabled and promote.text.contains("剑圣"), "满熟练度默认聚焦高级兵种")
			promote.pressed.emit()
			await process_frame
			await process_frame
			_expect(session.get_profile().roster[0].classId == &"swordmaster", "从进化树晋升")
			_expect(evolution.find_child("Path_swordsman", true, false) == null, "晋升后不显示退阶分支")
			_expect(evolution.find_child("ConfirmPromotion", true, false) == null, "最高阶不显示进化按钮")
			session.get("_state").roster[0].items.append({id = ItemData.RECLASS_SEAL, uses = 1})
			campaign.show_srpg("evolution")
			await process_frame
			_expect(evolution.find_child("PromotionBranches", true, false) == null, "持证时进化页仍不显示同阶分支")
			campaign.show_srpg("prep")
			prep_view._select_tab("inventory")
			await process_frame
			prep_view.find_child("SelectEntry_reclassSeal", true, false).pressed.emit()
			await process_frame
			var use_seal := prep_view.find_child("UseReclassSeal", true, false) as Button
			_expect(use_seal.is_visible_in_tree() and not use_seal.disabled and prep_view.find_child("Path_sniper", true, false) == null, "选中转职证后须主动使用")
			var inventory_before: Array = session.get_profile().roster[0].items
			use_seal.pressed.emit()
			await process_frame
			prep_view.find_child("PrepPickerClose", true, false).pressed.emit()
			await process_frame
			_expect(session.get_profile().roster[0].items == inventory_before and not prep_view.blocks_footer_input(null), "取消转职不扣证")
			use_seal.pressed.emit()
			await process_frame
			var sniper := prep_view.find_child("Path_sniper", true, false) as Button
			sniper.button_pressed = true
			sniper.pressed.emit()
			var transfer := prep_view.find_child("ConfirmTransfer", true, false) as Button
			_expect(not transfer.disabled and transfer.text.contains("神射手"), "可选择同阶职业神射手")
			transfer.pressed.emit()
			await process_frame
			await process_frame
			_expect(session.get_profile().roster[0].classId == &"sniper" and session.get_profile().roster[0].jobOutfit, "同阶转职保留职业皮")
			_expect(not use_seal.visible and not prep_view.blocks_footer_input(null) and session.get_profile().roster[0].items.size() == inventory_before.size() - 1, "转职完成关闭选择窗并消耗一张证")
			switch.pressed.emit()
			prep_view.find_child("PrepOutfit_default", true, false).pressed.emit()
			await process_frame
			await process_frame
			_expect(not session.get_profile().roster[0].jobOutfit, "换回原装")
			prep_view._select_tab("units")
	var tab_inventory: Button = _button_by_text(prep_view, "背包") if prep_view != null else null
	_expect(tab_inventory != null, "整备应有「背包」页签")
	if tab_inventory == null or units.is_empty():
		return
	tab_inventory.pressed.emit()
	var tab_body: Control = prep_view.find_child("PrepInventory", true, false)
	_expect(prep_view.modulate.a == 1.0 and tab_body.modulate.a == 0.0,
		"切换页签应只渐显中栏内容")
	if units.size() > 1:
		var second_id := String(units[1].get("id", ""))
		var second_unit := prep_view.find_child("PrepUnit_%s" % second_id, true, false) as PixelButton
		_expect(second_unit != null, "整备应可从名册选择第二位单位")
		if second_unit != null:
			second_unit.click_sfx_enabled = false
			second_unit.pressed.emit()
			var other_ranks := prep_view.find_child("PrepWeaponRanks", true, false)
			_expect(other_ranks.get_node("Secondary/Row/Values/Level").text == "Lv.0"
				and other_ranks.get_node("Secondary/Row/Values/Mastery").value == 0
				and other_ranks.get_node("Secondary/Row/Icon").texture != null, "换人后未训练的武器显示零熟练度")
			_expect(prep_view.find_child("PrepName", true, false).text == units[1].name
				and prep_view.find_child("PrepHpBar", true, false).value == units[1].hp
				and prep_view.find_child("PrepMpBar", true, false).value == units[1].mp
				and prep_view.find_child("PrepPortrait", true, false).get_node("Portrait").texture == prep_view.find_child("PrepRosterPreview_" + second_id, true, false).texture,
				"背包页切换队员同步更新右侧头像、生命和法力")
			_expect(String(_srpg_state(campaign).get("selected_unit_id", "")) == second_id, "点击名册后应切换角色")
			_expect(prep_view.modulate.a == 1.0 and tab_body.modulate.a == 0.0,
				"切换角色应只渐显中栏内容")
			var first_unit := prep_view.find_child("PrepUnit_%s" % String(units[0].get("id", "")), true, false) as PixelButton
			_expect(first_unit != null, "整备应能切回首位单位")
			if first_unit != null:
				campaign._srpg.transition_enabled = false
				first_unit.click_sfx_enabled = false
				first_unit.pressed.emit()
				_expect(prep_view.modulate.a == 1.0 and tab_body.modulate.a == 1.0,
					"关闭过渡时应直接显示新角色内容")
				campaign._srpg.transition_enabled = true
	await process_frame
	_expect(String(_srpg_state(campaign).get("active_tab", "")) == "inventory", "背包页签应经 prep.tab 进入 inventory")
	var inventory_model: Array = prep.get("inventory", [])
	var grid: GridContainer = prep_view.find_child("PrepInventoryGrid", true, false) as GridContainer
	_expect(grid != null and grid.get_child_count() == ItemData.inventory_slot_count()
		and grid.find_children("SelectEntry_*", "Button", false, false).size() == inventory_model.size(),
		"个人背包补齐空位，只有真实物品可以选择")
	if not inventory_model.is_empty() and grid != null:
		var first_entry: Dictionary = inventory_model[0]
		var first_cell: Button = grid.get_child(0) as Button
		_expect(first_cell != null, "背包格应为可点击按钮")
		if first_cell != null:
			first_cell.pressed.emit()
			await process_frame
			var prep_sel: Dictionary = campaign.call("_build_srpg_model", "prep")
			_expect(String(prep_sel.get("selected_entry_id", "")) == String(first_entry.get("id", "")),
				"背包格点击应记录选中条目（实际 %s）" % str(prep_sel.get("selected_entry_id", "")))
			var sel: Dictionary = prep_sel.get("selected_entry", {})
			_expect(String(sel.get("name", "")) == String(first_entry.get("name", "")), "选中条目详情应来自真实库存")
	var unit0: Dictionary = campaign.call("_build_srpg_model", "prep").units[0]
	var unit_id := String(unit0.get("id", ""))
	var equippable: Array = []
	for e: Variant in unit0.get("catalog", []):
		if e is Dictionary and bool(e.get("can_equip", false)):
			equippable.append(e)
	_expect(not equippable.is_empty(), "首位单位装备目录应有可装备条目（真实装备规则）")
	if equippable.is_empty():
		return
	var entry: Dictionary = equippable[0]
	for option: Dictionary in equippable:
		if option.slot == "weapon":
			entry = option
			break
	var entry_id := String(entry.get("id", ""))
	var slot_id := String(entry.get("slot", ""))
	var slot_btn: Button = prep_view.find_child("PrepSlot_%s" % slot_id, true, false) as Button
	_expect(slot_btn != null and not slot_btn.disabled, "背包应有 %s 槽位按钮 PrepSlot_%s" % [slot_id, slot_id])
	if slot_btn == null:
		return
	slot_btn.pressed.emit()
	await process_frame
	var panel: Control = prep_view.find_child("PrepEquipPickerPanel", true, false)
	_expect(panel != null, "%s 槽位点击应弹出替换装备面板" % slot_id)
	if panel == null:
		return
	var pick_btn: Button = prep_view.find_child("PrepPick_%s" % entry_id, true, false) as Button
	_expect(pick_btn != null and not pick_btn.disabled, "替换装备面板应含可装备条目 PrepPick_%s" % entry_id)
	if pick_btn == null:
		(panel.get_parent().find_child("PrepPickerClose", true, false) as Button).pressed.emit()
		return
	pick_btn.pressed.emit()
	await process_frame
	await process_frame
	var refreshed: Dictionary = session.get_profile()
	var roster_unit: Dictionary = {}
	for u: Variant in refreshed.get("roster", []):
		if u is Dictionary and String(u.get("id", "")) == unit_id:
			roster_unit = u
	_expect(String(roster_unit.get("equipment", {}).get(slot_id, "")) == entry_id,
		"prep.equip payload(entry_id) 应真实装备并落盘到 %s.%s" % [unit_id, slot_id])
	var outfit := prep_view.find_child("OutfitPreview", true, false)
	if slot_id == "weapon":
		var held := outfit.find_child("HeldWeapon", true, false) as Sprite2D
		_expect(held != null and held.is_visible_in_tree() and not held.texture.get_image().is_invisible()
			and outfit.get_meta("look")[3] == entry.weapon_id, "装备后预览立即显示所选武器")
	_expect(campaign.find_child("CampaignModal", true, false) == null, "合法装备不应弹出错误")
	_expect(prep_view.find_child("PrepEquipPickerPanel", true, false) == null, "装备确认后面板应关闭")
	var prep3: Dictionary = campaign.call("_build_srpg_model", "prep")
	var unit3: Dictionary = {}
	for u: Variant in prep3.get("units", []):
		if String(u.get("id", "")) == unit_id:
			unit3 = u
	_expect(String((unit3.get("equipment", {}) as Dictionary).get(slot_id, {}).get("id", "")) == entry_id,
		"整备模型装备槽应反映真实装备")
	# 卸下：装备槽弹层「卸下当前装备」 payload(unit_id, slot) → 真实卸下。
	slot_btn = prep_view.find_child("PrepSlot_%s" % slot_id, true, false) as Button
	_expect(slot_btn != null, "装备后 %s 槽位按钮应随刷新重建" % slot_id)
	if slot_btn != null:
		slot_btn.pressed.emit()
		await process_frame
		var unequip_btn: Button = prep_view.find_child("PrepPickerUnequip", true, false) as Button
		_expect(unequip_btn != null and not unequip_btn.disabled, "已装备槽应有可用「卸下」按钮")
		if unequip_btn == null:
			return
		unequip_btn.pressed.emit()
		await process_frame
		await process_frame
		var after: Dictionary = session.get_profile()
		var after_unit: Dictionary = {}
		for u: Variant in after.get("roster", []):
			if u is Dictionary and String(u.get("id", "")) == unit_id:
				after_unit = u
		_expect(String((after_unit.get("equipment", {}) as Dictionary).get(slot_id, "")) == "",
			"prep.unequip 应真实卸下 %s.%s" % [unit_id, slot_id])
		if slot_id == "weapon" and EquipmentData.equipped_weapon_id(after_unit) == &"":
			_expect(outfit.find_child("HeldWeapon", true, false) == null, "卸下后预览恢复空手")
		_expect(prep_view.find_child("PrepEquipPickerPanel", true, false) == null, "卸下后面板应关闭")

	var before_smart: Array = session.get_profile().roster
	prep_view.find_child("SmartEquip", true, false).pressed.emit()
	await process_frame
	var single: Array = session.get_profile().roster
	_expect(single[0].get("equipment", {}).get("shield") == &"kiteShield"
		and single.slice(1) == before_smart.slice(1), "智能穿戴只给当前角色装备最优可用盾牌")
	var smart_model: Dictionary = campaign.call("_build_srpg_model", "prep")
	var taken: Array = smart_model.units[1].catalog.filter(func(e): return e.id == "kiteShield")
	_expect(taken.size() == 1 and not taken[0].can_equip and taken[0].reason.contains("穿戴"), "其他队员不可选择已占用装备")
	prep_view.find_child("SmartEquipAll", true, false).pressed.emit()
	await process_frame
	_expect(session.get_profile().roster[1].get("equipment", {}).get("shield") == &"leatherShield", "智能穿戴所有分配剩余盾牌")

	# 商店用例需要剑系职业。重选原同阶职业同样必须消耗一张新证。
	if session.get_profile().roster[0].classId == &"sniper":
		_expect(not session.change_appearance(unit_id, &"swordmaster", false).ok, "不可直接切回原职业")
		session.get("_state").inventory.append({id = ItemData.RECLASS_SEAL, uses = 1})
		_expect(session.change_appearance(unit_id, &"swordmaster", false).ok, "持新证可重新选择同阶剑圣")
	# ③ 整备 → 新商店 → 确认购买 → ESC 回整备。
	var shop_btn := prep_view.find_child("ShopButton", true, false) as SrpgCommandTag
	_expect(shop_btn != null and shop_btn.caption == "商店", "整备应有商店入口")
	if shop_btn != null:
		shop_btn.pressed.emit()
		await process_frame
		var shop: Control = campaign._srpg.get_view("shop")
		_expect(shop != null and shop.visible and campaign._srpg.visible, "prep.shop 应打开 SRPG 商店")
		if shop != null:
			await _test_shop_purchase(campaign, session, shop)
		var ev := InputEventKey.new()
		ev.keycode = KEY_K
		ev.pressed = true
		campaign._unhandled_input(ev)
		await process_frame
		_expect(campaign.call("srpg_screen_id") == "prep" and campaign._srpg.visible and shop != null and not shop.visible,
			"商店按 K 应回到整备屏（shop_return），实际 %s" % str(campaign.call("srpg_screen_id")))
	# 选取已开放星盘的队员。
	var member_id := _star_member(session.get_profile().roster)
	var star_member := prep_view.find_child("PrepUnit_" + member_id, true, false) as Button
	_expect(star_member != null, "名册应有星盘职业")
	if star_member != null:
		star_member.pressed.emit()
		await process_frame
	# 星盘入口、点亮、重置。
	var gold_before := int(session.get_profile().get("gold", 0))
	var skilltree_btn := prep_view.find_child("SkillTreeButton", true, false) as SrpgCommandTag
	_expect(skilltree_btn != null and skilltree_btn.caption == "星盘", "整备应有技能树（星盘）入口")
	if skilltree_btn != null:
		skilltree_btn.pressed.emit()
		await process_frame
		_expect(campaign.call("srpg_screen_id") == "skilltree", "应进入技能树屏")
		var st: Dictionary = campaign.call("_build_srpg_model", "skilltree")
		_expect(not st.placeholder and st.can_unlock and not st.can_reset, "初始星盘有可用星点")
		var stars := campaign._srpg.get_view("skilltree") as Control
		var graph := stars.find_child("SkillGraph", true, false) as SrpgSkillGraph
		for node: Dictionary in st.nodes:
			if node.kind == "skill":
				var button := graph.get_node("SkillNode_" + node.id) as SrpgButton
				button.click_sfx_enabled = false
				button.pressed.emit()
				_expect(stars.modulate.a == 1.0 and graph.selected_node_id == node.id, "选择星盘节点不重复淡入")
				var selected := graph.get_node("SkillNode_" + node.id) as Button
				_expect(selected.get_node("Ornament").self_modulate == UITheme.SRPG_LEY_BLUE
					and not selected.has_node("Selection"), "可激活节点只显示蓝色花纹框")
				for state in ["normal", "pressed", "hover", "focus"]:
					_expect(selected.get_theme_stylebox(state).border_width_left == 0, "可激活节点无额外描边 " + state)
				var cost := stars.find_child("Cost", true, false)
				_expect(cost.get_node("Type").text == "消耗" and cost.get_node("Value").text == "%d MP" % node.mp_cost
					and cost.get_node("Direction").flip_v and cost.get_node("Direction").self_modulate == UITheme.ERROR,
					"星盘消耗显示类型、数值与红色下降图标")
				var reach := stars.find_child("Range", true, false)
				_expect(not reach.get_node("Direction").flip_v and reach.get_node("Direction").self_modulate == UITheme.SRPG_EMERALD,
					"射程显示绿色上升图标")
				graph._pulse.custom_step(0.42)
				_expect(selected.get_node("Ornament").scale.x > 1.0 and selected.get_node("Ornament").modulate.a < 1.0, "选中节点呼吸")

				break
		var unlock := stars.find_child("UnlockButton", true, false) as Button
		_expect(unlock.visible and not unlock.disabled, "第一层可点亮")
		var sfx := root.get_node("Sfx")
		sfx._last_play_at.erase(&"ui_star_unlock")
		var completed := []
		graph.unlock_finished.connect(func(): completed.append(true))
		unlock.pressed.emit()
		await process_frame
		var learned: Dictionary = campaign.call("_build_srpg_model", "skilltree")
		_expect(learned.points == st.points - 1 and learned.nodes[0].state == "unlocked", "点亮扣除一星点")
		var effect: Dictionary = graph._activations.get(learned.nodes[0].id, {})
		_expect(not effect.is_empty(), "点亮成功后才开始连线")
		if not effect.is_empty():
			var animation: Tween = effect.tween
			animation.pause()
			animation.custom_step(0.12)
			_expect(effect.line > 0 and effect.line < 1 and effect.material.get_shader_parameter("progress") == 0.0, "连线时尚未填充")
			animation.custom_step(0.52)
			var fill: float = effect.material.get_shader_parameter("progress")
			_expect(effect.line == 1.0 and fill > 0 and fill < 1 and not sfx._last_play_at.has(&"ui_star_unlock"), "连线后开始填充，尚未播放音效")
			animation.custom_step(1.0)
			_expect(graph._activations.is_empty() and completed.size() == 1 and sfx._last_play_at.has(&"ui_star_unlock"), "填满后播放一次点亮音效")
		var reset := stars.find_child("ResetButton", true, false) as Button
		_expect(reset.visible and not reset.disabled, "已点亮后可重置")
		reset.pressed.emit()
		await process_frame
		var cleared: Dictionary = campaign.call("_build_srpg_model", "skilltree")
		_expect(cleared.points == st.points and not cleared.can_reset, "重置返还星点")
		_expect(completed.size() == 1 and graph._activations.is_empty(), "重置不重播点亮效果")
		_expect(int(session.get_profile().get("gold", 0)) == gold_before, "星盘不消费金币")
		campaign.call("_on_srpg_action", "skilltree.back", {"screen_id": "skilltree", "unit_id": unit_id})
		await process_frame
		_expect(campaign.call("srpg_screen_id") == "prep", "技能树返回应回整备")

	# ④ 整备 → 直接出征（战前简报已移除，不经剧情屏）。
	var launch_btn := prep_view.find_child("PrepLaunchButton", true, false) as SrpgCommandTag
	_expect(launch_btn != null and launch_btn.caption == "开始出征" and not launch_btn.disabled, "整备应有可用的出击按钮（开始出征）")
	if launch_btn == null:
		return
	launch_btn.pressed.emit()
	await process_frame
	_expect(_battle_requested.size() == 1 and String(_battle_requested[0]) == LEVEL0, "出击应直接发出 battle_requested(%s)（不经战前简报，实际 %s）" % [LEVEL0, str(_battle_requested)])
	# 真实出征快照：prepare_battle 先落盘；商店/装备在此期间应被拒绝。
	var attempt: Dictionary = session.list_shop()
	_expect(bool(attempt.get("ok", false)), "出征中商店列表应可读")
	var buy: Dictionary = session.buy_item("hpPotion", 1)
	_expect(not bool(buy.get("ok", true)) and String(buy.get("error", "")).contains("战斗进行中"), "出征中购买应被拒绝（先落盘快照）")
	var battle: Node = current_scene
	_expect(battle != null and battle != campaign and battle.get("battle_ui") != null, "出征应切到真实战场场景")
	if battle == null or battle == campaign or battle.get("battle_ui") == null:
		return
	await battle.battle_ready
	await process_frame
	await process_frame

	_expect(battle.chapter.playerUnits[0].position == confirmed_position, "真实战场应使用确认后的编队")

	# ⑤ 战场全幅 HUD。
	_expect(int(battle.get("_action_history").rewinds_remaining) == 3
		and bool(battle.get("turn_director").tactical_enemy_positioning), "出征应启用自定义悔棋次数与困难战术 AI")
	var ui: Node = battle.battle_ui
	_expect(bool(ui.get("srpg_ui")) and ui.get("srpg_hud") != null and is_instance_valid(ui.get("srpg_hud")), "战场应挂新全幅 HUD")
	_expect(not ui.is_intel_modal_open(), "情报菜单默认隐藏")
	_expect(ui.get_sidebar() != null and ui.get_sidebar().name == "BattleIntelSidebar", "战场情报使用侧栏")
	var board: Node = battle.get("board")
	if board != null and board.get("camera") != null:
		_expect(is_zero_approx(float(board.camera.get("reserved_right_px"))), "B2 相机不应再为侧栏预留取景")
	var player: Dictionary = _pick(battle, &"player")
	var enemy: Dictionary = _pick(battle, &"enemy")
	_expect(not player.is_empty() and not enemy.is_empty(), "战场缺少测试单位")
	if player.is_empty() or enemy.is_empty():
		return
	var hud_model: Dictionary = battle.call("_build_hud_model")
	print("[diag] hud_model phase=%s turn=%s units=%d/%d selected=%s commands=%s mode=%s detail=%s" % [
		str(hud_model.get("phase", "")), str(hud_model.get("turn", "")), (hud_model.get("units", []) as Array).size(),
		(battle.get("turn").units as Array).size(), str(hud_model.get("selected_unit_id", "")), str(hud_model.get("commands", [])),
		str(battle.get("mode")), str(battle.battle_ui.call("is_unit_detail_open"))])
	_expect(String(hud_model.get("phase_key", hud_model.get("phase", ""))) == "player" and int(hud_model.get("turn", 0)) == 1, "HUD 模型应取真实回合状态（实际 phase=%s turn=%s）" % [str(hud_model.get("phase", "")), str(hud_model.get("turn", ""))])
	_expect(String(hud_model.get("objective", "")) != "", "HUD 应显示真实胜利条件")
	_expect((hud_model.get("units", []) as Array).size() == (battle.get("turn").units as Array).size(), "HUD 单位列表应等于真实参战单位")
	_expect(String(hud_model.get("selected_unit_id", "")) == "", "未选中时不应有选中单位（实际 %s）" % str(hud_model.get("selected_unit_id", "")))
	for c: Variant in hud_model.get("commands", []):
		if String((c as Dictionary).get("id", "")) != "panel":
			_expect(not bool((c as Dictionary).get("enabled", true)), "未选中时单位指令应禁用（%s）" % str((c as Dictionary).get("id", "")))
	# 行动序头像点选：真实 _select_unit。
	battle.call("_hud_select_unit", String(player.get(&"id", "")))
	await process_frame
	_expect(int(battle.get("mode")) == 1, "头像点选应进入选中态（Mode.UNIT_SELECTED）")
	var sel_model: Dictionary = battle.call("_build_hud_model")
	var command_ids: Array = []
	for c: Variant in sel_model.get("commands", []):
		command_ids.append(String(c.get("id", "")))
	# 场景一（远敌）：夹具出生位最近敌也在武器射程外 → 战技顶位、不得出现攻击。
	_expect(command_ids == ["skill", "item", "wait", "cancel", "panel"],
		"远敌选中态指令应为 [战技,物品,待机,取消,情报面板]（实际 %s）" % str(command_ids))
	_expect(_command_enabled(sel_model, "skill") and _command_enabled(sel_model, "wait"),
		"远敌时战技与待机应可用（实际 %s）" % str(command_ids))
	# 场景二（近敌）：真实 grid.place_unit 把敌人临时挪进武器射程内的合法空格，
	# 重新走 _hud_select_unit → _build_hud_model：攻击顶位、不得出现战技。
	var enemy_origin: Vector2i = enemy[&"position"]
	var enemy_had_facing: bool = enemy.has(&"facing")
	var enemy_facing: Variant = enemy.get(&"facing", null)
	var reach: Array = ProfessionData.unit_attack_range(player)
	var stand: Vector2i = _free_cell_in_reach(battle.get("grid"), player, reach)
	_expect(stand.x >= 0, "应能在武器射程内找到合法空格（reach=%s）" % str(reach))
	if stand.x >= 0:
		print("[diag] near-stand cell=%s reach=%s origin=%s" % [str(stand), str(reach), str(enemy_origin)])
		var bgrid = battle.get("grid")
		bgrid.place_unit(enemy, stand.x, stand.y)
		battle.call("_hud_select_unit", String(player.get(&"id", "")))
		await process_frame
		_expect(int(battle.get("mode")) == 1, "近敌场景应仍处选中态（Mode.UNIT_SELECTED）")
		var near_model: Dictionary = battle.call("_build_hud_model")
		var near_ids: Array = []
		for c: Variant in near_model.get("commands", []):
			near_ids.append(String(c.get("id", "")))
		_expect(near_ids == ["attack", "item", "wait", "cancel", "panel"],
			"近敌选中态指令应为 [攻击,物品,待机,取消,情报面板]（实际 %s）" % str(near_ids))
		_expect(_command_enabled(near_model, "attack") and _command_enabled(near_model, "wait"),
			"近敌时攻击与待机应可用（实际 %s）" % str(near_ids))
		# 恢复占位/位置/朝向与选中态，再走预测。
		bgrid.place_unit(enemy, enemy_origin.x, enemy_origin.y)
		if enemy_had_facing:
			enemy[&"facing"] = enemy_facing
		else:
			enemy.erase(&"facing")
		battle.call("_hud_select_unit", String(player.get(&"id", "")))
		await process_frame
		_expect(String(bgrid.unit_at(enemy_origin.x, enemy_origin.y).get(&"id", "")) == String(enemy.get(&"id", ""))
			and String(bgrid.unit_at(player[&"position"].x, player[&"position"].y).get(&"id", "")) == String(player.get(&"id", "")),
			"临时挪位后敌人与我方占位都应复原")
	_expect(bool(sel_model.get("can_end_turn", false)), "我方回合应可结束回合")
	# 预测条：权威 CombatSystem.preview → 剩余 HP 按结算序列推演；真实立绘；详情卡可展开。
	var prev: Dictionary = CombatSystem.preview(player, enemy, 0, 0, (battle.get("grid").units as Dictionary).values())
	ui.call("_show_preview_panel", player, enemy, prev)
	await process_frame
	var forecast: Dictionary = ui.call("get_srpg_forecast")
	_expect(not forecast.is_empty(), "预测条应展示交锋预测")
	var f_atk: Dictionary = forecast.get("attacker", {})
	var f_def: Dictionary = forecast.get("defender", {})
	_expect(SrpgAssets.portrait(String(f_atk.get("portrait", ""))) != null,
		"预测条应能加载角色或阵营立绘（实际 %s）" % str(f_atk.get("portrait", "")))
	var player_label := CharacterNames.display(String(player.name))
	_expect(String(f_atk.get("name", "")) == player_label, "预测条显示角色实名")
	_expect(int(f_atk.get("hp", -1)) == int(player.get(&"hp", -2)),
		"预测条攻方 HP 应取真实单位")
	_expect(int(f_atk.get("remaining_hp", -1)) >= 0 and int(f_atk.get("remaining_hp", -1)) <= int(player.get(&"hp", 0)), "攻方剩余 HP 应在 [0, hp]")
	_expect(int(f_def.get("remaining_hp", -1)) >= 0 and int(f_def.get("remaining_hp", -1)) <= int(enemy.get(&"hp", 0)), "目标剩余 HP 应在 [0, hp]")
	_expect(String(forecast.get("advantage_text", "")).begins_with("假定命中"), "预测应标明假定命中")
	_expect(not forecast.has("skill_icon") and not f_atk.has("skills") and not f_def.has("skills"), "普攻预测不附带技能图标或技能列表")
	# 首击击倒 → 无反击：攻方余量不变、目标 0。
	var ko_enemy := enemy.duplicate(true)
	ko_enemy[&"hp"] = 1
	var prev_ko: Dictionary = CombatSystem.preview(player, ko_enemy, 0, 0, (battle.get("grid").units as Dictionary).values())
	if int(prev_ko.get(&"atkDmg", 0)) >= 1:
		var fc_ko: Dictionary = SrpgBattleAdapter.forecast_combat(player, ko_enemy, prev_ko, battle.get("grid"))
		_expect(int((fc_ko.get("defender", {}) as Dictionary).get("remaining_hp", -1)) == 0, "首击击倒：目标剩余应为 0")
		_expect(int((fc_ko.get("attacker", {}) as Dictionary).get("remaining_hp", -1)) == int(player.get(&"hp", 0)), "首击击倒：无反击，攻方余量不变")
		_expect(int((fc_ko.get("defender", {}) as Dictionary).get("damage", -1)) == 0, "首击击倒：目标伤害应为 0")
	# 法杖 / 无反击：目标伤害为 0，不伪造反击扣血。
	var expected_counter: bool = CombatSystem._in_range(player, enemy) \
		and StringName(WeaponData.unit_weapon(enemy).get(&"type", &"")) != &"staff" and int(prev.get(&"defDmg", 0)) > 0
	_expect(int(f_def.get("damage", -1)) > 0 == expected_counter, "反击伤害显示应与权威反击可用性一致（damage=%d）" % int(f_def.get("damage", -1)))
	_expect((ui.get("preview_container") as Node).get_child_count() == 0, "新布局默认不弹旧详情卡（不占战场）")
	ui.call("set_preview_detail", true)
	await process_frame
	_expect((ui.get("preview_container") as Node).get_child_count() == 1 and ui.call("is_preview_open"), "详情卡应可展开")
	ui.call("set_preview_detail", false)
	await process_frame
	_expect((ui.get("preview_container") as Node).get_child_count() == 0 and not ui.call("get_srpg_forecast").is_empty(), "收起详情卡不应清空预测条")
	# 情报菜单保留预测数据、屏蔽战场输入，并通过原 HUD 入口与 I / Esc 操作。
	battle.call("_hud_command", "panel", "")
	await process_frame
	_expect(ui.is_intel_modal_open() and not ui.is_over_ui(Vector2(2, 2)), "情报菜单无全屏遮罩")
	var intel_modal: Control = ui.get_sidebar()
	var categories := intel_modal.get_node("%IntelMenu") as VBoxContainer
	_expect(categories.is_visible_in_tree() and not ui.srpg_hud.get_node("BattleCommands").visible,
		"情报分类替换原指令")
	var tabs := intel_modal.get_node("%InfoTabs") as TabContainer
	_expect(tabs.get_tab_count() == 6 and not tabs.tabs_visible, "隐藏原横向页签")
	categories.get_node("Info").pressed.emit()
	_expect(tabs.is_visible_in_tree() and tabs.current_tab == 1, "点击情报显示对应内容")
	var summary := intel_modal.find_child("BattleIntelForecast", true, false) as Label
	_expect(summary != null and summary.visible and summary.text.contains(player_label), "情报菜单显示真实预测")
	_expect((ui.get("preview_container") as Node).get_child_count() == 0, "打开情报菜单时保持旧预测卡收起")
	var close := intel_modal.find_child("BattleIntelClose", true, false) as Button
	_expect(close != null and close.has_focus(), "进入情报详情时聚焦返回按钮")
	if close != null:
		close.pressed.emit()
	_expect(categories.is_visible_in_tree() and not tabs.is_visible_in_tree(), "详情返回分类")
	categories.get_node("Back").pressed.emit()
	_expect(not ui.is_intel_modal_open(), "返回原指令")
	var intel_key := InputEventKey.new()
	intel_key.keycode = KEY_I
	intel_key.pressed = true
	battle.call("_unhandled_input", intel_key)
	_expect(ui.is_intel_modal_open(), "I 键应打开情报菜单")
	var battle_mode: int = battle.get("mode")
	var end_turn_key := InputEventKey.new()
	end_turn_key.keycode = KEY_E
	end_turn_key.pressed = true
	battle.call("_unhandled_input", end_turn_key)
	_expect(battle.get("mode") == battle_mode and (battle.get("turn").phase == &"player"), "情报菜单打开时 E 键不得结束回合")
	battle.call("_on_cancel")
	_expect(not ui.is_intel_modal_open() and battle.get("mode") == battle_mode, "Esc 只关闭情报菜单并保留战斗状态")
	_expect(not (ui.get_srpg_forecast() as Dictionary).is_empty(), "关闭情报菜单保留原预测条")
	ui.call("close_preview")
	_expect((ui.call("get_srpg_forecast") as Dictionary).is_empty(), "关闭预测应清空预测条")
	# HUD 待机：真实状态机（hasActed + 行动记录）。
	battle.call("_hud_command", "wait", String(player.get(&"id", "")))
	await process_frame
	_expect(bool(player.get(&"hasActed", false)), "HUD 待机应标记单位已行动")
	_expect((battle.get("_action_history").labels() as Array).size() == 1, "HUD 待机应记一条行动记录")
	_expect(int(battle.get("mode")) == 0, "待机后应回到空闲态")
	_expect(String(String(battle.get("battle_ui").phase_label.text)).contains("我方行动"), "旧 phase_label 别名仍可用")
	battle.call("_hud_undo")
	_expect(ui.is_intel_modal_open() and player.hasActed and battle._action_history.rewinds_remaining == 3,
		"打开回溯菜单不改变行动状态或消耗次数")
	ui._hud.history_list.get_node("RewindLatest").pressed.emit()
	_expect(player.hasActed and battle._action_history.rewinds_remaining == 3, "预览不扣次数")
	ui.get_sidebar().get_node("%RewindConfirm").pressed.emit()
	await create_timer(0.65).timeout
	_expect(not bool(player.get(&"hasActed", false)) and int(battle.get("_action_history").rewinds_remaining) == 2,
		"战场 HUD 悔棋应恢复行动并从真实次数扣减")
	# 放弃出征：幂等结算 → 回冒险结算屏（真实 Campaign.tscn 重进）。
	var token: String = String((root.get_node("SceneArgs").battle_args as Dictionary).get("campaign_token", ""))
	_expect(token != "", "出征应带真实 token")
	battle.call("_on_result_presentation_finished", &"abandon", true)
	await process_frame
	await process_frame
	var back: Node = current_scene
	_expect(back != null and back != battle and back.get("srpg_ui") != null, "放弃后应回冒险入口（Campaign.tscn）")
	if back == null or back == battle or back.get("srpg_ui") == null:
		return
	await process_frame
	await process_frame
	_expect(back.call("srpg_screen_id") == "results", "回冒险应落到结算屏（实际 %s）" % str(back.call("srpg_screen_id")))
	var results: Dictionary = back.call("_build_srpg_model", "results")
	_expect(String(results.get("outcome", "")) == "abandon" and bool(results.get("persisted", false)), "结算屏应展示真实放弃回执（已落盘）")
	_expect(bool(results.get("can_retry", false)), "放弃后可再次出击")
	_expect(String(session.get_last_result().get("result", "")) == "abandon", "会话应保存真实结算回执")
	var retry: Dictionary = session.settle_battle(token, &"abandon", {})
	_expect(bool(retry.get("ok", true)), "重复结算应幂等")
	var cont: Button = _button_by_text(back._srpg.get_view("results"), "继续征程")
	_expect(cont != null, "结算屏应有继续按钮")
	if cont != null:
		cont.pressed.emit()
		await process_frame
	_expect(back.call("srpg_screen_id") == "worldmap" and session.get_last_result().is_empty(), "结算继续应回战略地图并清回执")
	var buy2: Dictionary = session.buy_item("hpPotion", 1)
	_expect(not String(buy2.get("error", "")).contains("战斗进行中"), "结算后商店应解除出征锁定（错误=%s）" % str(buy2.get("error", "")))
	await _test_settings(back)
	back.call("_on_srpg_action", "map.back", {"screen_id": "worldmap"})
	await process_frame
	_expect(session.get_profile().is_empty() and back.call("srpg_screen_id") == "title", "地图返回应离开档案回标题")
	await _test_read_saves(back, session)
	back.queue_free()
	await process_frame


func _test_settings(campaign: Control) -> void:
	var map_view: Control = campaign._srpg.get_view("worldmap")
	(map_view.find_child("MapSettingsButton", true, false) as Button).pressed.emit()
	await process_frame
	_expect(campaign.call("srpg_screen_id") == "settings", "战略地图应打开系统设置")
	var view: Control = campaign._srpg.get_view("settings")
	if view == null or _settings == null:
		return
	_settings.set_volume("music_volume", 100)
	campaign.call("_refresh_srpg")
	(view.find_child("Setting_music_volume_previous", true, false) as Button).pressed.emit()
	_expect(is_equal_approx(view.modulate.a, 1.0), "同页刷新不能重新淡入 Setting_music_volume_previous")
	await process_frame
	_expect(_settings.get_volume("music_volume") == 95, "音量调节应写入真实设置")
	var bus := AudioServer.get_bus_index("Music")
	_expect(bus >= 0 and is_equal_approx(AudioServer.get_bus_volume_linear(bus), 0.95), "背景音乐总线应立即应用音量")
	var cfg := ConfigFile.new()
	_expect(cfg.load(SETTINGS_CFG) == OK and cfg.get_value("audio", "music_volume", -1) == 95, "音量应持久化")
	(view.find_child("SettingsTab_game", true, false) as Button).pressed.emit()
	var before := bool(_settings.get("battle_immersive_presentation"))
	(view.find_child("Setting_battle_immersive_presentation_next", true, false) as Button).pressed.emit()
	_expect(is_equal_approx(view.modulate.a, 1.0), "同页刷新不能重新淡入 Setting_battle_immersive_presentation_next")
	await process_frame
	_expect(bool(_settings.get("battle_immersive_presentation")) != before, "游戏页签应能切换沉浸式演出")
	(view.find_child("SettingsTab_general", true, false) as Button).pressed.emit()
	var was_fullscreen := bool(_settings.get("fullscreen"))
	(view.find_child("Setting_fullscreen_next", true, false) as Button).pressed.emit()
	await process_frame
	_expect(bool(_settings.get("fullscreen")) != was_fullscreen, "通用页签应切换显示模式")
	(view.find_child("SettingsTab_controls", true, false) as Button).pressed.emit()
	var binding := view.find_child("Binding_accept", true, false) as Button
	binding.pressed.emit()
	var input := InputEventKey.new()
	input.pressed = true
	input.keycode = KEY_W
	root.push_input(input, true)
	_expect("冲突" in view._description.text and binding.text == "J", "确认键与上移冲突时保留旧键并提示")
	input.keycode = KEY_U
	root.push_input(input, true)
	_expect(binding.text == "U" and input.is_action_pressed("ui_accept") and cfg.load(SETTINGS_CFG) == OK
		and cfg.get_value("controls", "accept") == KEY_U, "成功改键同步 UI 与配置")
	(view.find_child("ResetSettingsButton", true, false) as Button).pressed.emit()
	_expect(is_equal_approx(view.modulate.a, 1.0), "同页刷新不能重新淡入 ResetSettingsButton")
	await process_frame
	_expect(_settings.get_volume("music_volume") == 100 and _settings.battle_immersive_presentation and not _settings.fullscreen,
		"恢复默认应覆盖全部设置页签")
	_expect(not input.is_action_pressed("ui_accept") and _settings.key_bindings.is_empty(), "恢复默认按键")
	var cancel := InputEventAction.new()
	cancel.action = "ui_cancel"
	cancel.pressed = true
	campaign.call("_unhandled_input", cancel)
	_expect(campaign.call("srpg_screen_id") == "worldmap", "设置返回应回战略地图")


func _test_read_saves(campaign: Control, session: Node) -> void:
	var profiles: Array = session.list_profiles()
	_expect(not profiles.is_empty(), "应存在可读取的冒险存档")
	if profiles.is_empty():
		return
	var profile: Dictionary = profiles[0]
	var id := str(profile["id"])
	var title: Control = campaign._srpg.get_view("title")
	(title.find_child("TitleSavesButton", true, false) as Button).pressed.emit()
	await process_frame
	var view: Control = campaign._srpg.get_view("saves")
	var slot := view.find_child("SaveSlot_" + id, true, false) as Button
	_expect(slot != null and slot.button_pressed, "最近可读档应在读取页选中")
	(view.find_child("CopySaveButton", true, false) as Button).pressed.emit()
	var modal := campaign.find_child("CampaignModal", true, false)
	_expect(modal != null, "复制存档应打开命名弹窗")
	if modal == null:
		return
	modal.call("close", "confirm")
	await process_frame
	var copy_id := ""
	for entry: Dictionary in session.list_profiles():
		if str(entry["id"]) != id and str(entry["name"]) == str(profile["name"]).left(29) + " 副本":
			copy_id = str(entry["id"])
			_expect(entry["difficulty"] == profile["difficulty"] and entry["completed_count"] == profile["completed_count"],
				"副本应保留难度和通关进度")
	_expect(not copy_id.is_empty() and session.get_profile().is_empty(), "复制应创建独立档案并保持当前会话")
	if copy_id.is_empty():
		return
	(view.find_child("SaveSlot_" + copy_id, true, false) as Button).grab_focus()
	(view.find_child("DeleteSaveButton", true, false) as Button).pressed.emit()
	campaign.find_child("CampaignModal", true, false).call("close", "cancel")
	_expect(session.list_profiles().any(func(entry: Dictionary) -> bool: return str(entry["id"]) == copy_id), "取消删除应保留副本")
	(view.find_child("DeleteSaveButton", true, false) as Button).pressed.emit()
	campaign.find_child("CampaignModal", true, false).call("close", "confirm")
	await process_frame
	_expect(not session.list_profiles().any(func(entry: Dictionary) -> bool: return str(entry["id"]) == copy_id), "确认删除应移除副本")
	(view.find_child("SaveSlot_" + id, true, false) as Button).grab_focus()
	(view.find_child("LoadSaveButton", true, false) as Button).pressed.emit()
	_expect(campaign.call("srpg_screen_id") == "worldmap" and str(session.get_profile().get("id", "")) == id,
		"读取应加载选定真实档案并进入战略地图")


func _test_shop_purchase(campaign: Control, session: Node, shop: Control) -> void:
	var buy := shop.find_child("ShopBuy", true, false) as Button
	_expect(buy != null and buy.disabled, "新档金币不足时商品不可购买")
	if buy == null:
		return
	var state: Dictionary = session.get("_state")
	state["gold"] = 150
	campaign.call("_refresh_srpg")
	var weapon_tab := shop.find_child("ShopTab_weapons", true, false) as Button
	var item_tab := shop.find_child("ShopTab_items", true, false) as Button
	var next_category := InputEventAction.new()
	next_category.action = "ui_right"
	next_category.pressed = true
	item_tab.gui_input.emit(next_category)
	_expect(weapon_tab.button_pressed and shop.find_child("ShopItem_mpPotion", true, false) == null and not buy.disabled,
		"右键切到武器页，首位队员可购买铁剑")
	var frames := shop.find_children("ShopStockFrame", "TextureRect", true, false)
	_expect(frames.size() >= 3 and frames[0].self_modulate != frames[1].self_modulate
		and frames[1].self_modulate != frames[2].self_modulate, "武器前三档品质边框应有区别")
	_expect(not shop.find_child("ShopSell", true, false).visible, "武器页隐藏卖出快捷键")
	buy.pressed.emit()
	var weapon_modal := campaign.find_child("CampaignModal", true, false)
	(weapon_modal.find_child("Action_cancel", true, false) as Button).pressed.emit()
	_expect(session.get_profile().gold == 150, "武器交易取消不扣款")
	item_tab.pressed.emit()
	var potion := shop.find_child("ShopItem_mpPotion", true, false) as Button
	if potion == null:
		_expect(false, "返回道具页应显示真实商品")
		return
	var icon := potion.find_child("ShopStockIcon", true, false) as TextureRect
	_expect(icon != null and icon.texture == ItemData.item_icon(&"mpPotion"), "货架显示真实商品图标")
	var buy_balance := shop.find_child("ShopBuyBalance", true, false) as Label
	var initial_balance := buy_balance.text
	potion.mouse_entered.emit()
	_expect(not potion.button_pressed and buy_balance.text == initial_balance, "悬停不改变选中商品和报价")
	potion.pressed.emit()
	var sell_balance := shop.find_child("ShopSellBalance", true, false) as Label
	_expect(buy_balance.text == "余额  30 G", "购买前显示扣除药剂价格后的余额")
	_expect(not buy.disabled, "余额充足且未售罄时可以购买")
	var before: Array = session.get_profile()["inventory"]
	buy.pressed.emit()
	var confirm_modal: Control = campaign.find_child("CampaignModal", true, false)
	_expect(confirm_modal != null and confirm_modal.find_child("SrpgModalPanel", true, false) != null,
		"购买确认使用 SRPG 弹窗")
	if confirm_modal == null:
		return
	_expect(confirm_modal.find_child("ModalMessage", true, false).text.contains("150 G → 30 G"), "确认框和购买预览一致")
	(confirm_modal.find_child("Action_cancel", true, false) as Button).pressed.emit()
	_expect(int(session.get_profile()["gold"]) == 150 and session.get_profile()["inventory"] == before,
		"取消购买不扣款、不入库")
	var coins := root.get_node("Sfx").get("_coin_player") as AudioStreamPlayer
	var thanks := shop.find_child("ShopTradeVoice", true, false) as AudioStreamPlayer
	var funds := shop.find_child("ShopFunds", true, false) as Label
	_expect(not thanks.playing and funds.text == "150 G", "取消购买不播放致谢、不改变资金")
	buy.pressed.emit()
	confirm_modal = campaign.find_child("CampaignModal", true, false)
	(confirm_modal.find_child("Action_confirm", true, false) as Button).pressed.emit()
	_expect(coins.playing and coins.stream == preload("res://assets/audio/sfx/tactics/shop_coin_pay.wav"), "确认购买播放付款金币声")
	_expect(not thanks.playing, "付款金币声先于店主致谢")
	var countdown := shop.get("_funds_tween") as Tween
	if countdown != null:
		countdown.custom_step(0.15)
		_expect(funds.text.to_int() < 150 and funds.text.to_int() > 30, "资金逐步递减")
		countdown.custom_step(0.5)
	else:
		_expect(false, "购买应启动资金递减动画")
	_expect(funds.text == "30 G", "递减结束显示实际余额")
	await create_timer(0.55).timeout
	_expect(thanks.playing and thanks.stream.get_length() > 0, "购买成功播放店主致谢")
	coins.stop()
	thanks.stop()
	var bubble := shop.find_child("ShopFeedback", true, false) as Label
	var receipt := bubble.text
	await create_timer(1.5).timeout
	campaign.call("_refresh_srpg")
	_expect(receipt.contains("谢谢你") and bubble.text == receipt, "购买反馈超过原定时并刷新货架后仍保留")
	var purchased: Dictionary = session.get_profile()
	_expect(int(purchased["gold"]) == 30 and purchased["inventory"].size() == before.size() + 1
		and str(purchased["inventory"].back()["id"]) == "mpPotion", "购买实际扣款并增加档案库存")
	var shop_model: Dictionary = campaign._srpg.get_screen_model("shop")
	var stock: Array = shop_model["stock"]
	var bought: Dictionary = stock.filter(func(entry: Dictionary) -> bool: return entry["id"] == "mpPotion").front()
	_expect(int(shop_model["gold"]) == 30 and int(bought["remaining"]) == 1 and buy.disabled,
		"购买后刷新余额、限购数和按钮状态")
	_expect(buy_balance.text == "还差 90 G" and sell_balance.text == "余额  90 G", "购买后更新缺口和卖出预览")
	var sell := shop.find_child("ShopSell", true, false) as Button
	_expect(sell != null and not sell.disabled, "拥有商品后应可卖出")
	if sell == null or sell.disabled:
		return
	sell.pressed.emit()
	var sell_modal := campaign.find_child("CampaignModal", true, false)
	_expect(sell_modal != null, "卖出应有确认")
	if sell_modal == null:
		return
	(sell_modal.find_child("Action_cancel", true, false) as Button).pressed.emit()
	_expect(session.get_profile()["inventory"] == purchased["inventory"], "取消卖出应保留库存")
	_expect(not coins.playing and not thanks.playing and funds.text == "30 G", "取消卖出不播放语音、不改变资金")
	sell.pressed.emit()
	sell_modal = campaign.find_child("CampaignModal", true, false)
	(sell_modal.find_child("Action_confirm", true, false) as Button).pressed.emit()
	_expect(coins.playing and coins.stream == preload("res://assets/audio/sfx/tactics/shop_coin_gain.wav"), "确认卖出播放到账金币声")
	_expect(not thanks.playing, "到账金币声先于收购语音")
	var count_up := shop.get("_funds_tween") as Tween
	if count_up != null:
		count_up.custom_step(0.15)
		_expect(funds.text.to_int() > 30 and funds.text.to_int() < 90, "卖出资金逐步递增")
		count_up.custom_step(0.5)
	_expect(funds.text == "90 G", "递增结束显示实际余额")
	await create_timer(0.55).timeout
	_expect(thanks.playing and thanks.stream in shop.SELL_VOICES, "卖出成功播放店主收购语音")
	coins.stop()
	thanks.stop()
	var sold: Dictionary = session.get_profile()
	_expect(int(sold["gold"]) == 90 and sold["inventory"].size() == before.size(), "卖出应入账半价并减少一件库存")
	var fresh := SessionScript.new()
	fresh.configure_store_dir(ROOT)
	var loaded := fresh.load_profile(str(sold["id"]))
	_expect(loaded.ok and fresh.get_profile()["inventory"] == sold["inventory"] and int(fresh.get_profile()["gold"]) == 90,
		"卖出后重载应保留金币与库存")
	fresh.free()
	state = session.get("_state")
	state.gold = 300
	campaign.call("_refresh_srpg")
	shop.restore_trade_selection("hpPotion")
	buy.pressed.emit()
	var bulk := campaign.find_child("CampaignModal", true, false)
	await process_frame
	await process_frame
	var heading := bulk.find_child("ModalTitle", true, false) as Label
	_expect(heading.is_visible_in_tree() and heading.text.contains("购买确认") and heading.size == Vector2(288, 38)
		and bulk.find_child("ModalDivider", true, false).is_visible_in_tree(), "买卖框显示统一渐变标题栏与分隔线")
	_expect(bulk.find_child("OrnateBorder", true, false).is_visible_in_tree(), "交易框使用统一装饰边框")
	var quantity := bulk.find_child("TradeQuantity", true, false) as HSlider
	_expect(quantity.is_visible_in_tree() and quantity.value == 1 and quantity.max_value == 3, "按资金限制购买数量")
	quantity.value = 2
	_expect(bulk.find_child("ModalMessage", true, false).text.contains("300 G → 140 G"), "购买两件更新总价")
	bulk.close("confirm")
	_expect(session.get_profile().gold == 140 and session.get_profile().inventory.size() == sold.inventory.size() + 2, "批量买入两件")
	sell.pressed.emit()
	bulk = campaign.find_child("CampaignModal", true, false)
	quantity = bulk.find_child("TradeQuantity", true, false) as HSlider
	_expect(quantity.value == 1 and quantity.max_value >= 2, "卖出默认一件且受库存限制")
	quantity.value = 2
	_expect(bulk.find_child("ModalMessage", true, false).text.contains("140 G → 220 G"), "卖出两件更新总价")
	bulk.close("confirm")
	_expect(session.get_profile().gold == 220 and session.get_profile().inventory.size() == sold.inventory.size(), "批量卖出两件")
	state = session.get("_state")
	state.gold = 300
	state.roster[0].weaponBag[0].uses = 23
	var bag_before: Array = state.roster[0].weaponBag.duplicate(true)
	campaign.call("_refresh_srpg")
	weapon_tab.pressed.emit()
	buy.pressed.emit()
	(campaign.find_child("CampaignModal", true, false).find_child("Action_confirm", true, false) as Button).pressed.emit()
	await process_frame
	var armed: Dictionary = session.get_profile()
	_expect(armed.gold == 180 and armed.roster[0].weaponBag.slice(0, -1) == bag_before
		and armed.roster[0].weaponBag.back().id == &"ironSword" and armed.roster[0].weaponBag.back().uses == 46, "武器页购买满耐久铁剑，直接放入指定单位背包")
	var repair_tab := shop.find_child("ShopTab_repairs", true, false) as Button
	repair_tab.pressed.emit()
	_expect(not buy.disabled and buy.text.contains("维修") and not sell.visible, "维修页显示维修按钮")
	buy.pressed.emit()
	(campaign.find_child("CampaignModal", true, false).find_child("Action_confirm", true, false) as Button).pressed.emit()
	await process_frame
	var repaired: Dictionary = session.get_profile()
	_expect(repaired.gold == 150 and repaired.roster[0].weaponBag[0].uses == 46 and buy.disabled, "半损铁剑收取 30 金币并在修满后移出维修列表")
	var forge_tab := shop.find_child("ShopTab_forge", true, false) as Button
	forge_tab.pressed.emit()
	_expect(not buy.disabled and buy.text.contains("强化"), "强化页显示本件武器的报价")
	buy.pressed.emit()
	(campaign.find_child("CampaignModal", true, false).find_child("Action_confirm", true, false) as Button).pressed.emit()
	await process_frame
	var forged: Dictionary = session.get_profile()
	_expect(forged.gold == 90 and forged.roster[0].weaponBag[0].get("upgrade") == 1, "强化指定背包格扣除 60 金币")
	item_tab.pressed.emit()



func _srpg_state(campaign: Node) -> Dictionary:
	return campaign.get("_srpg_state")


func _pick(battle: Node, faction: StringName) -> Dictionary:
	for unit_value: Variant in (battle.get("grid").units as Dictionary).values():
		var unit: Dictionary = unit_value
		if unit.get(&"faction", &"") == faction and not bool(unit.get(&"isDead", false)):
			return unit
	return {}


func _command_enabled(model: Dictionary, id: String) -> bool:
	for c: Variant in model.get("commands", []):
		if String((c as Dictionary).get("id", "")) == id:
			return bool((c as Dictionary).get("enabled", false))
	return false


## 在武器射程（Manhattan 距离 reach[0]..reach[1]）内找一个可站立且无单位占位的空格。
func _free_cell_in_reach(grid, unit: Dictionary, reach: Array) -> Vector2i:
	var origin: Vector2i = unit[&"position"]
	for d: int in range(maxi(1, int(reach[0])), int(reach[1]) + 1):
		for dx: int in range(-d, d + 1):
			var dy: int = d - absi(dx)
			for sgn: int in [-1, 1]:
				var cell: Vector2i = Vector2i(origin.x + dx, origin.y + dy * sgn)
				if grid.can_stand(cell.x, cell.y) and grid.unit_at(cell.x, cell.y).is_empty():
					return cell
	return Vector2i(-1, -1)


# ============================================================
# 战斗预测的权威结算
# ============================================================
func _check_troop_portraits(panel: SrpgCombatForecast, attacker: Dictionary, target: Dictionary) -> void:
	var card := preload("res://ui/layouts/turn_card.tscn").instantiate()
	var rect := panel.find_child("ForecastPortraitRight", true, false) as TextureRect
	var enemy := target.duplicate(true)
	var preview := CombatSystem.preview(attacker, enemy, 0, 0)
	# 同一职业换用不同兵种图集，不应沿用上一张立绘或职业默认角色。
	for asset in ["unit_bandit_raider", "unit_crossbowman", "unit_elf_archer", "unit_heavy_knight",
			"unit_imperial_cavalry", "unit_imperial_halberdier", "unit_imperial_soldier",
			"unit_theocracy_cleric", "unit_theocracy_lancer", "unit_wyvern_rider"]:
		enemy.assetId = StringName(asset)
		var path := "res://assets/characters/busts/%s.webp" % asset
		card.set_unit(SrpgBattleAdapter.unit_hud_model(enemy))
		var bust: Texture2D = card.get_node("Window/Portrait").texture
		_expect(bust != null and bust.resource_path == path, "行动栏加载专属半身像 " + asset)
		if bust != null:
			var bounds := bust.get_image().get_used_rect()
			_expect(bounds.position.x > 0 and bounds.end.x < bust.get_width() and bounds.end.y == bust.get_height(),
				"半身像两侧透明且底部贴边 " + asset)
		var combat := SrpgBattleAdapter.forecast_combat(attacker, enemy, preview, null)
		var skill := SrpgBattleAdapter.forecast_skill(attacker, enemy, &"fireball", {}, null)
		for prediction in [combat, skill]:
			panel.show_forecast(prediction)
			_expect(prediction.defender.portrait == path and rect.texture != null and rect.texture.resource_path == path,
				"普攻和技能预测显示对应兵种 " + asset)
	card.free()


func _check_cavalry_forecast(panel: SrpgCombatForecast, attacker: Dictionary) -> void:
	const Paths := preload("res://scripts/studio/archive_paths.gd")
	const MAP := "maps/c52a779c-c28a-446f-88bb-568d2b04f0d5"
	const BUST := "res://assets/characters/busts/unit_imperial_cavalry.webp"
	var project := Paths.data_root().path_join("projects/" + Paths.BUILTIN_PROJECT_ID)
	var doc := Workspace.read_document(project.path_join(MAP))
	var rect := panel.find_child("ForecastPortraitRight", true, false) as TextureRect
	for difficulty in ["squire", "regular"]:
		var raw: Dictionary = doc.difficultyUnits[difficulty].enemyUnits.front()
		var prof := ProfessionData.get_profession(StringName(raw["class"]))
		var rider := UnitFactory.create_random_unit(&"rider", raw.name, &"enemy", int(raw.level), Vector2i(2, 1), prof)
		rider.assetId = StringName(raw.asset_id)
		var combat := SrpgBattleAdapter.forecast_combat(attacker, rider, CombatSystem.preview(attacker, rider, 0, 0), null)
		var skill := SrpgBattleAdapter.forecast_skill(attacker, rider, &"fireball", {}, null)
		for prediction in [combat, skill]:
			panel.show_forecast(prediction)
			_expect(prediction.defender.portrait == BUST and rect.texture != null and rect.texture.get_height() == 1344,
				"帝国侧翼游骑的普攻和技能预测使用专属半身像 " + difficulty)


func _test_forecast_authority() -> void:
	var prof: Dictionary = ProfessionData.get_profession(&"swordsman")
	var attacker: Dictionary = UnitFactory.create_random_unit(&"t_atk", "攻方", &"player", 5, Vector2i(1, 1), prof)
	attacker[&"stats"][&"str"] = 20
	attacker[&"stats"][&"spd"] = 5
	attacker[&"stats"][&"hp"] = 60
	attacker[&"hp"] = 60
	var low_def: Dictionary = attacker.duplicate(true)
	low_def[&"id"] = &"t_low"
	low_def[&"name"] = "低防目标"
	low_def[&"faction"] = &"enemy"
	low_def[&"position"] = Vector2i(2, 1)
	low_def[&"stats"][&"def"] = 0
	var high_def: Dictionary = low_def.duplicate(true)
	high_def[&"id"] = &"t_high"
	high_def[&"name"] = "高防目标"
	high_def[&"stats"][&"def"] = 99
	var prev_low: Dictionary = CombatSystem.preview(attacker, low_def, 0, 0)
	var prev_high: Dictionary = CombatSystem.preview(attacker, high_def, 0, 0)
	_expect(int(prev_low[&"atkDmg"]) > 0 and int(prev_high[&"atkDmg"]) == 0, "低防目标应可造成伤害、高防目标伤害为 0（真实 preview）")
	var fc_low: Dictionary = SrpgBattleAdapter.forecast_combat(attacker, low_def, prev_low, null)
	var fc_high: Dictionary = SrpgBattleAdapter.forecast_combat(attacker, high_def, prev_high, null)
	_expect(fc_low.attacker.nation == "neutral" and fc_low.defender.nation == "empire", "预测按敌我回退到碎月和双剑")
	var sacred := low_def.duplicate(true)
	sacred.assetId = "unit_theocracy_lancer"
	var fc_sacred := SrpgBattleAdapter.forecast_combat(attacker, sacred, prev_low, null)
	_expect(fc_sacred.defender.nation == "theocracy", "神权国敌军使用圣日")
	var panel := SrpgCombatForecast.new()
	panel.show_forecast(fc_low)
	var left := panel.find_child("LeftEmblem", true, false) as TextureRect
	var right := panel.find_child("RightEmblem", true, false) as TextureRect
	var swords := right.texture
	panel.show_forecast(fc_sacred)
	_expect(left.texture != null and swords != null and right.texture != null and swords != right.texture, "三国纹章可加载并随目标切换")
	_expect(left.get_index() < panel.find_child("ForecastPortraitLeft", true, false).get_index() and right.get_index() < panel.find_child("ForecastPortraitRight", true, false).get_index(), "两侧纹章都在立绘后方")
	_check_troop_portraits(panel, attacker, low_def)
	_check_cavalry_forecast(panel, attacker)
	panel.free()
	print("[diag] forecast low atkDmg=%d double=%s defDmg=%d defDouble=%s shown=%d remaining=%d | high atkDmg=%d shown=%d" % [
		int(prev_low[&"atkDmg"]), str(prev_low[&"doubleAttack"]), int(prev_low[&"defDmg"]), str(prev_low[&"defenderDouble"]),
		int((fc_low.get("defender", {}) as Dictionary).get("damage", -1)), int((fc_low.get("defender", {}) as Dictionary).get("remaining_hp", -1)),
		int(prev_high[&"atkDmg"]), int((fc_high.get("defender", {}) as Dictionary).get("damage", -1))])
	# 预测条口径：每侧 damage = 该侧造成的伤害（攻方 = 预测出手伤害，守方 = 反击伤害）。
	_expect(int((fc_low.get("attacker", {}) as Dictionary).get("damage", -1)) == int(prev_low[&"atkDmg"]), "低防：攻方伤害应等于 preview.atkDmg")
	_expect(int((fc_low.get("defender", {}) as Dictionary).get("remaining_hp", -1)) == maxi(0, 60 - int(prev_low[&"atkDmg"])), "低防：目标剩余 HP 应按单次首击推演")
	_expect(int((fc_high.get("attacker", {}) as Dictionary).get("damage", -1)) == 0, "高防：攻方伤害应为 0（不伪造伤害）")
	_expect(String(fc_low.get("advantage_text", "")).begins_with("假定命中") and String(fc_low.get("advantage_text", "")).contains("不含必杀"), "预测应注明假定命中且不含必杀")
	# 反击：目标与攻方同职业同武器 → 互在射程内；攻方 0 防 → 目标反击 > 0；攻方 99 防 → 反击 0 伤害但仍可反击。
	var attacker_glass: Dictionary = attacker.duplicate(true)
	attacker_glass[&"stats"][&"def"] = 0
	var attacker_wall: Dictionary = attacker.duplicate(true)
	attacker_wall[&"stats"][&"def"] = 99
	var prev_glass: Dictionary = CombatSystem.preview(attacker_glass, low_def, 0, 0)
	var prev_wall: Dictionary = CombatSystem.preview(attacker_wall, low_def, 0, 0)
	_expect(int(prev_glass[&"defDmg"]) > 0 and int(prev_wall[&"defDmg"]) == 0, "0 防攻方应受到反击、99 防攻方反击伤害为 0（真实 preview）")
	var fc_glass: Dictionary = SrpgBattleAdapter.forecast_combat(attacker_glass, low_def, prev_glass, null)
	var fc_wall: Dictionary = SrpgBattleAdapter.forecast_combat(attacker_wall, low_def, prev_wall, null)
	_expect(int((fc_glass.get("attacker", {}) as Dictionary).get("remaining_hp", -1)) == maxi(0, 60 - int(prev_glass[&"defDmg"])), "反击：攻方剩余 HP 应按单次反击推演")
	_expect(int((fc_wall.get("attacker", {}) as Dictionary).get("remaining_hp", -1)) == 60, "0 伤害反击：攻方余量不变")
	_expect(int((fc_wall.get("defender", {}) as Dictionary).get("damage", -1)) == 0 and int((fc_wall.get("defender", {}) as Dictionary).get("hit", -1)) == int(prev_wall[&"defHit"]),
		"0 伤害反击仍显示为可反击（伤害 0、命中取 preview.defHit）")
	_expect(String(fc_wall.get("counter_text", "")).contains("无法击穿防御"), "0 伤害反击文案应明示无法击穿防御")
	_expect(int((fc_glass.get("defender", {}) as Dictionary).get("damage", -1)) == int(prev_glass[&"defDmg"]) and not String(fc_glass.get("counter_text", "")).contains("×2"),
		"守方反击只结算一次（内核未实现守方追击）")
	# 守方速差 ≥ 4：preview.defenderDouble=true，但 execute 不实现守方追击 → 伤害/余量不得 ×2。
	var fast_def: Dictionary = low_def.duplicate(true)
	fast_def[&"id"] = &"t_fast"
	fast_def[&"stats"][&"spd"] = int(attacker[&"stats"][&"spd"]) + 4
	var prev_fast: Dictionary = CombatSystem.preview(attacker, fast_def, 0, 0)
	_expect(bool(prev_fast[&"defenderDouble"]) and not bool(prev_fast[&"doubleAttack"]), "守方速差 ≥ 4 时 preview 应标记 defenderDouble")
	var fc_fast: Dictionary = SrpgBattleAdapter.forecast_combat(attacker, fast_def, prev_fast, null)
	_expect(int((fc_fast.get("defender", {}) as Dictionary).get("damage", -1)) == int(prev_fast[&"defDmg"]), "守方速差：预测条反击伤害不得 ×2")
	_expect(int((fc_fast.get("attacker", {}) as Dictionary).get("remaining_hp", -1)) == maxi(0, 60 - int(prev_fast[&"defDmg"])), "守方速差：攻方余量只扣一次反击")
	_expect(not String(fc_fast.get("counter_text", "")).contains("×2"), "守方速差：文案不得宣称守方追击")
	# 攻方速差 ≥ 4：攻方追击按 execute 实现 → 目标余量扣两次、文案「追击 ×2」。
	var slow_def: Dictionary = low_def.duplicate(true)
	slow_def[&"id"] = &"t_slow"
	slow_def[&"stats"][&"spd"] = 1
	slow_def[&"stats"][&"hp"] = 60
	slow_def[&"hp"] = 60
	var prev_slow: Dictionary = CombatSystem.preview(attacker, slow_def, 0, 0)
	_expect(bool(prev_slow[&"doubleAttack"]), "攻方速差 ≥ 4 时 preview 应标记 doubleAttack")
	var fc_slow: Dictionary = SrpgBattleAdapter.forecast_combat(attacker, slow_def, prev_slow, null)
	_expect(int((fc_slow.get("defender", {}) as Dictionary).get("remaining_hp", -1)) == maxi(0, 60 - 2 * int(prev_slow[&"atkDmg"])), "攻方追击：目标余量应扣两次")
	_expect(String(fc_slow.get("advantage_text", "")).contains("追击 ×2"), "攻方追击：文案应标明追击 ×2")
	# 守方射程够不着攻方（距离 = 攻方最大射程 + 1 > 守方射程）：无法反击，目标命中显示 0，
	# 文案明示「射程不及」（反击判定按守方自身射程，见 CombatSystem.can_counter）。
	var far_def: Dictionary = low_def.duplicate(true)
	far_def[&"id"] = &"t_far"
	far_def[&"position"] = Vector2i(1 + int(attacker[&"attackRange"][1]) + 1, 1)
	_expect(not CombatSystem.can_counter(attacker, far_def), "守方射程不及：can_counter 为 false")
	var prev_far: Dictionary = CombatSystem.preview(attacker, far_def, 0, 0)
	var fc_far: Dictionary = SrpgBattleAdapter.forecast_combat(attacker, far_def, prev_far, null)
	var far_counter_text := String(fc_far.get("counter_text", ""))
	_expect(far_counter_text.contains("无法反击") and far_counter_text.contains("射程不及")
		and int((fc_far.get("defender", {}) as Dictionary).get("hit", -1)) == 0,
		"守方射程不及：文案「目标射程不及 · 无法反击」且目标命中显示 0（实际「%s」）" % far_counter_text)
	# 夹击：攻方 (1,1) → 目标 (2,1)，对侧 (3,1) 放同阵营友军 → preview.pincer.active=true（真实判定）。
	var ally: Dictionary = attacker.duplicate(true)
	ally[&"id"] = &"t_ally"
	ally[&"name"] = "夹击友军"
	ally[&"position"] = Vector2i(3, 1)
	var allies: Array = [attacker, ally]
	var dmg: int = int(prev_slow[&"atkDmg"])
	_expect(dmg > 0, "夹击用例需要攻方伤害 > 0")
	# ⑧-1 双击第二击 KO：目标 HP = 单击 + 1 → 第二击倒下 → 夹击仅为候选，不追加 partner 伤害。
	var ko2_def: Dictionary = slow_def.duplicate(true)
	ko2_def[&"id"] = &"t_ko2"
	ko2_def[&"name"] = "二击倒目标"
	ko2_def[&"stats"][&"hp"] = dmg + 1
	ko2_def[&"hp"] = dmg + 1
	var prev_ko2: Dictionary = CombatSystem.preview(attacker, ko2_def, 0, 0, allies)
	_expect(bool(prev_ko2[&"doubleAttack"]) and bool((prev_ko2[&"pincer"] as Dictionary).get(&"active", false)), "二击倒用例：preview 应标记 doubleAttack 且夹击 active")
	var fc_ko2: Dictionary = SrpgBattleAdapter.forecast_combat(attacker, ko2_def, prev_ko2, null)
	_expect(bool(fc_ko2.get("second_strike_landed", false)) and not bool(fc_ko2.get("pincer_applied", true)), "二击倒：第二击命中后目标倒下，夹击不得追加")
	_expect(int((fc_ko2.get("defender", {}) as Dictionary).get("remaining_hp", -1)) == 0, "二击倒：目标余量 0")
	_expect(int((fc_ko2.get("attacker", {}) as Dictionary).get("damage", -1)) == 2 * dmg, "二击倒：攻方总伤害 = 两击，不含夹击伤害")
	_expect(String(fc_ko2.get("advantage_text", "")).contains("夹击候选") and not String(fc_ko2.get("advantage_text", "")).contains("夹击追击"), "二击倒：文案应为夹击候选而非夹击追击")
	# ⑧-2 目标整场存活（HP 充足）：夹击按 resolver target.hp>0 口径追加 partner 伤害。
	var tank_def: Dictionary = slow_def.duplicate(true)
	tank_def[&"id"] = &"t_tank"
	tank_def[&"name"] = "存活目标"
	tank_def[&"stats"][&"hp"] = 400
	tank_def[&"hp"] = 400
	var prev_tank: Dictionary = CombatSystem.preview(attacker, tank_def, 0, 0, allies)
	var pincer_dmg: int = int((prev_tank[&"pincer"] as Dictionary).get(&"damage", 0))
	_expect(bool(prev_tank[&"pincer"].get(&"active", false)) and pincer_dmg > 0, "存活用例：夹击 active 且 partner 伤害 > 0")
	# 真实 GridSystem 提供 units 字典 → 伙伴名按 partner_id 查表。
	var plain_row: Array = [[&"plain", &"plain", &"plain", &"plain"], [&"plain", &"plain", &"plain", &"plain"], [&"plain", &"plain", &"plain", &"plain"], [&"plain", &"plain", &"plain", &"plain"]]
	var grid := GridSystem.new(4, 4, plain_row)
	grid.units = {attacker[&"id"]: attacker, ally[&"id"]: ally, tank_def[&"id"]: tank_def}
	var fc_tank: Dictionary = SrpgBattleAdapter.forecast_combat(attacker, tank_def, prev_tank, grid)
	_expect(bool(fc_tank.get("pincer_applied", false)), "存活：夹击追击应生效")
	_expect(int((fc_tank.get("defender", {}) as Dictionary).get("remaining_hp", -1)) == 400 - 2 * dmg - pincer_dmg, "存活：目标余量 = 首击 + 追击 + 夹击")
	_expect(int((fc_tank.get("attacker", {}) as Dictionary).get("damage", -1)) == 2 * dmg + pincer_dmg, "存活：攻方总伤害含夹击伤害")
	_expect(String(fc_tank.get("advantage_text", "")).contains("夹击追击 · 夹击友军"), "存活：文案标明夹击追击与伙伴名")
	# ⑧-3 首击 KO：即使 can_counter 成立，文案与伤害均不得出现反击。
	var ko1_def: Dictionary = slow_def.duplicate(true)
	ko1_def[&"id"] = &"t_ko1"
	ko1_def[&"name"] = "一击倒目标"
	ko1_def[&"stats"][&"hp"] = 1
	ko1_def[&"hp"] = 1
	var prev_ko1: Dictionary = CombatSystem.preview(attacker, ko1_def, 0, 0, allies)
	var fc_ko1: Dictionary = SrpgBattleAdapter.forecast_combat(attacker, ko1_def, prev_ko1, null)
	_expect(bool(fc_ko1.get("first_strike_ko", false)) and int((fc_ko1.get("defender", {}) as Dictionary).get("damage", -1)) == 0, "一击倒：守方伤害 0")
	_expect(String(fc_ko1.get("counter_text", "")) == "首击击倒 · 目标无法反击", "一击倒：反击文案不得宣称反击命中/伤害")
	_expect(int((fc_ko1.get("attacker", {}) as Dictionary).get("remaining_hp", -1)) == 60, "一击倒：攻方余量不变（无反击）")


# ============================================================
# ⑨ 星盘几何：非方形 graph 宽高下节点在界内、同层等像素半径、根节点在圆心
# ============================================================
func _star_member(roster: Array) -> String:
	for u in roster:
		if not SrpgCampaignAdapter.Stars.board(u).is_empty():
			return str(u.id)
	return ""


func _test_skilltree_geometry(session: Node) -> void:
	session.create_profile("星盘", AIDifficultyScript.DEFAULT)
	var profile: Dictionary = session.get_profile()
	var roster: Array = profile.get("roster", [])
	_expect(not roster.is_empty(), "星盘测试需要真实名册")
	if roster.is_empty():
		return
	var unit_id := _star_member(roster)
	var model: Dictionary = SrpgCampaignAdapter.skilltree_model(session, unit_id, "")
	var nodes: Array = model.get("nodes", [])
	_expect(nodes.size() == SrpgCampaignAdapter.SKILLTREE_BRANCHES.size() * SrpgCampaignAdapter.SKILLTREE_TIERS.size() + 1, "星盘应为三支×三层 + 根节点")
	var real_skills := 0
	for n: Variant in nodes:
		if String((n as Dictionary).get("kind", "")) == "skill":
			real_skills += 1
	_expect(real_skills == 3 and not model.placeholder, "三条独立职业分支各含一个主动技能")
	_expect(real_skills > 0 and (model.get("links", []) as Array).size() == SrpgCampaignAdapter.SKILLTREE_BRANCHES.size() * SrpgCampaignAdapter.SKILLTREE_TIERS.size(), "连线应为每支 根→层1→层2→层3")
	for size_value: Vector2 in [Vector2(640, 300), Vector2(300, 640), Vector2(520, 520)]:
		var graph: Control = SrpgSkillGraph.new()
		graph.size = size_value
		root.add_child(graph)
		graph.set_model(model)
		await process_frame
		var buttons: Array = []
		for c in graph.get_children():
			if c is Button:
				buttons.append(c)
		_expect(buttons.size() == nodes.size(), "星盘按钮数应等于节点数（%d vs %d）" % [buttons.size(), nodes.size()])
		var center_px := Vector2(size_value.x * 0.5, size_value.y * SrpgCampaignAdapter.SKILLTREE_CENTER.y)
		var scale := minf(size_value.x, size_value.y)
		var tier_radius: Dictionary = {}
		for node_value: Variant in nodes:
			var node: Dictionary = node_value
			# 视图公开坐标函数：按钮中心 == get_node_center；连线端点 == 两端节点中心。
			var node_center: Vector2 = graph.call("get_node_center", String(node.get("id", "")))
			var button := graph.get_node("SkillNode_" + str(node.id)) as Button
			_expect(Rect2(Vector2.ZERO, size_value).encloses(button.get_rect()), "星盘按钮完整可见")
			if node.kind == "skill":
				_expect(button.get_node("Art").texture == node.icon_texture, "星盘使用已学技能的真实图标")
			for link_value: Variant in model.get("links", []):
				var link: Dictionary = link_value
				if String(link.get("to", "")) != String(node.get("id", "")):
					continue
				var endpoints: PackedVector2Array = graph.call("get_link_endpoints", link)
				_expect(endpoints.size() == 2 and endpoints[1].distance_to(node_center) <= 0.5, "连线终点应落在节点中心（%s）" % String(node.get("id", "")))
			_expect(node_center.x >= 0.0 and node_center.x <= size_value.x and node_center.y >= 0.0 and node_center.y <= size_value.y,
				"星盘节点 %s 中心应在 graph 界内（%s 于 %s）" % [String(node.get("id", "")), str(node_center), str(size_value)])
			var expected: Vector2 = center_px + ((node.get("position", SrpgCampaignAdapter.SKILLTREE_CENTER) as Vector2) - SrpgCampaignAdapter.SKILLTREE_CENTER) * scale
			_expect(node_center.distance_to(expected) <= 1.0, "星盘节点 %s 应按 s=min(宽,高) 等比映射（%s vs %s）" % [String(node.get("id", "")), str(node_center), str(expected)])
			if String(node.get("kind", "")) == "root":
				_expect(node_center.distance_to(center_px) <= 1.0, "根节点应位于圆心（底中）")
			else:
				var tier := int(node.get("tier", 0))
				var radius := node_center.distance_to(center_px)
				if tier_radius.has(tier):
					_expect(absf(radius - float(tier_radius[tier])) <= 1.0, "同层节点像素半径应相等（非方形不拉椭圆）")
				else:
					tier_radius[tier] = radius
		_expect(tier_radius.size() == SrpgCampaignAdapter.SKILLTREE_TIERS.size() and float(tier_radius.get(1, 0.0)) < float(tier_radius.get(3, 0.0)), "层半径应随层数递增")
		graph.queue_free()
		await process_frame
	session.leave_profile()
