extends HBoxContainer

const VICTORY := preload("res://assets/ui/battle_results/victory_b1.png")
const DEFEAT := preload("res://assets/ui/battle_results/defeat.png")


func show_outcome(outcome: String, title: String = "") -> void:
	var art: Texture2D
	var emblem := "icon_flags.png"
	var caption := "战斗结算"
	var tint := Color.WHITE
	match outcome:
		"win", "victory":
			art = VICTORY
			emblem = "icon_trophy.png"
			caption = "战斗胜利"
			tint = Color("f5cd72")
		"lose", "defeat", "failure":
			art = DEFEAT
			emblem = "icon_skull.png"
			caption = "战斗失败"
			tint = Color("f39480")
		"abandon":
			caption = "已撤离"
	# 自定义标题和撤离沿用文字横幅。
	var use_art := art != null and (title.is_empty() or title == caption or title == caption.trim_prefix("战斗"))
	$OutcomeArt.texture = art
	$OutcomeArt.visible = use_art
	$OutcomeArt.accessibility_name = caption
	for part in [$Left, $Emblem, $ResultTitle, $Right]:
		part.visible = not use_art
	if use_art:
		modulate = Color.WHITE
		return
	$Emblem.texture = SrpgAssets.ui_texture(emblem)
	$ResultTitle.text = title if not title.is_empty() else caption
	modulate = tint
