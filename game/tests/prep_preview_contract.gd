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
		var session = preview.session()
		session._state.inventory = [{id = &"hpPotion", uses = 1}, {id = &"hpPotion", uses = 1},
			{id = ItemData.RECLASS_SEAL, uses = 1}]
		var gold: int = session._state.gold
		view.find_child("warehouse", true, false).pressed.emit()
		await process_frame
		var storage := view.find_child("PrepWarehouse", true, false)
		var stock := storage.get_node("%StockList") as PixelGrid
		var discard := storage.get_node("%Discard") as Button
		_check(storage.is_visible_in_tree() and not storage.get_node("Details").visible, "仓库初始未选中")
		stock.get_node("StockEntry_hpPotion").pressed.emit()
		_check(not discard.disabled, "药剂可以丢弃")
		_check(not session.discard_item(ItemData.RECLASS_SEAL, 1).ok and not session.discard_item(&"hpPotion", 3).ok,
			"不可绕过界面丢弃重要道具或超量丢弃")
		storage.get_node("%Withdraw").pressed.emit()
		var cancelled: Node = preview._modal_layer.get_child(0)
		var amount := cancelled.find_child("TradeQuantity", true, false) as HSlider
		_check(amount.max_value == 2 and amount.value == 1, "数量选择受仓库实际库存限制")
		amount.value = 2
		cancelled.find_child("Action_cancel", true, false).pressed.emit()
		await process_frame
		_check(session.get_profile().inventory.size() == 3, "取消批量取出保留原库存")
		discard.pressed.emit()
		storage.get_node("%Cancel").pressed.emit()
		_check(session.get_profile().inventory.size() == 3, "取消丢弃保留库存")
		discard.pressed.emit()
		storage.get_node("%Quantity").value = 2
		storage.get_node("%Confirm").pressed.emit()
		await process_frame
		await process_frame
		_check(session.get_profile().inventory.size() == 1 and session.get_profile().gold == gold
			and not storage.get_node("Details").visible, "批量丢弃后收起详情，金币不变")
		stock.get_node("StockEntry_reclassSeal").pressed.emit()
		_check(discard.disabled, "剩余转职证不可丢弃")
		storage.get_node("%Withdraw").pressed.emit()
		var modal: Node = preview._modal_layer.get_child(0)
		modal.find_child("Action_confirm", true, false).pressed.emit()
		await process_frame
		await process_frame
		_check(session.get_profile().inventory.is_empty() and stock.get_child_count() == 0, "取出转职证后清空仓库")
		view.find_child("inventory", true, false).pressed.emit()
		_check(view.find_child("SelectEntry_reclassSeal", true, false) != null, "转职证进入第二名队员背包")
		view._select_unit(model.units[0].id)
		_check(view.find_child("SelectEntry_reclassSeal", true, false) == null, "第一名队员不共享转职证")
		view._select_unit(model.units[1].id)
		view.find_child("SelectEntry_reclassSeal", true, false).pressed.emit()
		view.find_child("StoreItem", true, false).pressed.emit()
		modal = preview._modal_layer.get_child(0)
		modal.find_child("Action_confirm", true, false).pressed.emit()
		await process_frame
		await process_frame
		_check(session.get_profile().inventory.size() == 1 and view.find_child("SelectEntry_reclassSeal", true, false) == null,
			"存回仓库后个人背包立即扣除")
		view.find_child("ShopButton", true, false).pressed.emit()
		_check(preview.srpg_screen_id() == "shop", "打开整备商店")
		preview._srpg_back()
		_check(preview.srpg_screen_id() == "prep" and view.find_child("Back", true, false).caption == "退出预览", "商店返回独立预览")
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
	for layout in ["prep_deployment", "prep_inventory", "prep_warehouse", "prep_equipment", "shop", "skilltree", "settings"]:
		var direct := Preview.instantiate()
		direct.preview_layout = "res://ui/layouts/%s.tscn" % layout
		root.add_child(direct)
		current_scene = direct
		await process_frame
		match layout:
			"prep_deployment":
				var dialog: Node = direct._modal_layer.get_child(0) if direct.modal_open() else null
				_check(dialog != null and dialog.has_signal("confirmed") and dialog.plan.size() > 1,
					"工作台直接打开带队伍的编队地图")
				if dialog != null and dialog.has_signal("confirmed"):
					_check(dialog.deployed.get_child_count() == dialog.plan.size(), "出征分组应与地图一致")
					_check(dialog.reserve.get_child_count() == 2, "预览保留两名未出征队员")
					var outgoing := str(dialog.plan[1].id)
					dialog.deployed.get_node("PrepUnit_" + outgoing).pressed.emit()
					var replacement := dialog.reserve.get_child(0) as Button
					_check(not replacement.disabled, "可用未出征队员替换选中的出征队员")
					var incoming := str(replacement.name)
					replacement.pressed.emit()
					_check(dialog.deployed.has_node(incoming) and dialog.reserve.has_node("PrepUnit_" + outgoing),
						"换人后两名队员同步切换分组")
			"prep_warehouse":
				_check(direct._srpg.get_view("prep")._warehouse.is_visible_in_tree(), "工作台打开仓库")
			"prep_inventory", "prep_equipment":
				var prep: Control = direct._srpg.get_view("prep")
				_check(prep._inventory.is_visible_in_tree(), "工作台打开背包")
				if layout == "prep_equipment":
					_check(prep._picker_layer != null, "工作台打开换装面板")
			_:
				_check(direct.srpg_screen_id() == layout, "工作台直接打开 " + layout)
		current_scene = null
		direct.free()
	_check(await SoundCleanup.release(self), "释放音效")
	if not failures:
		print("PREP_PREVIEW_CONTRACT_OK")
	quit(1 if failures else 0)
