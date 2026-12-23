## 入场菜单仅提供占位反馈，按钮顺序和布局由 HomeEntry.tscn 管理。
extends Control

const TOAST_SECONDS := 1.8

var _toast_seq := 0
@onready var _toast: Label = $Toast


func _ready() -> void:
	for button in $MenuCenter/MenuList.get_children():
		if button is Button:
			button.pressed.connect(_on_placeholder.bind(button.text))
	$MenuCenter/MenuList/BtnStart.grab_focus.call_deferred()


## 轻量占位反馈：底部淡显提示，TOAST_SECONDS 秒后自动消失；重复点击重置计时。
func _show_toast(text: String) -> void:
	_toast_seq += 1
	var seq := _toast_seq
	_toast.text = text
	_toast.visible = true
	await get_tree().create_timer(TOAST_SECONDS).timeout
	if seq == _toast_seq and is_instance_valid(_toast):
		_toast.visible = false


# ============================================================
# 按钮占位处理
# ============================================================

func _on_placeholder(caption: String) -> void:
	_show_toast("「%s」功能为占位，暂未实现" % caption)
