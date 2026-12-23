## 标题菜单的场景跳转由 Title.tscn 中的 pressed 信号触发。
extends Control

@onready var start_btn: Button = $Menu/StartButton


func _ready() -> void:
	start_btn.grab_focus()


func _on_skills() -> void:
	get_tree().change_scene_to_file("res://scenes/SkillList.tscn")


func _on_start() -> void:
	get_tree().change_scene_to_file("res://scenes/Campaign.tscn")
