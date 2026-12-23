class_name SrpgInfoRow
extends HBoxContainer


func set_status(title: String, image: Texture2D, turns: int, beneficial: bool) -> void:
	$Accent.texture = image
	$Accent.visible = image != null
	$Caption.text = title
	$Detail.text = "%d 回合" % maxi(turns, 0)
	$Detail.theme_type_variation = &"SrpgGreen" if beneficial else &"SrpgRed"


func set_objective(title: String, progress: int, target: int) -> void:
	target = maxi(target, 1)
	progress = clampi(progress, 0, target)
	var done := progress == target
	$Accent.texture = SrpgAssets.ui_texture("icon_check.png" if done else "icon_flags.png")
	$Accent.visible = true
	$Caption.text = title
	$Detail.text = "已完成" if done else "%d / %d" % [progress, target]
	$Detail.theme_type_variation = &"SrpgGreen" if done else &"SrpgGold"
