## srpg_title_view.gd — 标题屏：左侧菜单与双层旋转星盘
extends SrpgView


var _layout: Control
var _circles: Array[SrpgMagicCircle] = []


func _init() -> void:
	super._init()
	screen_id = "title"
	_layout = preload("res://ui/layouts/title.tscn").instantiate()
	add_child(_layout)
	_circles.assign([_layout.get_node("%Circle"), _layout.get_node("%Circle2")])
	_layout.get_node("%StartButton").pressed.connect(func() -> void: emit_action("title.start"))
	_layout.get_node("%ContinueButton").pressed.connect(func() -> void: emit_action("title.continue", {"save_id": str(model.get("save_id", ""))}))
	_layout.get_node("%TitleSavesButton").pressed.connect(func() -> void: emit_action("title.saves"))
	_layout.get_node("%TitleStudioProjectsButton").pressed.connect(func() -> void: emit_action("studio.projects"))
	_layout.get_node("%TitleStudioProjectsButton").visible = not OS.has_feature("web_sample")
	_layout.get_node("%TitleSettingsButton").pressed.connect(func() -> void: emit_action("title.settings"))


func _layout_body() -> void:
	# 手机横屏为五行触控按钮留出高度。
	var margin := _layout.get_node("MarginContainer") as PixelMargin
	margin.margin_top_v = 8 if _phone else 24
	margin.margin_bottom_v = 8 if _phone else 24
	_layout.get_node("%StatusBalance").visible = not _phone
	_layout.get_node("%Eyebrow").visible = not _phone
	_layout.get_node("%TitleMenu/Divider01").visible = not _phone
	_layout.get_node("%TitleActions").add_theme_constant_override("separation", 4 if _phone else 14)


func _rebuild() -> void:
	for circle: SrpgMagicCircle in _circles:
		circle.reduce_motion = reduce_motion
	_layout.get_node("%Eyebrow").text = str(model.get("eyebrow", "A GOTHIC TACTICAL RPG"))
	_layout.get_node("%Title").text = str(model.get("title", "SRPG"))
	var subtitle := str(model.get("subtitle", "等待战役数据接入"))
	var profile: Dictionary = model.get("profile_summary", {})
	if not profile.is_empty():
		subtitle = "%s · 资金 %s · 完成 %s/%s" % [str(profile.get("name", "档案")), str(profile.get("gold", "—")), str(profile.get("completed_count", "—")), str(profile.get("level_count", "—"))]
	_layout.get_node("%Subtitle").text = subtitle
	var start := _layout.get_node("%StartButton") as Button
	start.text = str(model.get("start_text", "开始征程"))
	start.disabled = not bool(model.get("can_start", true))
	var continue_button := _layout.get_node("%ContinueButton") as Button
	continue_button.text = str(model.get("continue_text", "继续征程"))
	var continue_level: Dictionary = model.get("continue_level", {})
	continue_button.disabled = not bool(model.get("can_continue", continue_level.get("available", false)))
	continue_button.tooltip_text = "没有可继续的档案" if continue_button.disabled else "继续最近档案"
	_layout.get_node("%Status").text = str(model.get("status_text", "存档与章节由会话系统提供"))
