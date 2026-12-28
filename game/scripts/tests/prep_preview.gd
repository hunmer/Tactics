## 独立整备预览。复用战役操作和首关队伍，关闭窗口即丢弃本次变更。
extends "res://scripts/scenes/campaign_main.gd"

const Fixture := preload("res://tests/fixtures/campaign_fixture.gd")
const Session := preload("res://scripts/campaign/campaign_session.gd")

class PreviewStore extends CampaignProfileStore:
	func list_records() -> Array:
		return []

	func save_profile(_record: Dictionary) -> Dictionary:
		return {"ok": true}

	func set_latest_profile(_profile_id: String) -> void:
		pass


var preview_layout := CmdArgs.get_string("preview-layout", "")
var _preview := Session.new()
var _owns_context := false


func session() -> Node:
	return _preview


func _ready() -> void:
	_setup_screens()
	add_child(_preview)
	if CampaignConfig.has_context():
		open_error("无法预览整备", "请在独立窗口中运行整备预览。")
		return
	var result := Fixture.setup_path(Fixture.FIXTURE_PATH, "prep-preview", {"source_loader": _preview_chapter})
	if not result.ok:
		open_error("无法加载示例战役", result.error)
		return
	_owns_context = true
	_preview.base_dir = "user://prep_preview"
	_preview._store = PreviewStore.new()
	_preview._store.base_dir = _preview.base_dir
	result = _preview.create_profile("整备预览", "regular")
	if not result.ok:
		open_error("无法创建示例队伍", result.error)
		return
	_preview._state.gold = 1000
	_preview.changed.connect(_on_session_changed)
	_srpg.screen_changed.connect(func(id: String):
		if id == "prep":
			_srpg.get_view(id).find_child("Back", true, false).caption = "退出预览"
	)
	await _enter_chapter(_preview, CampaignConfig.first_level_id())
	if srpg_screen_id() != "prep":
		return
	match preview_layout:
		"res://ui/layouts/prep_warehouse.tscn":
			_on_srpg_action("prep.tab", {"tab": "warehouse"})
		"res://ui/layouts/prep_deployment.tscn":
			_on_srpg_action("prep.deploy", {})
		"res://ui/layouts/prep_inventory.tscn", "res://ui/layouts/prep_equipment.tscn":
			_on_srpg_action("prep.tab", {"tab": "inventory"})
			if preview_layout.ends_with("/prep_equipment.tscn"):
				_on_srpg_action("prep.open_wardrobe", {})
		"res://ui/layouts/shop.tscn":
			_on_srpg_action("prep.shop", {})
		"res://ui/layouts/skilltree.tscn":
			_on_srpg_action("prep.skilltree", {"unit_id": _srpg_state.selected_unit_id})
		"res://ui/layouts/settings.tscn":
			_on_srpg_action("prep.settings", {})


func _preview_chapter(source: String) -> Dictionary:
	var result := BattlefieldLoader.load_battlefield(source)
	# 建档时保留完整队伍，之后只固定队长，留两个替补供预览换人。
	if result.ok and not _preview.get_profile().is_empty():
		var chapter: Dictionary = result.chapter
		chapter.deploymentLimit = 5
		chapter.playerUnits = chapter.playerUnits.slice(0, 1)
	return result


func _launch(_sess: Node) -> void:
	open_modal("战前整备预览", "预览到此结束。可以继续调整队伍，关闭窗口后不会保存。", [
		{"text": "继续整备", "id": "close", "semantic": 0, "focus": true},
	])


func _srpg_back() -> void:
	if srpg_screen_id() == "prep":
		_confirm_quit()
	else:
		super._srpg_back()


func _exit_tree() -> void:
	super._exit_tree()
	if _owns_context:
		Fixture.teardown()
