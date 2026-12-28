## battle/battle_ui_hud.gd — 战场情报菜单与兼容侧栏
##
## 职责：
##   - 情报容器：标题行 + TabContainer + 底部提示行
##     —— Tab = 回合（阶段标签/阵营状态/结束回合）· 情报（悬停信息）· 托管（托管/偏好）
##     · 战场设置（沉浸演出开关）· 日志（接管 Panku native_logger，浮层不再挂页面左侧）
##   - 阵营状态行：按签名检测增量刷新（战斗/技能/物品/AI 改 HP 都会被下一帧捕捉）
##   - 悬停单位/地形情报文本（show_info_at 的内容主体）
##   - process_tick()：由 battle_ui._process 每帧驱动（状态刷新 + 挂起日志落盘）
##
## 设计：RefCounted 能力模块（battle_ui 拆分件）。不持有 battle.gd 引用；
## 宿主 BattleUI（CanvasLayer）经 setup() 注入为 _ui：控件挂载（_ui.add_child）、
## Panku 接入（_ui.get_node_or_null）与数据引用（_ui.grid / _ui.turn）都经宿主
## duck-typed 动态访问（与拆分前 battle_ui 访问 self 等价；refs 在 battle_ui.setup 后不变）。
## 本模块持有的控件实例（phase_label / end_turn_btn / info_label / immersive_toggle /
## turn_status_labels / host_tab）同时以别名变量暴露在 battle_ui 上 —— 契约测试
## 直戳 battle_ui.phase_label / _turn_status_labels 等，两者必须始终是同一实例。
##
## 公开 API（battle_ui 装配层调用）：
##   setup(ui)
##   build(end_turn_cb, toggle_hosting_cb, open_pref_cb, host_btn_cb, immersive_toggled_cb)
##   refresh_turn_status()
##   show_info_at(x, y)
##   process_tick()
class_name BattleUiHud
extends RefCounted

const BattleCommands = preload("res://ui/srpg/battle_commands.gd")
const CharacterNames := preload("res://scripts/story/character_names.gd")

const UIThemeScript = preload("res://scripts/ui/ui_theme.gd")
const BattleAdapter = preload("res://scripts/battle/srpg_battle_adapter.gd")
const Widgets = preload("res://scripts/battle/battle_ui_status_widgets.gd")
const Tokens = preload("res://ui/theme/component_theme.gd")
const Ui = preload("res://ui/srpg/srpg_ui.gd")
const IntelScene = preload("res://ui/layouts/battle_intel.tscn")
const SidebarScene = preload("res://ui/layouts/battle_sidebar.tscn")
const Bindings := preload("res://scripts/input_bindings.gd")

var _force_bars: Dictionary = {}
var _force_counters: Dictionary = {}
var _objective_label: Label

## 宿主 BattleUI（CanvasLayer；duck-typed 动态访问 add_child/get_node_or_null/grid/turn）
var _ui = null

# ---- 本模块持有的控件（battle_ui 侧别名的本体） ----
var sidebar: Control = null
var _intel_menu: VBoxContainer
var _intel_panel: Control
var _intel_tabs: TabContainer
var _direct_history := false
var modal_close_button: SrpgButton = null
var _forecast_summary: Label
## 【托管】Tab 内容盒（battle_ui.set_exit_callback 按需往里追加「退出战斗」按钮）
var host_tab: VBoxContainer = null
var phase_label: Label = null
var end_turn_btn: Button = null
var info_label: Label = null
var immersive_toggle: CheckButton = null
## 阵营 → 状态行 Label（battle_ui._turn_status_labels 别名指向同一 Dictionary 实例）
var turn_status_labels: Dictionary = {}
var _turn_status_signature := ""
# ---- 【日志】Tab ----
var log_label: RichTextLabel = null
var _pending_log_bbcode := ""
var _log_update_pending := false
## PankuModuleNativeLogger 实例（duck-typed；Panku 不在时保持 null）
var _logger_module = null
# ---- 【记录】Tab（玩家行动记录与回退；数据由 battle.gd 推送） ----
var history_list: VBoxContainer = null

# ---- 配色常量（统一取自 ui_theme.gd，与 battle_ui 原侧栏样式一致） ----
const TEXT_MAIN := UIThemeScript.TEXT_MAIN
const TEXT_DIM := UIThemeScript.TEXT_DIM
const ACCENT := UIThemeScript.ACCENT
# 阵营 → 显示名 / 颜色（与 unit_sprite.gd 保持一致；状态行配色用）
const FACTION_NAME := {
	player = "我方",
	enemy = "敌方",
	ally = "友军",
	other = "中立",
}
const FACTION_COLOR := {
	player = Color(0.376, 0.647, 0.980),
	enemy = Color(0.973, 0.443, 0.443),
	ally = Color(0.290, 0.867, 0.502),
	other = Color(0.984, 0.749, 0.141),
}


func setup(p_ui) -> void:
	_ui = p_ui


## host_btn_cb / immersive_toggled_cb 由 battle_ui 在 build 时传入当前回调
## （battle.gd 的 set_host_btn_callback / battle_ui 自身的沉浸开关处理）。
func build(end_turn_cb: Callable, toggle_hosting_cb: Callable, open_pref_cb: Callable,
		host_btn_cb: Callable, immersive_toggled_cb: Callable) -> void:
	sidebar = (IntelScene if _ui.srpg_ui else SidebarScene).instantiate()
	sidebar.theme = Tokens.create()
	var settings := sidebar.get_node("%BattleSettingsCard")
	settings.srpg_ui = _ui.srpg_ui
	immersive_toggle = settings.get_node("%ImmersivePresentationToggle")
	immersive_toggle.button_pressed = Settings.battle_immersive_presentation
	if immersive_toggled_cb.is_valid():
		immersive_toggle.toggled.connect(immersive_toggled_cb)
	if _ui.srpg_ui:
		sidebar.hide()
		modal_close_button = sidebar.get_node("%BattleIntelClose")
		modal_close_button.pressed.connect(back_from_intel)
		_intel_menu = sidebar.get_node("%IntelMenu")
		_intel_panel = sidebar.get_node("%BattleIntelPanel")
		_intel_tabs = sidebar.get_node("%InfoTabs")
		for button: Button in _intel_menu.get_children():
			BattleCommands.add_action_background(button)
			if button.name == &"Back":
				button.pressed.connect(back_from_intel)
			else:
				button.pressed.connect(show_intel_page.bind(button.get_index()))
		_forecast_summary = sidebar.get_node("%BattleIntelForecast")
	_ui.add_child(sidebar)
	var shortcut: Label = sidebar.get_node("%ControlsHint")
	Bindings.watch(shortcut, func():
		shortcut.text = "%s/%s 旋转 · %s 复位 · %s 视角 · %s 返回 · %s 情报" % [
			Bindings.label("rotate_left"), Bindings.label("rotate_right"), Bindings.label("reset_camera"),
			Bindings.label("projection"), Bindings.label("cancel"), Bindings.label("intel")])
	phase_label = sidebar.get_node("%BattleHudPhase")
	_objective_label = sidebar.get_node("%BattleHudObjective")
	_add_turn_status_rows(phase_label.get_parent())
	end_turn_btn = sidebar.get_node("%EndTurn")
	if end_turn_cb.is_valid():
		end_turn_btn.pressed.connect(end_turn_cb)
	info_label = sidebar.get_node("%BattleInfoText")
	host_tab = sidebar.get_node("%托管Tab")
	var host_btn := sidebar.get_node("%HostButton") as Button
	host_btn.text = ""
	if toggle_hosting_cb.is_valid():
		host_btn.pressed.connect(toggle_hosting_cb)
	if host_btn_cb.is_valid():
		host_btn_cb.call(host_btn)
	sidebar.get_node("%Preferences").pressed.connect(func() -> void:
		if open_pref_cb.is_valid():
			if _ui.srpg_ui:
				_ui.set_sidebar_visible(false)
			open_pref_cb.call()
	)
	sidebar.get_node("%ClearLog").pressed.connect(_clear_log)
	log_label = sidebar.get_node("%LogLabel")
	history_list = sidebar.get_node("%ActionHistoryList")
	_attach_panku_logger()


func show_intel_menu(index := 0) -> void:
	_direct_history = false
	_intel_panel.hide()
	_intel_menu.show()
	_intel_menu.get_child(index).grab_focus()


func show_intel_page(index: int, direct_history := false) -> void:
	_direct_history = direct_history
	_intel_menu.hide()
	_intel_tabs.current_tab = index
	sidebar.get_node("%IntelTitle").text = _intel_tabs.get_tab_title(index)
	_intel_panel.show()
	modal_close_button.grab_focus()


func back_from_intel() -> void:
	if _intel_panel.visible and not _direct_history:
		show_intel_menu(_intel_tabs.current_tab)
	else:
		_ui.set_sidebar_visible(false)


func _label(text: String, caption := false, color := TEXT_MAIN) -> Label:
	if not _ui.srpg_ui:
		return Widgets.label(text, caption, color)
	var variation := Tokens.SRPG_TEXT
	if color == ACCENT:
		variation = Tokens.SRPG_GOLD
	elif caption or color == TEXT_DIM:
		variation = Tokens.SRPG_CAPTION
	var label := Ui.label(text, variation, true)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _card(parent: VBoxContainer, title: String, node_name: String) -> VBoxContainer:
	if not _ui.srpg_ui:
		return Widgets.card(parent, title, node_name)
	var card := Ui.info_card(Color(UIThemeScript.SRPG_PARCHMENT, 0.18))
	card.name = node_name
	parent.add_child(card)
	var body := Ui.vbox()
	card.add_child(body)
	body.add_child(Ui.label(title, Tokens.SRPG_GOLD, true))
	return body


func _button(text: String, callback: Callable, primary := false) -> Button:
	if not _ui.srpg_ui:
		return Widgets.button(text, callback, primary)
	var button := Ui.button(text, "", Tokens.SRPG_PLAQUE_BUTTON if primary else Tokens.SRPG_PLAQUE_SECONDARY)
	button.hover_sfx_enabled = false
	button.click_sfx_enabled = false
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if callback.is_valid():
		button.pressed.connect(callback)
	return button


## 【记录】Tab 重渲染：battle.gd 在行动记录变化时推送 labels。
## 点第 i 条 → _ui.on_rewind_action.call(i)（battle.gd 恢复到该行动之前）。
func refresh_action_history(labels: Array, remaining := -1) -> void:
	if history_list == null:
		return
	for c in history_list.get_children():
		# 立即摘除再延迟释放：同帧 get_children 必须只看到新节点（回退后马上数按钮的契约/测试依赖）。
		history_list.remove_child(c)
		c.queue_free()
	if remaining >= 0:
		history_list.add_child(_label("悔棋次数已用尽" if remaining == 0 else "本关剩余悔棋次数  %d" % remaining, true, TEXT_DIM))
	if labels.is_empty():
		history_list.add_child(_label("暂无已结算行动。", true, TEXT_DIM))
		return
	for i in labels.size():
		var idx := i
		var target := "战斗开始" if i == 0 else "第 %d 次行动后 · %s" % [i, labels[i - 1]]
		var row := _button("回到 " + target,
			func():
				if _ui.on_rewind_action.is_valid():
					_ui.on_rewind_action.call(idx))
		row.name = "RewindLatest" if i == labels.size() - 1 else "RewindPoint%d" % i
		row.disabled = remaining == 0
		history_list.add_child(row)
	if remaining != 0:
		history_list.add_child(_label("选择时间点预览战场，确认回溯后清除后续记录。", true, TEXT_DIM))


func set_forecast_summary(forecast: Dictionary) -> void:
	if _forecast_summary == null:
		return
	_forecast_summary.visible = not forecast.is_empty()
	if forecast.is_empty():
		_forecast_summary.text = ""
		return
	var attacker: Dictionary = forecast.get("attacker", {})
	var defender: Dictionary = forecast.get("defender", {})
	var lines := PackedStringArray(["交锋预测 · %s → %s" % [CharacterNames.display(str(attacker.get("name", ""))), CharacterNames.display(str(defender.get("name", "")))]])
	if forecast.get("kind") == "combat":
		lines.append("攻方预计伤害 %d · 命中 %d%% · 必杀 %d%%" % [int(attacker.get("damage", 0)), int(attacker.get("hit", 0)), int(attacker.get("crit", 0))])
		var triangle: Dictionary = forecast.get("triangle", {})
		var hit := int(triangle.get(&"hit", 0))
		var damage := int(triangle.get(&"damage", 0))
		if hit != 0 or damage != 0:
			lines.append("武器克制 · 命中 %+d%% / 伤害 %+d" % [hit, damage])
		var followup := int(forecast.get("pincer_damage", 0))
		if followup > 0:
			lines.append("夹击追击伤害 %d" % followup)
	for key: String in ["advantage_text", "counter_text"]:
		var note := str(forecast.get(key, ""))
		if not note.is_empty():
			lines.append(note)
	_forecast_summary.text = "\n".join(lines)


## battle_ui._process 每帧驱动：状态刷新 + 挂起日志落盘（顺序与拆分前一致）。
func process_tick() -> void:
	# 战斗、技能、物品和AI都可能改HP/行动状态；以签名检测统一刷新，避免遗漏调用链。
	refresh_turn_status()
	# 日志镜像：拖选期间挂起，选区清除后再落盘（同 side_panel.gd）。
	if _log_update_pending and not _log_selection_active():
		if is_instance_valid(log_label):
			log_label.text = _pending_log_bbcode
		_log_update_pending = false


## 阵营状态行（挂侧栏【回合】Tab）：按阵营存在性建「我方/敌方」两行 Label。
## turn 未注入（headless 契约测试直接 build）时不建行，refresh_turn_status 自然跳过。
func _add_turn_status_rows(parent: VBoxContainer) -> void:
	if _ui.turn == null:
		return
	for faction: StringName in [&"player", &"enemy", &"ally", &"other"]:
		var slot := _card(parent, String(FACTION_NAME[faction]), "Force_" + String(faction))
		var counter := _label("", true, TEXT_DIM)
		slot.add_child(counter)
		_force_counters[faction] = counter
		var bar: ProgressBar
		if _ui.srpg_ui:
			var gauge := Ui.vbox(Tokens.SPACE_XS)
			slot.add_child(gauge)
			gauge.add_child(_label("阵营生命", true))
			var skin := Tokens.SRPG_ENEMY_GAUGE if faction == &"enemy" else Tokens.SRPG_ALLY_GAUGE
			bar = Ui.progress(0.0, 0.0, skin)
			bar.name = "ForceHp_" + String(faction)
			gauge.add_child(bar)
		else:
			bar = Widgets.bar(slot, "ForceHp_" + String(faction), "HP", 0, 0)
		_force_bars[faction] = bar
		var label := _label("", true)
		label.name = "PlayerStatus" if faction == &"player" else "EnemyStatus" if faction == &"enemy" else String(faction) + "Status"
		slot.add_child(label)
		turn_status_labels[faction] = label
	refresh_turn_status()


## 顶部精简状态：阵营、存活角色、行动状态与实时HP；死亡角色不再占行。
func refresh_turn_status() -> void:
	if _ui.turn == null or turn_status_labels.is_empty():
		return
	_refresh_objective()
	var signature := "%d:%s" % [_ui.turn.turn_number, String(_ui.turn.phase)]
	for u: Dictionary in _ui.turn.units:
		signature += "|%s:%s:%s:%d:%d:%s:%s" % [
			String(u.get(&"id", &"")), CharacterNames.display(String(u.get(&"name", ""))),
			String(u.get(&"faction", &"")), int(u.get(&"hp", 0)),
			EquipmentData.capacity_hp(u),
			str(bool(u.get(&"hasActed", false))), str(bool(u.get(&"isDead", false)))
		]
	if signature == _turn_status_signature:
		return
	_turn_status_signature = signature
	for faction: StringName in turn_status_labels:
		var parts := PackedStringArray()
		var total := 0
		var alive := 0
		var hp := 0
		var max_hp := 0
		for u: Dictionary in _ui.turn.units:
			if StringName(u.get(&"faction", &"")) != faction:
				continue
			total += 1
			if bool(u.get(&"isDead", false)):
				continue
			alive += 1
			hp += int(u.get(&"hp", 0))
			var cap_hp := EquipmentData.capacity_hp(u)
			max_hp += cap_hp
			parts.append("%s %s HP%d/%d" % [
				CharacterNames.display(String(u.get(&"name", ""))), "已行动" if bool(u.get(&"hasActed", false)) else "未行动",
				int(u.get(&"hp", 0)), cap_hp
			])
		var label: Label = turn_status_labels[faction]
		label.text = "%s｜%s" % [FACTION_NAME[faction], "；".join(parts)]
		label.visible = not parts.is_empty()
		var counter: Label = _force_counters[faction]
		counter.text = "存活 %d/%d · HP %d/%d" % [alive, total, hp, max_hp]
		var bar: ProgressBar = _force_bars[faction]
		bar.max_value = maxi(max_hp, 1)
		bar.value = hp
		bar.get_parent().get_child(0).text = "阵营生命"
		# 保留阵营全灭后的计数；未出现的阵营不占侧栏。
		counter.get_parent().get_parent().get_parent().visible = total > 0


## 目标只取真实 chapter 胜利条件；不引入画廊中的解救任务等占位机制。
func _refresh_objective() -> void:
	if _objective_label == null:
		return
	var objective := "目标 · " + BattleAdapter.objective_text(
		_ui.chapter.get("victory", {}), _ui.turn.turn_number, _ui.chapter.get("defeat", {})
	)
	var warning := String(_ui.map_markers.get("warning", ""))
	_objective_label.text = objective if warning.is_empty() else objective + "\n" + warning


## 悬停单位/地形情报文本（写入【情报】Tab 的 info_label）。
func show_info_at(x: int, y: int) -> void:
	var u = _ui.grid.unit_at(x, y)
	if u.is_empty():
		var t = _ui.grid.tile_at(x, y)
		if not t.is_empty():
			info_label.text = "(%d,%d) %s\n防御+%d 回避+%d" % [x, y, String(t.type), t.def_bonus, t.avoid_bonus]
		else:
			info_label.text = "(%d,%d)" % [x, y]
	else:
		var s: Dictionary = u.stats
		var lines := PackedStringArray()
		lines.append("%s [%s] Lv%d" % [CharacterNames.display(u.name), ProfessionData.profession_name(u.classId), u.level])
		lines.append("HP %d/%d  MP %d/%d" % [u.hp, s.hp, int(u.get(&"mp", 0)), int(s.get(&"mp", 0))])
		lines.append("力%d 速%d 防%d 魔防%d 射程%s" % [
			s.get(&"str", 0) + s.get(&"mag", 0), s.spd, s.def, s.res,
			str(ProfessionData.unit_attack_range(u)),
		])
		# 技能列表（含冷却）
		var skill_parts: Array = []
		var cd: Dictionary = u.get(&"skillCooldowns", {})
		for sid in u.get(&"skills", []):
			var sn := SkillData.skill_name(sid)
			var c: int = int(cd.get(sid, 0))
			if c > 0:
				skill_parts.append("%s(冷却%d)" % [sn, c])
			else:
				skill_parts.append(sn)
		if not skill_parts.is_empty():
			lines.append("技能: " + ", ".join(skill_parts))
		# 背包（含 uses）
		var item_parts: Array = []
		for ie in u.get(&"items", []):
			var iname := ItemData.item_name(ie.get(&"id", &""))
			item_parts.append("%s×%d" % [iname, int(ie.get(&"uses", 0))])
		if not item_parts.is_empty():
			lines.append("背包: " + ", ".join(item_parts))
		# buff 状态
		var buff_parts: Array = []
		for b in u.get(&"buffs", []):
			buff_parts.append("%s%+d(%d回合)" % [String(b.get(&"stat", &"")), int(b.get(&"value", 0)), int(b.get(&"turns", 0))])
		if not buff_parts.is_empty():
			lines.append("状态: " + ", ".join(buff_parts))
		info_label.text = "\n".join(lines)


## 接管 Panku native_logger（照搬 side_panel.gd._attach_panku）：
## 把原生屏幕浮层切成 NeverShow（B2 从 Game.tscn 进来没人关它，会挂在页面左侧），
## 并镜像 logger_view 的完整 bbcode 到【日志】Tab。B1 下世界 side_panel 可能已接管过，
## 再切一次幂等；content_updated 多消费者并存，各自维护自己的文本。
func _attach_panku_logger() -> void:
	var panku = _ui.get_node_or_null("/root/Panku")
	if panku == null:
		if is_instance_valid(log_label):
			log_label.text = "（Panku 未加载，无日志源）"
		return
	var module_manager = panku.get("module_manager")
	if module_manager == null or not module_manager.has_method("get_module"):
		return
	if not module_manager.has_module("native_logger"):
		return
	_logger_module = module_manager.get_module("native_logger")
	# 1) 屏幕浮层关闭（仅本会话；不写回 panku 持久化配置）
	_logger_module.set_overlay_display_mode(
		PankuModuleNativeLogger.ScreenOverlayDisplayMode.NeverShow
	)
	# 2) 镜像 logger_view 的完整 bbcode（自带去重 / 条数上限 / 时间戳着色）
	var logger_ui: Node = _logger_module.logger_ui
	logger_ui.content_updated.connect(_on_log_content_updated)


func _log_selection_active() -> bool:
	if not is_instance_valid(log_label):
		return false
	return not log_label.get_selected_text().is_empty() \
		or (log_label.has_focus() and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))


func _on_log_content_updated(bbcode: String) -> void:
	if _log_selection_active():
		_pending_log_bbcode = bbcode
		_log_update_pending = true
		return
	if is_instance_valid(log_label):
		log_label.text = bbcode


func _clear_log() -> void:
	if not is_instance_valid(log_label):
		return
	log_label.deselect()
	if _logger_module != null and is_instance_valid(_logger_module):
		# content_updated 会回传空文本并同步本面板
		_logger_module.logger_ui.clear_all()
	else:
		log_label.text = ""
