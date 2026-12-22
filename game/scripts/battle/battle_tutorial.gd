## battle_tutorial.gd — 前两章战术教学卡（可跳过、可回看；纯表现，不碰战斗状态与存档）
##
## 用法：调用方 add_child 实例后 play("ch01") 或 play("ch02")，可 await finished；
## 完成 / 跳过 / Esc 关闭时 emit 一次 finished 并 queue_free，未知章节延后一帧关闭收尾。
## 重看入口由调用方接线：我方空闲时按 F1 新建实例并 play(当前章节)。
extends CanvasLayer

signal finished

const ComponentThemeScript = preload("res://ui/theme/component_theme.gd")
const UIThemeScript = preload("res://scripts/ui/ui_theme.gd")
const PixelPanelScene: PackedScene = preload("res://ui/components/pixel_panel.tscn")
const PixelButtonScript = preload("res://ui/components/pixel_button.gd")
const PixelVBoxScript = preload("res://ui/components/pixel_v_box.gd")
const PixelHBoxScript = preload("res://ui/components/pixel_h_box.gd")
const PixelMarginScript = preload("res://ui/components/pixel_margin.gd")
const PixelCenterScript = preload("res://ui/components/pixel_center.gd")
const PixelScrollScript = preload("res://ui/components/pixel_scroll.gd")

## 战斗 HUD（battle_ui.gd）在 layer 101，本教学卡置于其上并模态拦截输入。
const TUTORIAL_LAYER: int = 102

const REPLAY_HINT: String = "我方空闲时按 F1 重看 · Esc 跳过"

## 页面文案依据 battle_ui_unit_menu.gd / battle_ui.gd / battle.gd 现有流程撰写，不写死数值。
const PAGES_BY_CHAPTER: Dictionary = {
	"ch01": {
		"heading": "第一章 · 基础行动指引",
		"pages": [
			{
				"title": "1. 选友军",
				"body": "我方回合时，点击还没行动的我方角色。蓝格表示移动范围，红格表示攻击范围。",
			},
			{
				"title": "2. 移动",
				"body": "点击蓝格里的空地移动。想留在原地，就再点一次角色打开行动菜单。",
			},
			{
				"title": "3. 看预测",
				"body": "点「攻击」，选择「普通攻击」和目标，查看伤害、命中和剩余 HP 预测。看不到「攻击」时，先移动靠近敌人。",
			},
			{
				"title": "4. 发动攻击",
				"body": "核对预测后，点击目标或按 Enter 直接攻击。这回合还打不到敌人，可以选「待机」。",
			},
			{
				"title": "5. 结束回合",
				"body": "「待机」只结束当前角色的行动。全员行动完会自动结束回合，也可以直接点「结束回合」。",
			},
		],
	},
	"ch02": {
		"heading": "第二章 · 进阶战术指引",
		"pages": [
			{
				"title": "1. 战技与 MP",
				"body": "选中角色，点「战技」查看每招需要的 MP。MP 不足时，可以改用不消耗 MP 的普通攻击。",
			},
			{
				"title": "2. 治疗友军",
				"body": "让会治疗的角色靠近受伤的友军。在「战技」中选治疗技能，再选友军。核对恢复量后点「确认施放」。",
			},
			{
				"title": "3. 地形与站位",
				"body": "在「情报」页查看地形提供的防御和回避加成。试着让前排站上有利地形，再确认敌人能否攻击后排。",
			},
		],
	},
}

var _chapter_id: String = ""
var _page_index: int = 0
var _closed: bool = false
var _root: Control = null
var _panel: PanelContainer = null
var _page_title: Label = null
var _body_label: Label = null
var _scroll: ScrollContainer = null
var _page_label: Label = null
var _hint_label: Label = null
var _prev_btn: Button = null
var _next_btn: Button = null
var _finish_btn: Button = null
var _skip_btn: Button = null


func _init() -> void:
	layer = TUTORIAL_LAYER


func play(chapter_id: String) -> void:
	if not PAGES_BY_CHAPTER.has(chapter_id):
		# 延后一帧再收尾：保证调用方同步执行完 play() 后注册的 await finished 不会丢。
		_chapter_id = chapter_id
		_close_next_frame()
		return
	_chapter_id = chapter_id
	_page_index = 0
	_ensure_built()
	visible = true
	_refresh_page()
	call_deferred("_ensure_focus_inside")


func get_page_index() -> int:
	return _page_index


func get_page_count() -> int:
	var entry: Dictionary = PAGES_BY_CHAPTER.get(_chapter_id, {})
	return (entry.get("pages", []) as Array).size()


func _input(event: InputEvent) -> void:
	if _closed or not visible or not is_inside_tree():
		return
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	match key_event.keycode:
		KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_close()
		KEY_F1:
			# 教学卡已打开时吞掉 F1，避免调用方重复叠开第二张卡。
			get_viewport().set_input_as_handled()
		KEY_PAGEUP:
			get_viewport().set_input_as_handled()
			_go_prev()
		KEY_PAGEDOWN:
			get_viewport().set_input_as_handled()
			_go_next()


func _unhandled_input(event: InputEvent) -> void:
	if _closed or not visible or not is_inside_tree():
		return
	# 未被按钮/容器消费的按键不再传给战场（防止在教学背后移动光标或触发战斗快捷键）。
	if event is InputEventKey and (event as InputEventKey).pressed:
		get_viewport().set_input_as_handled()


func _close_next_frame() -> void:
	if not is_inside_tree():
		_close.call_deferred()
		return
	await get_tree().process_frame
	_close()


func _close() -> void:
	if _closed:
		return
	_closed = true
	finished.emit()
	queue_free()


func _go_prev() -> void:
	if _closed or _page_index <= 0:
		return
	_page_index -= 1
	_refresh_page()


func _go_next() -> void:
	if _closed or _page_index >= get_page_count() - 1:
		return
	_page_index += 1
	_refresh_page()


func _ensure_built() -> void:
	if _root != null and is_instance_valid(_root):
		return
	_root = Control.new()
	_root.name = "TutorialRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.theme = ComponentThemeScript.create()
	add_child(_root)

	var margin := PixelMarginScript.new()
	margin.name = "TutorialMargin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.call("set_margin_all", ComponentThemeScript.SPACE_LG)
	_root.add_child(margin)

	var center := PixelCenterScript.new() as CenterContainer
	center.name = "TutorialCenter"
	margin.add_child(center)

	_panel = PixelPanelScene.instantiate() as PanelContainer
	_panel.name = "TutorialPanel"
	_panel.custom_minimum_size = Vector2(ComponentThemeScript.SRPG_RESULTS_WIDTH, 0)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(_panel)

	var slot := _panel.call("get_content_slot") as Container
	var body_box := PixelVBoxScript.new()
	body_box.name = "TutorialBodyBox"
	body_box.gap = ComponentThemeScript.SPACE_MD
	body_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	slot.add_child(body_box)

	_page_title = _make_label("TutorialPageTitle", ComponentThemeScript.FONT_BODY, UIThemeScript.ACCENT)
	body_box.add_child(_page_title)

	_scroll = PixelScrollScript.new() as ScrollContainer
	_scroll.name = "TutorialScroll"
	_scroll.custom_minimum_size = Vector2(0, ComponentThemeScript.SRPG_DIALOG_HEIGHT)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_box.add_child(_scroll)

	_body_label = _make_label("TutorialBody", ComponentThemeScript.FONT_BODY, UIThemeScript.TEXT_MAIN)
	_body_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_body_label)

	var info_row := PixelHBoxScript.new() as HBoxContainer
	info_row.name = "TutorialInfoRow"
	info_row.gap = ComponentThemeScript.SPACE_MD
	body_box.add_child(info_row)

	_page_label = _make_label("TutorialPageLabel", ComponentThemeScript.FONT_CAPTION, UIThemeScript.TEXT_DIM)
	_page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_row.add_child(_page_label)

	_hint_label = _make_label("TutorialHintLabel", ComponentThemeScript.FONT_CAPTION, UIThemeScript.TEXT_DIM)
	_hint_label.text = REPLAY_HINT
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	info_row.add_child(_hint_label)

	var nav_row := PixelHBoxScript.new() as HBoxContainer
	nav_row.name = "TutorialNavRow"
	nav_row.gap = ComponentThemeScript.SPACE_MD
	nav_row.alignment = BoxContainer.ALIGNMENT_END
	body_box.add_child(nav_row)

	_prev_btn = _make_button("TutorialPrevButton", "上页", 1, _go_prev)
	nav_row.add_child(_prev_btn)
	_next_btn = _make_button("TutorialNextButton", "下页", 0, _go_next)
	nav_row.add_child(_next_btn)
	_finish_btn = _make_button("TutorialFinishButton", "完成", 0, _close)
	nav_row.add_child(_finish_btn)
	_skip_btn = _make_button("TutorialSkipButton", "跳过", 1, _close)
	nav_row.add_child(_skip_btn)


func _make_label(node_name: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _make_button(node_name: String, text: String, semantic: int, handler: Callable) -> Button:
	var btn := PixelButtonScript.new()
	btn.name = node_name
	btn.text = text
	btn.semantic = semantic
	btn.focus_mode = Control.FOCUS_ALL
	btn.pressed.connect(handler)
	return btn


func _refresh_page() -> void:
	if _panel == null:
		return
	var chapter_entry: Dictionary = PAGES_BY_CHAPTER.get(_chapter_id, {})
	var pages: Array = chapter_entry.get("pages", [])
	if pages.is_empty():
		return
	_page_index = clampi(_page_index, 0, pages.size() - 1)
	var page: Dictionary = pages[_page_index]
	_panel.set("title", String(chapter_entry.get("heading", "战术教学")))
	_page_title.text = String(page.get("title", ""))
	_body_label.text = String(page.get("body", ""))
	_page_label.text = "第 %d/%d 页" % [_page_index + 1, pages.size()]
	_scroll.scroll_vertical = 0
	var is_last := _page_index >= pages.size() - 1
	_prev_btn.disabled = _page_index <= 0
	_next_btn.disabled = is_last
	_next_btn.visible = not is_last
	_skip_btn.visible = not is_last
	_finish_btn.visible = is_last
	_ensure_focus_inside()


func _ensure_focus_inside() -> void:
	if _closed or _root == null or not is_inside_tree():
		return
	var owner := get_viewport().gui_get_focus_owner()
	if owner != null and _root.is_ancestor_of(owner) and owner.is_visible_in_tree() \
			and not (owner is BaseButton and (owner as BaseButton).disabled):
		return
	if _next_btn != null and _next_btn.visible and not _next_btn.disabled:
		_next_btn.grab_focus()
	elif _finish_btn != null and _finish_btn.visible:
		_finish_btn.grab_focus()
	elif _prev_btn != null and _prev_btn.visible and not _prev_btn.disabled:
		_prev_btn.grab_focus()
