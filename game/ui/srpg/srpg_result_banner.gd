extends HBoxContainer


func show_outcome(outcome: String, title: String = "") -> void:
	var emblem := "icon_flags.png"
	var caption := "战斗结算"
	var tint := Color("e8d7af")
	match outcome:
		"win", "victory":
			emblem = "icon_trophy.png"
			caption = "战斗胜利"
			tint = Color("f5cd72")
		"lose", "defeat", "failure":
			emblem = "icon_skull.png"
			caption = "战斗失败"
			tint = Color("f39480")
		"abandon":
			caption = "已撤离"
	$Emblem.texture = SrpgAssets.ui_texture(emblem)
	$ResultTitle.text = title if not title.is_empty() else caption
	modulate = tint
