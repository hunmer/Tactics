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
	var result := Fixture.setup("prep-preview")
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
			_srpg.get_view(id).find_child("Back", true, false).text = "退出预览"
	)
	_enter_chapter(_preview, CampaignConfig.first_level_id())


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
