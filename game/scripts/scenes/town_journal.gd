extends ColorRect

const Quests = preload("res://scripts/campaign/town_sidequests.gd")

@onready var tabs: TabBar = %Tabs
@onready var list: ItemList = %QuestList
var _records: Dictionary
var _names := {}
var _tracked := ""


func _ready() -> void:
	%Close.pressed.connect(queue_free)
	%Track.pressed.connect(_toggle_tracking)
	tabs.tab_changed.connect(_show_tab)
	list.item_selected.connect(_show_quest)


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
	tabs.set_tab_title(0, "进行中  %d" % active)
	tabs.set_tab_title(1, "已完成  %d" % (records.size() - active))
	_show_tab(tabs.current_tab)
	tabs.grab_focus()


func _show_tab(index: int) -> void:
	list.clear()
	var selected := 0
	for id in _records:
		if (_records[id].state == "active") == (index == 0):
			var row := list.add_item(Quests.QUESTS[id].title)
			list.set_item_metadata(row, id)
			if id == _tracked:
				list.set_item_text(row, "◆ " + Quests.QUESTS[id].title)
				selected = row
	%Body.visible = list.item_count > 0
	%Empty.visible = list.item_count == 0
	if list.item_count == 0:
		%Empty.text = "暂无进行中的任务\n与头顶有金色感叹号的居民交谈，接取委托。" if index == 0 else "暂无已完成的任务"
		return
	list.select(selected)
	_show_quest(selected)


func _show_quest(index: int) -> void:
	var id: String = list.get_item_metadata(index)
	var quest: Dictionary = Quests.QUESTS[id]
	var entry: Dictionary = _records[id]
	%QuestTitle.text = quest.title
	%Giver.text = "委托人　" + str(_names[quest.npc]) if _names.has(quest.npc) else "委托地点　松溪行营"
	%Track.visible = entry.state == "active"
	%Track.text = "取消追踪" if id == _tracked else "追踪任务"
	%TrackError.hide()
	var heading := "当前进度" if entry.state == "active" else "任务回顾"
	var progress := Quests.progress(id, entry) if entry.state == "active" else str(Quests.detail(id, _records).text)
	%Description.text = "[color=#ffdb91]任务目标[/color]\n%s\n\n[color=#ffdb91]%s[/color]\n%s" % [quest.goal, heading, progress]
	%Description.scroll_to_line(0)


func _toggle_tracking() -> void:
	var row := list.get_selected_items()[0]
	var id: String = list.get_item_metadata(row)
	var next := "" if id == _tracked else id
	if not get_node("/root/CampaignSession").track_town_quest(next):
		%TrackError.show()
		return
	_tracked = next
	for i in list.item_count:
		var key: String = list.get_item_metadata(i)
		list.set_item_text(i, ("◆ " if key == _tracked else "") + Quests.QUESTS[key].title)
	_show_quest(row)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE, KEY_J]:
		get_viewport().set_input_as_handled()
		queue_free()
