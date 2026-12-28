extends PanelContainer

const Assets = preload("res://ui/srpg/srpg_assets.gd")


func set_hovered_unit(unit: Dictionary) -> void:
	visible = not unit.is_empty()
	if unit.is_empty():
		return
	var portrait_value := str(unit.get("portrait", ""))
	%Portrait.texture = Assets.portrait(portrait_value, false)
	%Portrait.flip_h = Assets.should_flip(portrait_value, "left")
	%HoverUnitName.text = str(unit["name"])
	%HoverUnitClass.text = "%s · Lv.%d" % [unit["class_name"], unit["level"]]
	_set_hover_meter(%HoverHp, %HoverHpValue, unit["hp"], unit["max_hp"])
	_set_hover_meter(%HoverMp, %HoverMpValue, unit["mp"], unit["max_mp"])


func _set_hover_meter(bar: ProgressBar, label: Label, current: int, capacity: int) -> void:
	bar.max_value = maxi(capacity, 1)
	bar.value = current if capacity > 0 else 0
	label.text = "%d / %d" % [current, capacity]
