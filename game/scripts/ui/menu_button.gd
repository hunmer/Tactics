## 静态菜单沿用 UIFactory 的按钮样式和全局音效，场景可覆盖字号。
@tool
extends "res://ui/components/pixel_button.gd"

const MenuTheme := preload("res://scripts/ui/ui_theme.gd")


func _init() -> void:
	super()
	hover_sfx_enabled = false
	click_sfx_enabled = false
	MenuTheme.style_button(self)
