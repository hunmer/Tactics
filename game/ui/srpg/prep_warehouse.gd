extends HBoxContainer

signal withdraw_requested(item_id: StringName)
signal discard_requested(item_id: StringName, count: int)

const ITEM_TYPES := {"": "全部物品", "consumable": "消耗品", "throwable": "投掷物", "buff": "增益品", "equip": "装备品", "camp": "营地道具"}
const Ui = preload("res://ui/srpg/srpg_ui.gd")
const Styles = preload("res://ui/theme/component_theme.gd")

var _stock: Array = []
var _cell: SrpgButton
var _recipient := ""
var _selected := &""


func _ready() -> void:
	hidden.connect(_show_item.bind({}, null))
	for kind: String in ITEM_TYPES:
		%StockFilter.add_item(ITEM_TYPES[kind])
		%StockFilter.set_item_metadata(%StockFilter.item_count - 1, kind)
	%StockFilter.item_selected.connect(_filter.unbind(1))
	%StockSearch.text_changed.connect(_filter.unbind(1))
	%Withdraw.pressed.connect(func(): withdraw_requested.emit(_selected))
	%Discard.pressed.connect(_begin_discard)
	%Quantity.value_changed.connect(_update_warning)
	%Cancel.pressed.connect(func():
		_cancel()
		%Discard.grab_focus())
	%Confirm.pressed.connect(_confirm)


func set_items(items: Array, recipient := "") -> void:
	_stock = items
	_recipient = recipient
	%Withdraw.tooltip_text = "取到%s的背包" % recipient
	_filter()


func _filter() -> void:
	var kind := str(%StockFilter.get_item_metadata(%StockFilter.selected))
	var query: String = %StockSearch.text.strip_edges()
	Ui.clear_children(%StockList)
	_cell = null
	var current := {}
	for item: Dictionary in _stock:
		if not kind.is_empty() and item.get("type", "") != kind:
			continue
		if not query.is_empty() and str(item.name).findn(query) < 0:
			continue
		var cell: SrpgButton = %StockList.make_cell(item, "StockEntry_")
		%StockList.add_child(cell)
		cell.pressed.connect(_select.bind(item, cell))
		if item.id == _selected:
			current = item
			_cell = cell
	if kind.is_empty() and query.is_empty() and not _stock.is_empty():
		%StockList.fill_empty_slots()
	%StockEmpty.text = "仓库为空" if _stock.is_empty() else "没有符合条件的物品"
	%StockEmpty.visible = %StockList.get_child_count() == 0
	%StockScroll.visible = not %StockEmpty.visible
	%StockList.update_columns()
	_show_item(current, _cell)


func _select(item: Dictionary, cell: SrpgButton) -> void:
	if cell == _cell:
		_show_item({}, null)
	else:
		_show_item(item, cell)
	%StockScroll.ensure_control_visible.call_deferred(cell)


func _show_item(item: Dictionary, cell: SrpgButton) -> void:
	if _cell:
		_cell.skin = Styles.SRPG_PICKER_ROW
	_cell = cell
	_selected = item.get("id", &"")
	$Details.visible = cell != null
	_cancel()
	if not cell:
		return
	cell.skin = Styles.SRPG_ROSTER_SELECTED
	%Quantity.max_value = item.count
	%ItemName.text = item.name
	%Icon.texture = item.icon
	%Discard.disabled = not ItemData.can_discard(_selected)
	%Info.text = "持有数量  ×%d\n\n%s" % [item.count, item.get("desc", item.get("description", ""))]
	if %Discard.disabled:
		%Info.text += "\n\n重要道具，不可丢弃"
	$Details/Scroll.scroll_vertical = 0


func _begin_discard() -> void:
	if %Discard.disabled or _selected == &"":
		return
	%Discard.hide()
	%Withdraw.hide()
	%Confirmation.show()
	%Quantity.value = 1
	%Quantity.visible = %Quantity.max_value > 1
	_update_warning(1)
	%Cancel.grab_focus()


func _update_warning(value: float) -> void:
	%Warning.text = "丢弃%s ×%d？丢弃后无法找回。" % [%ItemName.text, int(value)]


func _cancel() -> void:
	%Confirmation.hide()
	%Discard.visible = _cell != null
	%Withdraw.visible = _cell != null and not _recipient.is_empty()


func _confirm() -> void:
	if not %Confirmation.is_visible_in_tree() or not ItemData.can_discard(_selected):
		return
	_cancel()
	_cell.grab_focus()
	discard_requested.emit(_selected, int(%Quantity.value))
