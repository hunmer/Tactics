extends HBoxContainer

signal discard_requested(item_id: StringName, count: int)

var _items: Array
var _selected := &""


func _ready() -> void:
	%StockList.item_selected.connect(_select)
	%Discard.pressed.connect(_begin_discard)
	%Quantity.value_changed.connect(_update_warning)
	%Cancel.pressed.connect(func():
		_cancel()
		%Discard.grab_focus())
	%Confirm.pressed.connect(_confirm)


func set_items(items: Array) -> void:
	_items = items
	%StockList.clear()
	var index := 0
	for item: Dictionary in items:
		if item.id == _selected:
			index = %StockList.item_count
		%StockList.add_item("%s  ×%d" % [item.name, item.count], item.icon)
	if not items.is_empty():
		%StockList.select(index)
		%StockList.ensure_current_is_visible()
	_select(index)


func _select(index: int) -> void:
	_cancel()
	%Icon.visible = not _items.is_empty()
	if _items.is_empty():
		_selected = &""
		%ItemName.text = "物品信息"
		%Info.text = "仓库为空"
		return
	var item: Dictionary = _items[index]
	_selected = item.id
	%ItemName.text = item.name
	%Icon.texture = item.icon
	%Discard.disabled = not ItemData.can_discard(_selected)
	%Info.text = "持有数量  ×%d\n\n%s" % [item.count, item.get("desc", item.get("description", ""))]
	if %Discard.disabled:
		%Info.text += "\n\n重要道具，不可丢弃"
	$Details.scroll_vertical = 0


func _begin_discard() -> void:
	if %Discard.disabled or _selected == &"":
		return
	var item: Dictionary = _items[%StockList.get_selected_items()[0]]
	%Discard.hide()
	%Confirmation.show()
	%Quantity.max_value = item.count
	%Quantity.value = 1
	%Quantity.visible = item.count > 1
	_update_warning(1)
	%Cancel.grab_focus()
	$Details.ensure_control_visible.call_deferred(%Confirm)


func _update_warning(value: float) -> void:
	%Warning.text = "丢弃%s ×%d？丢弃后无法找回。" % [%ItemName.text, int(value)]


func _cancel() -> void:
	%Confirmation.hide()
	%Discard.visible = not _items.is_empty()


func _confirm() -> void:
	if not %Confirmation.is_visible_in_tree() or not ItemData.can_discard(_selected):
		return
	_cancel()
	%StockList.grab_focus()
	discard_requested.emit(_selected, int(%Quantity.value))
