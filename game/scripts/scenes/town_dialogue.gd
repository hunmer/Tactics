extends "res://ui/srpg/views/srpg_dialogue_view.gd"

signal chosen(choice: String)

var _reading := false


func present(title: String, speaker: String, text: String, trade_label: String, options := [], speaker_id := "") -> void:
	_reading = not speaker_id.is_empty()
	name = "TownDialogue"
	z_index = 51  # 盖住城镇头顶标志（49）和气泡（50）。
	mouse_filter = Control.MOUSE_FILTER_STOP
	var choices := []
	if not trade_label.is_empty():
		choices.append({"id": "shop", "label": trade_label})
	choices.append_array(options)
	set_model({
		"typewriter": _reading, "show_history": _reading,
		"history_portrait": FreeCharacterSheet.character_entry(speaker_id).get("bust", "") if _reading else "",
		"chapter_title": title, "speaker": speaker, "text": text,
		"show_back": false, "show_skip": false, "choices": choices,
		"can_advance": true, "advance_text": "继续" if _reading else "告辞", "advance_on_text_click": true,
	})
	action_requested.connect(_on_dialogue_action)
	_first_focusable(self).grab_focus()


func _on_dialogue_action(action: String, payload: Dictionary) -> void:
	if action == "dialogue.choice":
		close(payload.choice_id)
	elif action == "dialogue.advance":
		close("advance" if _reading else "cancel")


func _input(event: InputEvent) -> void:
	if _history.visible:
		super._input(event)
		return
	var shortcut: bool = event is InputEventKey and event.is_action_pressed("tactics_interact") and not event.is_action_pressed("ui_accept")
	if event.is_action_pressed("ui_cancel") or shortcut:
		get_viewport().set_input_as_handled()
		if _reading and not event.is_action_pressed("ui_cancel"):
			_request("dialogue.advance")
		else:
			close("cancel")


func close(choice: String) -> void:
	get_parent().remove_child(self)
	queue_free()
	chosen.emit(choice)
