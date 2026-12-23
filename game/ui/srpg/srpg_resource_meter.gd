class_name SrpgResourceMeter
extends HBoxContainer


func configure(title: String, image: Texture2D, skin: StringName) -> void:
	$Accent.texture = image
	$Accent.visible = image != null
	$Body/Header/Caption.text = title
	$Body/Bar.skin = skin


func set_amount(current: int, capacity: int) -> void:
	capacity = maxi(0, capacity)
	current = clampi(current, 0, capacity)
	$Body/Bar.max_value = maxi(1, capacity)
	$Body/Bar.value = current
	$Body/Header/Amount.text = "%d / %d" % [current, capacity]
