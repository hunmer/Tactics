@tool
extends "res://ui/srpg/screen_layout.gd"


func _ready() -> void:
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	var card := %GrowthCard as Control
	var panel := $LevelUpPanel as Control
	var ratio := minf(size.x / 1120.0, size.y / 720.0)
	panel.scale = Vector2.ONE * ratio
	panel.size.x = size.x * 0.9 / maxf(ratio, 0.001)
	panel.position.y = size.y - (panel.size.y + 18.0) * ratio
	var ribbon := %UnitName as Label
	card.scale = Vector2.ONE * minf(size.x * 0.44 / ribbon.size.x,
		(panel.position.y - card.position.y - 42.0 * ratio) / card.size.y)
	# 折带两端伸出成长卡，给左侧的折角留出屏幕边距。
	card.position.x = maxf(size.x * 0.03, size.x * 0.01 - ribbon.position.x * card.scale.x)
