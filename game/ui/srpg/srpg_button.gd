## srpg_button.gd — 保留 PixelButton 行为并切换为 SRPG Theme Type Variation
@tool
class_name SrpgButton
extends PixelButton

const Paper := preload("res://ui/layouts/button_paper.tscn")
var _paper: Polygon2D

@export var paper_enabled := true:
	set(value):
		paper_enabled = value
		queue_redraw()

@export var skin: StringName = ComponentThemeScript.SRPG_PLAQUE_BUTTON:
	set(value):
		skin = value
		if is_inside_tree():
			theme_type_variation = skin


func _ready() -> void:
	super._ready()
	theme_type_variation = skin
	if skin == ComponentThemeScript.SRPG_ICON_BUTTON and text.is_empty():
		icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	_sync_paper()


func _draw() -> void:
	_sync_paper()


func _sync_paper() -> void:
	# 仅给透明九宫格皮肤铺底，保留列表行、技能节点和自定义实色按钮。
	var enabled := paper_enabled and not flat and get_theme_stylebox("normal") is StyleBoxTexture
	if _paper == null and enabled:
		var layer := Paper.instantiate()
		_paper = layer.get_node("Surface")
		add_child(layer, false, Node.INTERNAL_MODE_BACK)
	if _paper == null:
		return
	_paper.visible = enabled and size.x > 0 and size.y > 0
	if not _paper.visible:
		return
	var outline := _paper_outline()
	if _paper.polygon != outline:
		_paper.polygon = outline
		_paper.uv = outline
	var tint := Color("807069")
	if skin == ComponentThemeScript.SRPG_PLAQUE_DANGER:
		tint = Color("984947")
	elif skin == ComponentThemeScript.SRPG_TAB_ACTIVE:
		tint = Color("998462")
	match get_draw_mode():
		DRAW_HOVER:
			tint = tint.lightened(0.18)
		DRAW_PRESSED, DRAW_HOVER_PRESSED:
			tint = tint.darkened(0.30)
		DRAW_DISABLED:
			tint = Color("514d4bac")
	_paper.color = tint


## 对齐各皮肤九宫格的固定端饰。UV 使用本地像素坐标，拉宽时纸纹不变形。
func _paper_outline() -> PackedVector2Array:
	var w := size.x
	var h := size.y
	var inset := 3.0
	var corner := 0.0
	var blade := skin == ComponentThemeScript.SRPG_BLADE_BUTTON
	match skin:
		ComponentThemeScript.SRPG_BLADE_BUTTON:
			inset = 6.0
			corner = 30.0
		ComponentThemeScript.SRPG_PLAQUE_BUTTON, ComponentThemeScript.SRPG_PLAQUE_DANGER:
			corner = 28.0
		ComponentThemeScript.SRPG_ICON_BUTTON:
			inset = 1.0
			corner = 12.0
		ComponentThemeScript.SRPG_TAB, ComponentThemeScript.SRPG_TAB_ACTIVE:
			inset = 4.0
	inset = minf(inset, minf(w, h) * 0.2)
	var left := 0.0 if blade else inset
	var right := w - inset
	if corner == 0.0:
		return PackedVector2Array([Vector2(left, inset), Vector2(right, inset),
			Vector2(right, h - inset), Vector2(left, h - inset)])
	var arc := minf(corner, (right - left) * 0.45)
	var tip := minf(arc * 0.36, 10.0)
	var mid := h * 0.5
	var bend := (mid - inset) * 0.38
	var points := PackedVector2Array([Vector2(left if blade else left + arc, inset),
		Vector2(right - arc, inset), Vector2(right - arc * 0.83, mid - bend),
		Vector2(right - tip, mid), Vector2(right - arc * 0.83, mid + bend),
		Vector2(right - arc, h - inset), Vector2(left if blade else left + arc, h - inset)])
	if not blade:
		points.append_array(PackedVector2Array([Vector2(left + arc * 0.83, mid + bend),
			Vector2(left + tip, mid), Vector2(left + arc * 0.83, mid - bend)]))
	return points


## 悬停和按下仍沿用主题反馈。传入透明色恢复默认皮肤。
func set_border_color(color: Color) -> void:
	SrpgSkin.tint(self, &"normal", color)
	SrpgSkin.tint(self, &"disabled", color)
