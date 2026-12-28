extends PanelContainer

signal action_requested(action: String, payload: Dictionary)

var hosting := false


func _notification(what: int) -> void:
	if what != NOTIFICATION_SCENE_INSTANTIATED:
		return
	%EndTurnButton.pressed.connect(func() -> void: action_requested.emit("battle.end_turn", {"screen_id": "battle"}))
	%UndoButton.pressed.connect(func() -> void: action_requested.emit("battle.undo", {"screen_id": "battle"}))
	%HostButton.pressed.connect(func() -> void:
		action_requested.emit("battle.host", {"screen_id": "battle", "enabled": not hosting})
	)


func set_model(model: Dictionary) -> void:
	hosting = bool(model.get("hosting", false))
	var minimap: Dictionary = model.get("minimap", {})
	var warning := String(minimap.get("warning", ""))
	%ReinforcementWarning.text = warning
	%ReinforcementWarning.visible = not warning.is_empty()
	%Divider.visible = warning.is_empty()
	%BattleSidePhase.text = "回合 %s · %s" % [str(model.get("turn", "—")), str(model.get("phase", "未接入"))]
	%BattleSideObjective.text = str(model.get("objective", "胜利条件未接入"))
	%BattleSideObjective.tooltip_text = %BattleSideObjective.text
	%EndTurnButton.disabled = not bool(model.get("can_end_turn", false))
	%UndoButton.disabled = not bool(model.get("can_undo", false))
	%HostButton.disabled = not bool(model.get("can_host", false))
	%HostButton.text = "取消托管" if hosting else "托管战斗"
