## 用沉浸舞台的预览站位与出手流程逐场实录，不改战役或玩家存档。
extends "res://tools/record_game.gd"

const Backdrops := preload("res://scripts/battle/battle_backdrop.gd")
const CAST := {
	"pine_wind_village": [&"hero", &"young_crusader"],
	"elf_slave_camp": [&"mercenary", &"thief"],
	"cangji_rift": [&"knight_officer", &"ash_berserker"],
	"black_iron_bastion": [&"veteran_shieldbearer", &"mercenary"],
	"aelsa_cathedral": [&"hero", &"hierarch"],
	"ash_snow_road": [&"hero", &"best_friend"],
}

var _hits := 0


func _record(_args: PackedStringArray) -> void:
	if change_scene_to_file("res://scenes/test/ImmersiveStagePreview.tscn") != OK:
		quit(1)
		return
	await scene_changed
	var demo = current_scene
	var stage: ImmersiveStage = demo.stage
	demo._controls.hide()
	stage.impact_presented.connect(func(_impact: Dictionary): _hits += 1)
	# 镜头已在场内，直接从待机接入一次出手。
	stage.enter_transition = func(_event, _speed): pass
	for id in CAST:
		var index := Backdrops.scene_index_for_id(id)
		demo._show_scene(index)
		demo.set_characters(CAST[id][0], CAST[id][1])
		var layer: TextureRect = stage._backdrop._backdrop.get_node("Atmosphere")
		if index == 0 or not layer.visible or layer.texture == null or stage._slots.size() != 2:
			push_error("舞台装配失败 " + id)
			quit(1)
			return
		print("[Atmosphere] ", id, " start=", frame)
		for i in range(fps * 3):
			if not await capture_frame():
				return
		var ally: Dictionary = demo._team_units(&"player")[0]
		var enemy: Dictionary = demo._team_units(&"enemy")[0]
		var event := {
			"kind": &"preview", "attacker_id": ally.id, "primary_target_id": enemy.id,
			"impacts": [demo._preview_hit(ally, enemy, {})],
		}
		_hits = 0
		stage.present_units(event, {ally.id: ally, enemy.id: enemy})
		for i in range(fps * 20):
			if not stage.is_presenting():
				break
			if not await capture_frame():
				return
		if stage.is_presenting() or _hits != 1:
			push_error("出手未正常结束 " + id)
			quit(1)
			return
		print("[Atmosphere] ", id, " end=", frame, " hits=", _hits)
	finish_recording()
