## 工作台布局预览。只在独立测试场景中装配数据，不接入玩家会话。
extends ColorRect

const Tokens := preload("res://ui/theme/component_theme.gd")
const Difficulty := preload("res://scripts/campaign/campaign_difficulty.gd")
const Samples := preload("res://scripts/tests/layout_samples.gd")
const EXTENTS := {
	"battle_actions": Vector2(280, 410), "battle_picker": Vector2(360, 420),
	"battle_skill": Vector2(340, 240), "battle_objectives": Vector2(420, 0),
	"frame": Vector2(360, 220), "result_frame": Vector2(320, 192), "footer_button": Vector2(220, 44),
	"gradient_heading": Vector2(360, 38), "lily_meter": Vector2(320, 18),
	"ornament_meter": Vector2(320, 22), "prep_weapon_rank": Vector2(180, 38),
	"prep_promotion": Vector2(960, 310), "result_banner": Vector2(480, 112),
	"skilltree_attribute": Vector2(260, 40), "town_tracker": Vector2(460, 180),
	"tutorial_tip": Vector2(368, 112), "unit_detail_entry": Vector2(380, 96),
	"wardrobe": Vector2(700, 0), "button_paper": Vector2(200, 44),
}
var preview_layout := CmdArgs.get_string("preview-layout", "res://ui/layouts/unit_detail.tscn")
var sample: Node
var _samples := Samples.new()


func _ready() -> void:
	theme = Tokens.create()
	if not preview_layout.begins_with("res://ui/") or preview_layout.simplify_path() != preview_layout \
			or preview_layout.get_extension().to_lower() not in ["tscn", "scn"] or not ResourceLoader.exists(preview_layout):
		push_error("无效的预览布局 " + preview_layout)
		return
	var id := preview_layout.get_file().get_basename()
	var model := _screen_model(id)
	if not model.is_empty() and preview_layout == "res://ui/layouts/%s.tscn" % id:
		var screen := SrpgScreen.new()
		screen.transition_enabled = false
		add_child(screen)
		screen.show_screen(id, model)
		sample = screen.get_view(id)
		return
	var packed := load(preview_layout) as PackedScene
	if packed == null:
		return
	sample = packed.instantiate()
	if id == "town_letterbox":
		sample.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if sample is Control and (EXTENTS.has(id) or (sample.anchor_right == 0 and sample.anchor_bottom == 0)):
		sample.custom_minimum_size = sample.custom_minimum_size.max(EXTENTS.get(id, Vector2.ZERO))
		$Center.add_child(sample)
	else:
		add_child(sample)
	_samples.populate.call_deferred(id, sample)


func _screen_model(id: String) -> Dictionary:
	match id:
		"title":
			return {"can_continue": true, "profile_summary": {"name": "北境远征", "gold": 1250, "completed_count": 2, "level_count": 6}}
		"new_adventure":
			var catalog := Difficulty.catalog()
			return {"difficulty_options": catalog.presets, "default_difficulty": catalog.default, "can_create": true}
		"saves":
			return {"can_create": true, "profiles": [
				{"id": "north", "name": "北境远征", "loadable": true, "is_recent": true, "chapter_name": "黑松峡谷",
					"completed_count": 2, "level_count": 6, "saved_at_text": "12 月 8 日  18:30", "difficulty_label": "普通"},
				{"id": "pass", "name": "山道守卫", "loadable": true, "chapter_name": "灰石关",
					"completed_count": 1, "level_count": 6, "saved_at_text": "12 月 5 日  15:20", "difficulty_label": "困难"}]}
		"worldmap":
			return {"gold": 1250, "selected_chapter_id": "pass", "chapters": [
				{"id": "camp", "name": "松溪行营", "unlocked": true, "completed": true, "position": Vector2(0.25, 0.62)},
				{"id": "pass", "name": "灰石关", "region": "北境", "unlocked": true, "position": Vector2(0.46, 0.42),
					"summary": "沿商道抵达关隘，护送补给队穿过山口。", "victory": "占领关隘", "defeat": "队长阵亡", "boss": "帝国卫队长", "terrain_note": "森林与山地"},
				{"id": "ford", "name": "浅水渡口", "unlocked": false, "position": Vector2(0.71, 0.31)}]}
		"dialogue":
			return {"chapter_title": "松溪行营", "speaker": "莉娅", "speaker_title": "随军医师",
				"text": "北边的烽火亮了。等补给队过桥，我们就沿河岸出发。", "left_portrait": "liya", "right_portrait": "kyle", "can_advance": true, "can_skip": true}
		"results":
			return {"outcome": "win", "summary": "灰石关 · 第 6 回合占领关隘", "can_continue": true, "can_retry": true,
				"rewards": [{"name": "金币", "amount": 350}, {"name": "生命药剂", "amount": 2}],
				"unit_gains": [{"name": "洛伊德", "level_before": 2, "level_after": 3, "level_up": true, "stat_deltas_text": "生命 +2　力量 +1"}]}
		"uikit":
			return {"can_change": true, "settings": [{"id": "reduce_motion", "label": "减少动态", "kind": "bool", "value": false}],
				"assets": SrpgAssets.list_ui_assets(), "portraits": ["kyle", "liya", "elwin"]}
	return {}
