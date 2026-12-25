## studio_projects_view.gd — 显示工作室目录和已安装版本，发出用户操作。
extends Control

signal address_changed
signal refresh_requested(base_url: String)
signal install_requested(project_id: String, version: String)
signal package_requested(path: String)
signal play_requested(server_id: String, project_id: String, version: String)
signal local_sync_requested
signal play_local_requested(project_id: String, version: String)
signal cancel_requested
signal back_requested
## 战场热更新开关（开发用）：仅本地同步实时战役在调试运行时生效。
signal hot_reload_toggled(enabled: bool)

const ComponentThemeScript = preload("res://ui/theme/component_theme.gd")
const UIThemeScript = preload("res://scripts/ui/ui_theme.gd")

var _address: PixelLineEdit
var _refresh: PixelButton
var _local_sync: PixelButton
var _import_package: PixelButton
var _cancel: PixelButton
var _back: PixelButton
var _status: Label
var _progress: ProgressBar
var _catalog: PixelVBox
var _local: PixelVBox
var _local_panel: PixelPanel
var _installed: PixelVBox
var _row_actions: Array[PixelButton] = []
var _hot_reload: PixelCheckButton
var _hot_reload_hint: Label


func _ready() -> void:
	theme = ComponentThemeScript.create()
	var layout := preload("res://ui/layouts/studio.tscn").instantiate()
	add_child(layout)
	_back = layout.get_node("%Back")
	_address = layout.get_node("%Address")
	_refresh = layout.get_node("%Refresh")
	_local_sync = layout.get_node("%LocalSync")
	_import_package = layout.get_node("%ImportPackage")
	_cancel = layout.get_node("%Cancel")
	_hot_reload = layout.get_node("%HotReload")
	_hot_reload_hint = layout.get_node("%HotReloadHint")
	_status = layout.get_node("%Status")
	_progress = layout.get_node("%InstallProgress")
	_progress.hide()
	_local_panel = layout.get_node("%LocalPanel")
	_local = layout.get_node("%Local")
	_installed = layout.get_node("%Installed")
	_catalog = layout.get_node("%Catalog")
	var package_dialog := layout.get_node("%PackageDialog") as FileDialog
	_back.pressed.connect(func() -> void: back_requested.emit())
	_address.text_changed.connect(func(_text: String) -> void: address_changed.emit())
	_address.text_submitted.connect(func(_text: String) -> void:
		if not _refresh.disabled:
			_request_refresh())
	_refresh.pressed.connect(_request_refresh)
	_local_sync.pressed.connect(func() -> void: local_sync_requested.emit())
	_import_package.visible = package_requested.has_connections()
	package_dialog.file_selected.connect(func(path: String) -> void: package_requested.emit(path))
	_import_package.pressed.connect(func() -> void: package_dialog.popup_centered_ratio(0.7))
	_cancel.pressed.connect(func() -> void: cancel_requested.emit())
	_hot_reload.toggled.connect(func(on: bool) -> void: hot_reload_toggled.emit(on))
	set_status("")
	show_local([])
	show_installed([])
	show_catalog([])
	_back.grab_focus()


## 同步战场热更新开关状态与范围说明（checked 只回显不触发信号）。
func set_hot_reload(enabled: bool, editable: bool, hint: String) -> void:
	_hot_reload.set_pressed_no_signal(enabled)
	_hot_reload.disabled = not editable
	_hot_reload_hint.text = hint
	_hot_reload_hint.tooltip_text = hint
	_hot_reload_hint.visible = not hint.is_empty()


func _button(text: String, semantic: int = ComponentThemeScript.ButtonSemantic.SECONDARY) -> PixelButton:
	var button := PixelButton.new()
	button.theme = theme
	button.text = text
	button.semantic = semantic
	return button


func _label(text: String, color: Color, font_size: int = ComponentThemeScript.FONT_BODY) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	return label


func _request_refresh() -> void:
	refresh_requested.emit(address())


func set_address(base_url: String) -> void:
	_address.text = base_url


## 当前地址栏文本（去空白），供场景判断本地/远程模式。
func address() -> String:
	return _address.text.strip_edges()


func set_status(message: String) -> void:
	_status.text = message
	_status.tooltip_text = message
	_status.visible = not message.is_empty()


func show_install_progress(version: String, stage: String, current: int, total: int) -> void:
	_progress.show()
	_progress.indeterminate = total <= 0
	_progress.max_value = maxi(1, total)
	_progress.value = current
	set_status("版本 %s · %s" % [version, StudioClient.progress_text(stage, current, total)])


func set_busy(busy: bool) -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if not busy:
		_progress.hide()
		_progress.indeterminate = false
	_address.editable = not busy
	_refresh.disabled = busy
	_local_sync.disabled = busy
	_import_package.disabled = busy
	_cancel.visible = busy
	for action in _row_actions:
		action.disabled = busy
	if busy and (focused in [_address, _refresh, _local_sync, _import_package] or focused in _row_actions):
		_cancel.grab_focus()
	elif not busy and focused == _cancel:
		_refresh.grab_focus()


func show_catalog(projects: Array) -> void:
	_clear_rows(_catalog)
	for item: Variant in projects:
		if not item is Dictionary:
			continue
		var project: Dictionary = item
		var project_id := str(project.get("id", ""))
		if project_id.is_empty():
			continue
		var project_name := str(project.get("name", project_id))
		var version: Variant = project.get("recommendedVersion")
		if version is String and not version.is_empty():
			var action := _add_row(_catalog, project_name, version, "下载战役")
			action.tooltip_text = "先安装战役基础文件，进入关卡时自动下载所需内容。"
			action.pressed.connect(func() -> void: install_requested.emit(project_id, version))
	if _catalog.get_child_count() == 0:
		_catalog.add_child(_label("没有可下载的版本", UIThemeScript.TEXT_DIM))


## 本地同步列表：行按钮直接游玩（原位读取，无安装步骤）。
func show_local(projects: Array, root := "") -> void:
	_clear_rows(_local)
	_local_panel.description = root
	for item: Variant in projects:
		if not item is Dictionary:
			continue
		var project: Dictionary = item
		var project_id := str(project.get("id", ""))
		var version: Variant = project.get("playVersion")
		if project_id.is_empty() or not version is String or version.is_empty():
			continue
		var project_name := str(project.get("name", project_id))
		var action := _add_row(_local, project_name, "实时" if version == "live" else version, "应用存档")
		action.pressed.connect(func() -> void: play_local_requested.emit(project_id, version))
		# 实时草稿与已发布内容可分别运行，共用同一项目的玩家进度。
		var published_version: Variant = project.get("recommendedVersion")
		if version == "live" and published_version is String and not published_version.is_empty():
			var published_action := _add_row(_local, project_name, published_version, "应用存档")
			published_action.pressed.connect(func() -> void: play_local_requested.emit(project_id, published_version))
	if _local.get_child_count() == 0:
		_local.add_child(_label("本地同步目录没有已发布的档案", UIThemeScript.TEXT_DIM))


func show_installed(projects: Array) -> void:
	_clear_rows(_installed)
	for project: Dictionary in projects:
		var server_id := String(project["server_id"])
		var project_id := String(project["project_id"])
		var versions: Variant = project.get("versions", {})
		if not versions is Dictionary:
			continue
		var version := StudioInstaller.active_campaign_version(versions, "")
		if version.is_empty():
			continue
		var action := _add_row(_installed, String(project.get("name", project_id)), version, "应用存档")
		action.pressed.connect(func() -> void: play_requested.emit(server_id, project_id, version))
	if _installed.get_child_count() == 0:
		_installed.add_child(_label("还没有安装项目", UIThemeScript.TEXT_DIM))


func _add_row(list: PixelVBox, project_name: String, version: String, button_text: String) -> PixelButton:
	var row := PixelHBox.new()
	var caption := _label("%s · 版本 %s" % [project_name, version], UIThemeScript.TEXT_MAIN)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(caption)
	var action := _button(button_text)
	action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	action.disabled = _refresh.disabled
	row.add_child(action)
	_row_actions.append(action)
	list.add_child(row)
	return action


func _clear_rows(list: PixelVBox) -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null and list.is_ancestor_of(focused):
		_back.grab_focus()
	for child in list.get_children():
		for nested in child.get_children():
			if nested is PixelButton:
				_row_actions.erase(nested)
		list.remove_child(child)
		child.queue_free()
