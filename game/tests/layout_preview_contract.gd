extends SceneTree

const Preview := preload("res://scenes/test/LayoutPreview.tscn")
const SoundCleanup := preload("res://tests/fixtures/sfx_cleanup.gd")
const PREP := ["prep", "prep_deployment", "prep_inventory", "prep_warehouse", "prep_equipment", "shop", "skilltree", "settings"]
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _run() -> void:
	root.size = Vector2i(1280, 800)
	var player := root.get_node("CampaignSession")
	var profile: Dictionary = player.get_profile().duplicate(true)
	var recent: String = root.get_node("SceneArgs").startup_config.last_scene
	var count := 0
	for directory in ["res://ui/layouts/", "res://ui/components/"]:
		for file in DirAccess.get_files_at(directory):
			if not file.ends_with(".tscn") or file.get_basename() in PREP:
				continue
			var preview := Preview.instantiate()
			preview.preview_layout = directory + file
			root.add_child(preview)
			current_scene = preview
			await process_frame
			await process_frame
			await process_frame
			var sample: Node = preview.sample
			_expect(sample != null, file + " 应加载目标")
			if sample != null:
				var panel: Control = sample.get_node("Panel") if sample is CanvasLayer else sample
				_expect(panel.is_visible_in_tree() and panel.size.x > 0 and panel.size.y > 0
					and panel.get_global_rect().intersects(root.get_visible_rect()), file + " 应在视口内显示 " + str(panel.get_global_rect()))
				_expect(sample.scene_file_path == preview.preview_layout or sample.find_children("*", "Control", true, false).any(
					func(node): return node.scene_file_path == preview.preview_layout and node.is_visible_in_tree()), file + " 应展示原布局")
				_check_content(file.get_basename(), sample)
			current_scene = null
			preview.free()
			count += 1
	_expect(count >= 75, "缺少布局")
	_expect(player.get_profile() == profile and root.get_node("SceneArgs").startup_config.last_scene == recent, "预览不影响玩家会话和启动场景")
	_expect(await SoundCleanup.release(self), "释放音效")
	if not failures:
		print("LAYOUT_PREVIEW_CONTRACT_OK ", count)
	quit(1 if failures else 0)


func _check_content(id: String, sample: Node) -> void:
	match id:
		"battle_actions", "battle_menu", "battle_picker":
			_expect(sample.get_node("%BattleMenuList").get_child_count() >= 2, id + " 应有可选指令")
		"campaign_hub":
			_expect(sample.get_node("%RosterList").get_child_count() > 0, "示例名册")
		"level_up":
			_expect(sample.get_node("%LevelPortrait").texture != null, "升级立绘")
		"battle_story_stage":
			_expect(sample.get_node("World").get_child_count() == 2, "舞台背景和演员")
		"forecast":
			_expect(sample.get_node("%ForecastHpLeft").current_hp > 0, "预测血条")
		"wardrobe":
			_expect(sample.get_node("%Outfits").item_count > 0, "换装选项")
		"unit_detail":
			_expect(sample.get_node("%UnitDetailTitle").text.contains("弓手"), "详情绑定示例单位")
