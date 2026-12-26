## battle_tutorial.gd — 前两章战术教学卡（可跳过、可回看；纯表现，不碰战斗状态与存档）
##
## 用法：调用方 add_child 实例后 play("ch01") 或 play("ch02")，可 await finished；
## 完成 / 跳过 / Esc 关闭时 emit 一次 finished 并 queue_free，未知章节延后一帧关闭收尾。
## 重看入口由调用方接线：我方空闲时按 F1 新建实例并 play(当前章节)。
extends CanvasLayer

signal finished

const ComponentThemeScript = preload("res://ui/theme/component_theme.gd")

## 战斗 HUD（battle_ui.gd）在 layer 101，本教学卡置于其上并模态拦截输入。
const TUTORIAL_LAYER: int = 102

## 页面文案依据 battle_ui_unit_menu.gd / battle_ui.gd / battle.gd 现有流程撰写，不写死数值。
const Bindings := preload("res://scripts/input_bindings.gd")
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
				"body": "确认预测后，点击目标或按 Enter 直接攻击。这回合还打不到敌人，可以选「待机」。",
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
	var pad := event is InputEventJoypadButton
	if Bindings.pressed(event, "cancel"):
		get_viewport().set_input_as_handled()
		_close()
	elif Bindings.pressed(event, "tutorial"):
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_page_up") or (pad and Bindings.pressed(event, "previous")):
		get_viewport().set_input_as_handled()
		_go_prev()
	elif event.is_action_pressed("ui_page_down") or (pad and Bindings.pressed(event, "next")):
		get_viewport().set_input_as_handled()
		_go_next()


func _unhandled_input(event: InputEvent) -> void:
	if _closed or not visible or not is_inside_tree():
		return
	# 未被按钮/容器消费的按键不再传给战场（防止在教学背后移动光标或触发战斗快捷键）。
	if (event is InputEventKey and event.pressed) or event is InputEventJoypadButton or event is InputEventJoypadMotion:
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
	_root = preload("res://ui/layouts/tutorial.tscn").instantiate()
	_root.theme = ComponentThemeScript.create()
	add_child(_root)
	_panel = _root.get_node("%TutorialPanel")
	_page_title = _root.get_node("%TutorialPageTitle")
	_scroll = _root.get_node("%TutorialScroll")
	_body_label = _root.get_node("%TutorialBody")
	_page_label = _root.get_node("%TutorialPageLabel")
	_prev_btn = _root.get_node("%TutorialPrevButton")
	_next_btn = _root.get_node("%TutorialNextButton")
	_finish_btn = _root.get_node("%TutorialFinishButton")
	_skip_btn = _root.get_node("%TutorialSkipButton")
	_prev_btn.pressed.connect(_go_prev)
	_next_btn.pressed.connect(_go_next)
	_finish_btn.pressed.connect(_close)
	_skip_btn.pressed.connect(_close)
	Bindings.watch(_root, _update_hints)


func _update_hints() -> void:
	_root.get_node("%TutorialHintLabel").text = "我方空闲时按 %s 重看 · %s 跳过" % [Bindings.label("tutorial"), Bindings.label("cancel")]
	if _chapter_id == "ch01" and _page_index == 3:
		_body_label.text = PAGES_BY_CHAPTER.ch01.pages[3].body.replace("Enter", Bindings.label("accept"))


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
	_update_hints()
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
