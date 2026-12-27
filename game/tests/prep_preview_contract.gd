extends SceneTree

const Preview := preload("res://scenes/test/PrepPreview.tscn")
const SoundCleanup := preload("res://tests/fixtures/sfx_cleanup.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _run() -> void:
	var player := root.get_node("CampaignSession")
	var profile: Dictionary = player.get_profile()
	var recent: String = root.get_node("SceneArgs").startup_config.last_scene
	var preview := Preview.instantiate()
	root.add_child(preview)
	current_scene = preview
	await process_frame
	_check(preview.srpg_screen_id() == "prep", "独立启动应直接显示战前整备")
	if preview.srpg_screen_id() == "prep":
		var screen: SrpgScreen = preview._srpg
		var view := screen.get_view("prep")
		var model := screen.get_screen_model("prep")
		_check(model.units.size() > 1 and model.can_launch, "示例关卡应有可出征队伍")
		if model.units.size() > 1:
			var second := str(model.units[1].id)
			view.find_child("PrepUnit_" + second, true, false).pressed.emit()
			_check(screen.get_screen_model("prep").selected_unit_id == second, "切换队员")
		view.find_child("inventory", true, false).pressed.emit()
		_check(screen.get_screen_model("prep").active_tab == "inventory" and not model.inventory.is_empty(), "查看示例背包")
		view.find_child("ShopButton", true, false).pressed.emit()
		_check(preview.srpg_screen_id() == "shop", "打开整备商店")
		preview._srpg_back()
		_check(preview.srpg_screen_id() == "prep" and view.find_child("Back", true, false).text == "退出预览", "商店返回独立预览")
		view.find_child("PrepDeployButton", true, false).pressed.emit()
		await process_frame
		var deployment: Node = preview._modal_layer.get_child(0)
		_check(deployment.has_signal("confirmed"), "编队按钮打开实际编队地图")
		if deployment.has_signal("confirmed"):
			deployment.column.get_node("Confirm").pressed.emit()
			await process_frame
			_check(not preview._deployment_plan.is_empty(), "保留预览编队")
		view.find_child("PrepLaunchButton", true, false).pressed.emit()
		await process_frame
		_check(current_scene == preview and preview.modal_open(), "出征仅提示，不进入战斗")
	_check(player.get_profile() == profile and preview.session() != player, "预览不改变正式会话")
	_check(root.get_node("SceneArgs").startup_config.last_scene == recent, "预览不覆盖最近场景")
	current_scene = null
	preview.free()
	_check(not CampaignConfig.has_context(), "退出后释放示例战役")
	_check(await SoundCleanup.release(self), "释放音效")
	if not failures:
		print("PREP_PREVIEW_CONTRACT_OK")
	quit(1 if failures else 0)
