extends Control

signal chosen(choice: String)


func _ready() -> void:
	theme = ComponentTheme.create()
	%Cancel.pressed.connect(close.bind("cancel"))
	%Confirm.pressed.connect(func(): close("accept" if %Cancel.visible else "confirm"))


func present(title: String, message: String, offer: bool, quest_id: String) -> void:
	var lamp := quest_id == "13"
	%LampItems.visible = lamp
	%LampReward.visible = lamp
	$Paper/Scroll.offset_bottom = 89 if lamp else 122
	if lamp:
		%LampReward.get_node("PendantIcon").texture = EquipmentIcons.get_texture(EquipmentData.get_entry(&"luckyPendant").icon_id)
		message = message.trim_prefix("还缺这些东西：\n")
	%Title.text = title
	%Body.text = message
	%Cancel.visible = offer
	%Confirm.text = "接下委托" if offer else "确定"
	%Confirm.grab_focus()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close("cancel")
	elif event.is_action_pressed("tactics_interact") and not event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		close("accept" if %Cancel.visible else "confirm")


func close(choice: String) -> void:
	get_parent().remove_child(self)
	queue_free()
	chosen.emit(choice)
