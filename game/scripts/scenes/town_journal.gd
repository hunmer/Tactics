extends ColorRect

const Quests = preload("res://scripts/campaign/town_sidequests.gd")
const Ui = preload("res://ui/srpg/srpg_ui.gd")
const Tokens = preload("res://ui/theme/component_theme.gd")

@onready var list: PixelVBox = %QuestList
var _records: Dictionary
var _names := {}
var _tracked := ""
var _selected := ""


func _ready() -> void:
	%Close.pressed.connect(queue_free)
	%Track.pressed.connect(_toggle_tracking)
	%Active.pressed.connect(_show_tab.bind(true))
	%Completed.pressed.connect(_show_tab.bind(false))


func present(records: Dictionary, residents: Array) -> void:
	_records = records
	_tracked = get_node("/root/CampaignSession").town_quest_context().get("tracked_quest", "")
	_names.clear()
	for npc in residents:
		_names[npc.get("assetId", "")] = npc.name
	var active := 0
	for record in records.values():
		if record.state == "active":
			active += 1
	%Active.text = "进行中  %d" % active
	%Completed.text = "已完成  %d" % (records.size() - active)
	_show_tab(true)
	%Active.grab_focus()


func _show_tab(active: bool) -> void:
	%Active.skin = Tokens.SRPG_TAB_ACTIVE if active else Tokens.SRPG_TAB
	%Completed.skin = Tokens.SRPG_TAB if active else Tokens.SRPG_TAB_ACTIVE
	Ui.clear_children(list)
	_selected = ""
	for id in _records:
		if (_records[id].state == "active") != active:
			continue
		var row := Ui.button(Quests.QUESTS[id].title, "", Tokens.SRPG_PICKER_ROW)
		row.name = "Quest_" + id
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.toggle_mode = true
		row.pressed.connect(_show_quest.bind(id))
		list.add_child(row)
		if _selected.is_empty() or id == _tracked:
			_selected = id
	%Body.visible = not _selected.is_empty()
	%Empty.visible = _selected.is_empty()
	if _selected.is_empty():
		%Empty.text = "暂无进行中的任务\n与头顶有金色感叹号的居民交谈，接取委托。" if active else "暂无已完成的任务"
		return
	_show_quest(_selected)
	_reveal_selection.call_deferred()


func _reveal_selection() -> void:
	# 同帧切换页签会销毁旧行，排版后再取当前选中项。
	if not _selected.is_empty() and is_inside_tree():
		%ListScroll.ensure_control_visible(list.get_node("Quest_" + _selected))


func _show_quest(id: String) -> void:
	_selected = id
	for row: SrpgButton in list.get_children():
		row.set_pressed_no_signal(row.name == "Quest_" + id)
		row.icon = Ui.Assets.ui_texture("icon_flags.png") if row.name == "Quest_" + _tracked else null
	var quest: Dictionary = Quests.QUESTS[id]
	var entry: Dictionary = _records[id]
	%QuestTitle.text = quest.title
	%Giver.text = "委托人　" + str(_names[quest.npc]) if _names.has(quest.npc) else "委托地点　松溪行营"
	%Track.visible = entry.state == "active"
	%Track.text = "取消追踪" if id == _tracked else "追踪任务"
	%Track.skin = Tokens.SRPG_PLAQUE_SECONDARY if id == _tracked else Tokens.SRPG_PLAQUE_BUTTON
	%TrackError.hide()
	%Goal.text = quest.goal
	%Heading.text = "当前进度" if entry.state == "active" else "任务回顾"
	%Description.text = Quests.progress(id, entry) if entry.state == "active" else Quests.detail(id, _records).text
	%DetailScroll.scroll_vertical = 0


func _toggle_tracking() -> void:
	var next := "" if _selected == _tracked else _selected
	if not get_node("/root/CampaignSession").track_town_quest(next):
		%TrackError.show()
		return
	_tracked = next
	_show_quest(_selected)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE, KEY_J]:
		get_viewport().set_input_as_handled()
		queue_free()
