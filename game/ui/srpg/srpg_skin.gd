## 仅复制当前控件的九宫格样式，保留共享纹理和主题原色。
class_name SrpgSkin
extends RefCounted


static func tint(control: Control, state: StringName, color: Color) -> void:
	control.remove_theme_stylebox_override(state)
	if color == Color.TRANSPARENT:
		return
	var source := control.get_theme_stylebox(state) as StyleBoxTexture
	if source == null:
		return
	var style := source.duplicate() as StyleBoxTexture
	style.modulate_color = Color(color, color.a * source.modulate_color.a)
	control.add_theme_stylebox_override(state, style)
