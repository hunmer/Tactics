## tests/settings_contract.gd — Settings 持久化契约 + Bgm 常驻与暂停契约。
## 覆盖发布清单第 18 项「声音和设置」的可自动化部分：
##   1) user://settings.cfg 缺省/损坏 → 默认值不崩溃；
##   2) 文件级与 API 级宽容（音量 clamp 0-100、非数字音量、非法/非字符串难度回 normal）；
##   3) save → 新实例 _load 往返（难度×2/沉浸演出/全屏/音量×3）；
##   4) set_volume 后 AudioServer Music/Effects/System 三总线 volume_db 实际变化（0 音量静音）；
##   5) reset_defaults 回默认并落盘；
##   6) Bgm 唯一常驻 autoload + 淡出播放器初始静默 +
##      yield_to_world 暂停 / world_audio 退出恢复 / 双世界嵌套不提前恢复（不依赖默认曲目存在）。
## 隔离：PATH 是 const 无法重定向，本契约先按字节备份真实 user://settings.cfg，
## 删除后进入测试域，结束前原样恢复（原本不存在则保持不存在），测试值绝不落留用户设置。
## headless 运行：
##   godot --headless --path . --script res://tests/settings_contract.gd
extends SceneTree

const SETTINGS_SCRIPT_PATH := "res://scripts/settings.gd"
const SETTINGS_PATH := "user://settings.cfg"
const VOLUME_KEYS := ["music_volume", "effects_volume", "system_volume"]
const VOLUME_BUSES := {"music_volume": &"Music", "effects_volume": &"Effects", "system_volume": &"System"}

var failures := 0
var _settings_script: Script
var _backup_exists := false
var _backup_bytes := PackedByteArray()


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("  ok: %s" % message)
	else:
		failures += 1
		printerr("  FAIL: %s" % message)


func _new_settings() -> Node:
	# 运行期 load：--script 自定义主循环编译期早于 autoload 登记，避免编译期耦合。
	if _settings_script == null:
		_settings_script = load(SETTINGS_SCRIPT_PATH)
	var instance: Node = _settings_script.new()
	return instance


func _remove_settings_file() -> void:
	if FileAccess.file_exists(SETTINGS_PATH):
		DirAccess.remove_absolute(SETTINGS_PATH)


func _run() -> void:
	_expect(ProjectSettings.get_setting("display/window/size/mode") == DisplayServer.WINDOW_MODE_MAXIMIZED,
		"游戏默认以最大化窗口启动")
	_backup_user_settings()
	_test_startup_bus_application()
	_test_defaults_on_missing_file()
	_test_corrupted_file()
	_test_file_value_tolerance()
	_test_roundtrip()
	_test_api_tolerance()
	_test_reset_defaults()
	await _test_adapter_and_settings_view()
	_test_set_volume_bus_application()
	await _test_bgm_autoload()
	_restore_user_settings()
	_finish()


# ---------------------------------------------------------------------------
# user://settings.cfg 备份 / 恢复（字节级）
# ---------------------------------------------------------------------------

func _backup_user_settings() -> void:
	print("settings_contract: 备份真实 user://settings.cfg")
	_backup_exists = FileAccess.file_exists(SETTINGS_PATH)
	if _backup_exists:
		_backup_bytes = FileAccess.get_file_as_bytes(SETTINGS_PATH)
		DirAccess.remove_absolute(SETTINGS_PATH)
	_expect(not FileAccess.file_exists(SETTINGS_PATH), "备份后 settings.cfg 已移除（测试域隔离）")


func _restore_user_settings() -> void:
	print("settings_contract: 恢复真实 user://settings.cfg")
	if FileAccess.file_exists(SETTINGS_PATH):
		DirAccess.remove_absolute(SETTINGS_PATH)
	if _backup_exists:
		var file := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
		file.store_buffer(_backup_bytes)
		file.close()
		_expect(FileAccess.get_file_as_bytes(SETTINGS_PATH) == _backup_bytes,
			"恢复后 settings.cfg 与备份字节一致")
	else:
		_expect(not FileAccess.file_exists(SETTINGS_PATH),
			"原本无 settings.cfg → 保持不存在")


# ---------------------------------------------------------------------------
# 启动即应用：autoload _ready 加载后总线 dB 与 get_volume 一致（只读，须最先跑）
# ---------------------------------------------------------------------------

func _test_startup_bus_application() -> void:
	print("settings_contract: 启动即应用总线音量")
	var settings := root.get_node_or_null("/root/Settings")
	_expect(settings != null, "Settings autoload 已注册")
	if settings == null:
		return
	for key in VOLUME_KEYS:
		var bus_index: int = AudioServer.get_bus_index(VOLUME_BUSES[key])
		if bus_index < 0:
			_expect(false, "总线存在: %s" % String(VOLUME_BUSES[key]))
			continue
		var expected_db: float = linear_to_db(maxf(0.001, settings.call("get_volume", key) / 100.0))
		_expect(is_equal_approx(AudioServer.get_bus_volume_db(bus_index), expected_db),
			"autoload 启动即应用总线音量: %s" % key)


# ---------------------------------------------------------------------------
# 缺省文件 → 默认值
# ---------------------------------------------------------------------------

func _test_defaults_on_missing_file() -> void:
	print("settings_contract: 缺省文件 → 默认值")
	_remove_settings_file()
	var fresh := _new_settings()
	fresh.call("_load")
	_expect(fresh.get("enemy_ai_difficulty") == "normal", "缺省敌方难度 normal")
	_expect(fresh.get("host_ai_difficulty") == "normal", "缺省托管难度 normal")
	_expect(fresh.get("battle_immersive_presentation") == true, "缺省沉浸演出开启")
	_expect(fresh.get("battle_anim_speed") == 1, "缺省演出速度 1×")
	_expect(fresh.get("skip_enemy_anim") == false, "缺省跳过敌方演出关闭")
	_expect(fresh.get("fullscreen") == false, "缺省窗口模式")
	var window := Window.new()
	window.mode = Window.MODE_MAXIMIZED
	fresh.call("_apply_startup_display", window)
	_expect(window.mode == Window.MODE_MAXIMIZED, "加载默认设置后保留最大化窗口")
	window.free()
	_expect(fresh.get("tile_edge_blend") == true, "缺省方块融边开启")
	for key in VOLUME_KEYS:
		_expect(fresh.call("get_volume", key) == 100, "缺省音量 100: %s" % key)
	fresh.free()


# ---------------------------------------------------------------------------
# 损坏文件 → 默认值不崩溃
# ---------------------------------------------------------------------------

func _test_corrupted_file() -> void:
	print("settings_contract: 损坏文件 → 默认值不崩溃")
	var file := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	file.store_string("[broken")
	file.close()
	var fresh := _new_settings()
	fresh.call("_load")
	_expect(fresh.get("enemy_ai_difficulty") == "normal", "损坏文件敌方难度回 normal")
	_expect(fresh.get("host_ai_difficulty") == "normal", "损坏文件托管难度回 normal")
	_expect(fresh.get("battle_immersive_presentation") == true, "损坏文件沉浸演出开启")
	_expect(fresh.get("battle_anim_speed") == 1, "损坏文件演出速度回 1×")
	_expect(fresh.get("skip_enemy_anim") == false, "损坏文件跳过敌方演出回关闭")
	_expect(fresh.get("fullscreen") == false, "损坏文件窗口模式")
	for key in VOLUME_KEYS:
		_expect(fresh.call("get_volume", key) == 100, "损坏文件音量回 100: %s" % key)
	fresh.free()


# ---------------------------------------------------------------------------
# 文件值宽容：clamp / 非数字 / 非法难度
# ---------------------------------------------------------------------------

func _test_file_value_tolerance() -> void:
	print("settings_contract: 文件值宽容（clamp/非数字/非法难度）")
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music_volume", -5)
	cfg.set_value("audio", "effects_volume", 250)
	cfg.set_value("audio", "system_volume", "loud")
	cfg.set_value("battle", "enemy_ai_difficulty", "impossible")
	cfg.set_value("battle", "host_ai_difficulty", 7)
	cfg.set_value("battle", "immersive_presentation", true)
	cfg.set_value("battle", "battle_anim_speed", 3)
	cfg.set_value("battle", "skip_enemy_anim", "true")
	cfg.set_value("battle", "battle_shake_flash", "false")
	cfg.set_value("display", "fullscreen", true)
	cfg.set_value("display", "tile_edge_blend", "false")
	cfg.save(SETTINGS_PATH)
	var fresh := _new_settings()
	fresh.call("_load")
	_expect(fresh.call("get_volume", "music_volume") == 0, "负数音量钳到 0")
	_expect(fresh.call("get_volume", "effects_volume") == 100, "超 100 音量钳到 100")
	_expect(fresh.call("get_volume", "system_volume") == 100, "非数字音量回默认 100")
	_expect(fresh.get("enemy_ai_difficulty") == "normal", "非法难度字符串回 normal")
	_expect(fresh.get("host_ai_difficulty") == "normal", "非字符串难度回 normal")
	_expect(fresh.get("battle_immersive_presentation") == true, "沉浸演出 bool 保持")
	_expect(fresh.get("battle_anim_speed") == 1, "非法倍速 3 回 1×")
	_expect(fresh.get("skip_enemy_anim") == false, "非 bool 跳过敌方演出回 false")
	_expect(fresh.battle_shake_flash, "非布尔震动与闪光配置回退为开启")
	_expect(fresh.get("fullscreen") == true, "fullscreen bool 保持")
	_expect(fresh.get("tile_edge_blend") == true, "非布尔融边配置回退为开启")
	fresh.free()
	var cfg_bad_types := ConfigFile.new()
	cfg_bad_types.set_value("battle", "battle_anim_speed", "4")
	cfg_bad_types.set_value("battle", "skip_enemy_anim", 1)
	cfg_bad_types.save(SETTINGS_PATH)
	var fresh_types := _new_settings()
	fresh_types.call("_load")
	_expect(fresh_types.get("battle_anim_speed") == 1, "字符串倍速拒绝回 1×")
	_expect(fresh_types.get("skip_enemy_anim") == false, "数字 1 不作 bool 回 false")
	fresh_types.free()
	var cfg_valid_battle := ConfigFile.new()
	cfg_valid_battle.set_value("battle", "battle_anim_speed", 4)
	cfg_valid_battle.set_value("battle", "skip_enemy_anim", true)
	cfg_valid_battle.save(SETTINGS_PATH)
	var fresh_valid := _new_settings()
	fresh_valid.call("_load")
	_expect(fresh_valid.get("battle_anim_speed") == 4 and fresh_valid.get("skip_enemy_anim") == true,
		"文件内合法倍速 4 与跳过 true 正常加载")
	fresh_valid.free()
	# 浮点音量截断为整数
	var cfg_float := ConfigFile.new()
	cfg_float.set_value("audio", "music_volume", 55.7)
	cfg_float.save(SETTINGS_PATH)
	var fresh_float := _new_settings()
	fresh_float.call("_load")
	_expect(fresh_float.call("get_volume", "music_volume") == 55, "浮点音量截断为 55")
	fresh_float.free()


# ---------------------------------------------------------------------------
# save → 新实例 _load 往返
# ---------------------------------------------------------------------------

func _test_roundtrip() -> void:
	print("settings_contract: save → 新实例加载往返")
	_remove_settings_file()
	var writer := _new_settings()
	writer.set("enemy_ai_difficulty", "hard")
	writer.set("host_ai_difficulty", "novice")
	writer.set("battle_immersive_presentation", false)
	writer.set("fullscreen", true)
	writer.call("set_battle_anim_speed", 4)
	writer.call("set_skip_enemy_anim", true)
	writer.call("set_volume", "music_volume", 37)
	writer.call("set_volume", "effects_volume", 0)
	writer.call("set_volume", "system_volume", 100)
	_expect(writer.rebind("accept", KEY_U).is_empty(), "改键成功")
	_expect(not writer.rebind("down", KEY_U).is_empty(), "不能抢占其他动作的快捷键")
	writer.call("save")
	var cfg := ConfigFile.new()
	_expect(cfg.load(SETTINGS_PATH) == OK, "save 生成可解析 settings.cfg")
	_expect(cfg.get_value("battle", "enemy_ai_difficulty") == "hard", "文件内敌方难度 hard")
	_expect(cfg.get_value("battle", "host_ai_difficulty") == "novice", "文件内托管难度 novice")
	_expect(cfg.get_value("battle", "immersive_presentation") == false, "文件内沉浸演出 false")
	_expect(cfg.get_value("battle", "battle_anim_speed") == 4, "文件内倍速 4")
	_expect(cfg.get_value("battle", "skip_enemy_anim") == true, "文件内跳过敌方演出 true")
	_expect(cfg.get_value("audio", "music_volume") == 37, "文件内 music_volume 37")
	_expect(cfg.get_value("audio", "effects_volume") == 0, "文件内 effects_volume 0")
	_expect(cfg.get_value("display", "fullscreen") == true, "文件内 fullscreen true")
	var loader := _new_settings()
	loader.call("_load")
	_expect(loader.get("enemy_ai_difficulty") == "hard", "往返敌方难度 hard")
	_expect(loader.get("host_ai_difficulty") == "novice", "往返托管难度 novice")
	_expect(loader.key_bindings == {"accept": KEY_U}, "重新加载保留键位，冲突改键不落盘")
	_expect(loader.get("battle_immersive_presentation") == false, "往返沉浸演出 false")
	_expect(loader.get("battle_anim_speed") == 4, "新实例往返倍速 4")
	_expect(loader.get("skip_enemy_anim") == true, "新实例往返跳过敌方演出 true")
	_expect(loader.get("fullscreen") == true, "往返全屏 true")
	_expect(loader.call("get_volume", "music_volume") == 37, "往返 music_volume 37")
	_expect(loader.call("get_volume", "effects_volume") == 0, "往返 effects_volume 0")
	_expect(loader.call("get_volume", "system_volume") == 100, "往返 system_volume 100")
	writer.free()
	loader.free()


# ---------------------------------------------------------------------------
# API 宽容：非法难度 / 未知键 / 超界音量
# ---------------------------------------------------------------------------

func _test_api_tolerance() -> void:
	print("settings_contract: API 宽容（非法难度/未知键/超界音量）")
	_remove_settings_file()
	var instance := _new_settings()
	instance.set("enemy_ai_difficulty", "hard")
	instance.call("set_ai_difficulty", "enemy", "impossible")
	_expect(instance.get("enemy_ai_difficulty") == "hard", "非法难度被忽略不落盘")
	instance.call("set_ai_difficulty", "enemy", "novice")
	_expect(instance.get("enemy_ai_difficulty") == "novice", "合法难度更新")
	instance.call("set_ai_difficulty", "cat", "hard")
	_expect(instance.get("enemy_ai_difficulty") == "novice"
		and instance.get("host_ai_difficulty") == "normal", "未知 kind 忽略")
	instance.call("set_volume", "music_volume", -20)
	_expect(instance.call("get_volume", "music_volume") == 0, "set_volume 负数钳 0")
	instance.call("set_volume", "effects_volume", 250)
	_expect(instance.call("get_volume", "effects_volume") == 100, "set_volume 超 100 钳 100")
	var system_before: int = instance.call("get_volume", "system_volume")
	instance.call("set_volume", "unknown_volume_key", 42)
	_expect(instance.call("get_volume", "system_volume") == system_before, "未知音量键忽略")
	instance.call("set_battle_anim_speed", 3)
	_expect(instance.get("battle_anim_speed") == 1, "set_battle_anim_speed 非法 3 忽略")
	instance.call("set_battle_anim_speed", 2)
	instance.call("set_battle_anim_speed", 0)
	_expect(instance.get("battle_anim_speed") == 2, "合法倍速 2 更新后非法 0 忽略")
	instance.call("set_skip_enemy_anim", true)
	_expect(instance.get("skip_enemy_anim") == true, "set_skip_enemy_anim(true) 更新")
	var cfg := ConfigFile.new()
	_expect(cfg.load(SETTINGS_PATH) == OK, "API 修改已持久化")
	_expect(cfg.get_value("audio", "music_volume", -1) == 0, "钳制后的音量已落盘")
	_expect(cfg.get_value("battle", "battle_anim_speed", -1) == 2 and cfg.get_value("battle", "skip_enemy_anim", false) == true,
		"setter 合法变更已落盘")
	instance.free()


# ---------------------------------------------------------------------------
# reset_defaults
# ---------------------------------------------------------------------------

func _test_reset_defaults() -> void:
	print("settings_contract: reset_defaults")
	var instance := _new_settings()
	instance.set("enemy_ai_difficulty", "hard")
	instance.set("host_ai_difficulty", "novice")
	instance.set("battle_immersive_presentation", false)
	instance.set("battle_anim_speed", 4)
	instance.set("skip_enemy_anim", true)
	instance.battle_shake_flash = false
	instance.set("fullscreen", true)
	instance.set("tile_edge_blend", false)
	instance.call("set_volume", "music_volume", 12)
	instance.call("reset_defaults")
	_expect(instance.get("enemy_ai_difficulty") == "normal", "重置敌方难度")
	_expect(instance.get("host_ai_difficulty") == "normal", "重置托管难度")
	_expect(instance.get("battle_immersive_presentation") == true, "重置沉浸演出")
	_expect(instance.get("battle_anim_speed") == 1 and instance.get("skip_enemy_anim") == false, "重置倍速 1× 与跳过关闭")
	_expect(instance.get("fullscreen") == false, "重置窗口模式")
	_expect(instance.tile_edge_blend, "重置开启方块融边")
	for key in VOLUME_KEYS:
		_expect(instance.call("get_volume", key) == 100, "重置音量 100: %s" % key)
	var loader := _new_settings()
	loader.call("_load")
	_expect(loader.get("enemy_ai_difficulty") == "normal", "重置落盘后难度 normal")
	_expect(loader.get("battle_anim_speed") == 1 and loader.get("skip_enemy_anim") == false, "重置落盘后倍速与跳过默认")
	_expect(instance.battle_shake_flash and loader.battle_shake_flash, "恢复默认后开启震动与闪光并保存")
	_expect(loader.call("get_volume", "music_volume") == 100, "重置落盘后音量 100")
	instance.free()
	loader.free()


# ---------------------------------------------------------------------------
# 适配器模型 / apply_setting / 真实设置视图控件信号
# ---------------------------------------------------------------------------

func _model_entry(model: Dictionary, id: String) -> Dictionary:
	for item: Variant in model.get("settings", []):
		if item is Dictionary and String(item.get("id", "")) == id:
			return item
	return {}


func _test_adapter_and_settings_view() -> void:
	print("settings_contract: adapter 模型/apply_setting 与真实设置视图交互")
	_remove_settings_file()
	var adapter: Script = load("res://scripts/campaign/srpg_campaign_adapter.gd")
	var settings := _new_settings()
	settings.call("_load")

	var model: Dictionary = adapter.call("settings_model", settings)
	var speed_entry := _model_entry(model, "battle_anim_speed")
	_expect(speed_entry.get("kind") == "option" and speed_entry.get("tab") == "game" and speed_entry.get("value") == 1,
		"settings_model 演出速度 game 页 option 默认 1")
	var speed_ids: Array = []
	for opt: Variant in speed_entry.get("options", []):
		speed_ids.append((opt as Dictionary).get("id"))
	_expect(speed_ids == [1, 2, 4], "演出速度 options id 为整型 1/2/4")
	var skip_entry := _model_entry(model, "skip_enemy_anim")
	_expect(skip_entry.get("kind") == "bool" and skip_entry.get("tab") == "game" and skip_entry.get("value") == false,
		"settings_model 跳过敌方演出 game 页 bool 默认关闭")

	var res: Dictionary = adapter.call("apply_setting", settings, "battle_anim_speed", 4)
	_expect(bool(res.get("ok")) and settings.get("battle_anim_speed") == 4, "apply_setting 演出速度 4 生效")
	for bad_speed: Variant in [3, 0, "2", true, 2.0]:
		res = adapter.call("apply_setting", settings, "battle_anim_speed", bad_speed)
		_expect(not bool(res.get("ok")) and settings.get("battle_anim_speed") == 4,
			"非法演出速度 %s 拒绝且不改值" % str(bad_speed))
	res = adapter.call("apply_setting", settings, "skip_enemy_anim", true)
	_expect(bool(res.get("ok")) and settings.get("skip_enemy_anim") == true, "apply_setting 跳过敌方演出 true 生效")
	for bad_bool: Variant in ["true", 1, null]:
		res = adapter.call("apply_setting", settings, "skip_enemy_anim", bad_bool)
		_expect(not bool(res.get("ok")) and settings.get("skip_enemy_anim") == true,
			"非 bool 跳过参数 %s 拒绝" % str(bad_bool))
	res = adapter.call("apply_setting", settings, "enemy_ai_difficulty", "hard")
	_expect(bool(res.get("ok")) and settings.get("enemy_ai_difficulty") == "hard", "AI 难度 option 仍正常设置")
	res = adapter.call("apply_setting", settings, "enemy_ai_difficulty", 4)
	_expect(not bool(res.get("ok")) and settings.get("enemy_ai_difficulty") == "hard", "AI 难度拒绝数字 4")

	var empty_model: Dictionary = adapter.call("settings_model", null)
	_expect(not bool(empty_model.get("can_change")) and _model_entry(empty_model, "battle_anim_speed").get("value") == 1
		and _model_entry(empty_model, "skip_enemy_anim").get("value") == false, "空 settings 模型回默认且 can_change=false")
	var empty_uikit: Dictionary = adapter.call("uikit_model", null)
	_expect(not bool(empty_uikit.get("can_change")), "空 settings uikit_model 安全")
	res = adapter.call("apply_setting", null, "battle_anim_speed", 2)
	_expect(not bool(res.get("ok")), "空 settings apply_setting 返回 ok=false")

	settings.call("set_battle_anim_speed", 2)
	var uikit: Dictionary = adapter.call("uikit_model", settings)
	var uk_speed := _model_entry(uikit, "battle_anim_speed")
	_expect(uk_speed.get("value") == 2 and typeof(((uk_speed.get("options", []) as Array)[0] as Dictionary).get("id")) == TYPE_INT,
		"uikit_model 演出速度 id/value 同为整型")

	var view_script: Script = load("res://ui/srpg/views/srpg_settings_view.gd")
	var view: Control = view_script.new()
	root.add_child(view)
	view.connect("action_requested", func(action: String, payload: Dictionary) -> void:
		if action == "settings.change":
			adapter.call("apply_setting", settings, String(payload.get("setting_id", "")), payload.get("value"))
			view.set_model(adapter.call("settings_model", settings))
	)
	settings.call("set_skip_enemy_anim", false)
	view.set_model(adapter.call("settings_model", settings))
	(view.find_child("SettingsTab_game", true, false) as Button).pressed.emit()
	var speed_next := view.find_child("Setting_battle_anim_speed_next", true, false) as Button
	_expect(speed_next != null, "游戏页签存在 Setting_battle_anim_speed_next")
	if speed_next != null:
		speed_next.pressed.emit()
		await process_frame
		_expect(settings.get("battle_anim_speed") == 4, "点击演出速度 next 从 2 切到 4")
		speed_next = view.find_child("Setting_battle_anim_speed_next", true, false) as Button
		speed_next.pressed.emit()
		await process_frame
		_expect(settings.get("battle_anim_speed") == 1, "演出速度 next 循环回绕到 1")
	var skip_next := view.find_child("Setting_skip_enemy_anim_next", true, false) as Button
	_expect(skip_next != null, "游戏页签存在 Setting_skip_enemy_anim_next")
	if skip_next != null:
		skip_next.pressed.emit()
		await process_frame
		_expect(settings.get("skip_enemy_anim") == true, "点击跳过敌方演出切换为 true")
	var shake_next := view.find_child("Setting_battle_shake_flash_next", true, false) as Button
	_expect(shake_next != null and settings.battle_shake_flash, "游戏页震动与闪光默认开启")
	if shake_next != null:
		shake_next.pressed.emit()
		await process_frame
	(view.find_child("SettingsTab_general", true, false) as Button).pressed.emit()
	(view.find_child("Setting_text_speed_next", true, false) as Button).pressed.emit()
	await process_frame
	(view.find_child("Setting_dialogue_auto_next", true, false) as Button).pressed.emit()
	await process_frame
	var blend_next := view.find_child("Setting_tile_edge_blend_next", true, false) as Button
	_expect(blend_next != null and settings.tile_edge_blend, "通用页方块融边默认开启")
	if blend_next != null:
		blend_next.pressed.emit()
		await process_frame
	var reread := _new_settings()
	reread.call("_load")
	_expect(reread.text_speed == 80 and reread.dialogue_auto, "文字速度和自动播放跨启动保留")
	_expect(not adapter.call("apply_setting", settings, "text_speed", 13).ok and settings.text_speed == 80,
		"不接受未声明的打字速度")
	_expect(not settings.tile_edge_blend and not reread.tile_edge_blend, "切换方块融边后新实例读回一致")
	_expect(not settings.battle_shake_flash and not reread.battle_shake_flash, "游戏页关闭命中震动与闪光后新实例读回一致")
	_expect(reread.get("battle_anim_speed") == 1 and reread.get("skip_enemy_anim") == true,
		"view 修改落盘后新实例读回一致")
	var live := root.get_node("Settings")
	var original: bool = live.tile_edge_blend
	var card := preload("res://scenes/BattleSettings.tscn").instantiate()
	var toggle := card.get_node("%TileEdgeBlendToggle") as CheckButton
	var shake_toggle := card.get_node("%BattleShakeFlashToggle") as CheckButton
	var original_shake: bool = live.battle_shake_flash
	root.add_child(card)
	_expect(shake_toggle.button_pressed == original_shake, "战场读取命中震动与闪光偏好")
	shake_toggle.button_pressed = not original_shake
	reread.call("_load")
	_expect(live.battle_shake_flash != original_shake and reread.battle_shake_flash != original_shake,
		"战场震动与闪光开关即时更新并保存")
	live.battle_shake_flash = original_shake
	_expect(shake_toggle.button_pressed == original_shake, "外部震动与闪光变动同步至战场开关")
	_expect(toggle.text == "方块融边" and toggle.button_pressed == original, "战场设置读取同一偏好")
	toggle.button_pressed = not original
	reread.call("_load")
	_expect(live.tile_edge_blend != original and reread.tile_edge_blend != original, "战场开关即时更新并保存")
	live.tile_edge_blend = original
	_expect(toggle.button_pressed == original, "外部设置变动同步至战场开关")
	card.free()
	reread.free()
	view.queue_free()
	await process_frame
	settings.free()


# ---------------------------------------------------------------------------
# set_volume → AudioServer 三总线 volume_db / mute
# ---------------------------------------------------------------------------

func _test_set_volume_bus_application() -> void:
	print("settings_contract: set_volume → AudioServer 总线应用")
	var settings := root.get_node_or_null("/root/Settings")
	if settings == null:
		_expect(false, "Settings autoload 已注册")
		return
	for key in VOLUME_KEYS:
		var bus_index: int = AudioServer.get_bus_index(VOLUME_BUSES[key])
		if bus_index < 0:
			_expect(false, "总线存在: %s" % String(VOLUME_BUSES[key]))
			continue
		var current: int = settings.call("get_volume", key)
		var target: int = 37 if current != 37 else 63
		var before_db: float = AudioServer.get_bus_volume_db(bus_index)
		settings.call("set_volume", key, target)
		var after_db: float = AudioServer.get_bus_volume_db(bus_index)
		_expect(not is_equal_approx(after_db, before_db),
			"set_volume 后总线 dB 实际变化: %s" % key)
		var expected_db: float = linear_to_db(maxf(0.001, target / 100.0))
		_expect(is_equal_approx(after_db, expected_db),
			"总线 dB = linear_to_db(volume/100): %s" % key)
		_expect(not AudioServer.is_bus_mute(bus_index), "音量 > 0 不静音: %s" % key)
	# 零音量 → 静音 + 线性钳 0.001
	for key in VOLUME_KEYS:
		var bus_index: int = AudioServer.get_bus_index(VOLUME_BUSES[key])
		if bus_index < 0:
			continue
		settings.call("set_volume", key, 0)
		_expect(AudioServer.is_bus_mute(bus_index), "音量 0 静音: %s" % key)
		_expect(is_equal_approx(AudioServer.get_bus_volume_db(bus_index), linear_to_db(0.001)),
			"音量 0 线性钳 0.001: %s" % key)
	# 收尾恢复非零，避免静音残留（进程即将退出，仅保持整洁）
	for key in VOLUME_KEYS:
		settings.call("set_volume", key, 100)


# ---------------------------------------------------------------------------
# Bgm 唯一常驻入口 + yield_to_world 暂停/恢复
# ---------------------------------------------------------------------------

func _test_bgm_autoload() -> void:
	print("settings_contract: Bgm 常驻入口与暂停恢复")
	# 1) 声明层：project.godot 把 game_bgm.gd 注册为常驻 autoload
	var project_text := FileAccess.get_file_as_string("res://project.godot")
	_expect(project_text.contains('Bgm="*res://scripts/audio/game_bgm.gd"'),
		"project.godot 声明 Bgm=game_bgm.gd 常驻 autoload")
	_expect(project_text.contains('Settings="*res://scripts/settings.gd"'),
		"project.godot 声明 Settings=settings.gd autoload")
	# 2) 运行层：Bgm 存在、挂 Music 总线、常进程
	var bgm := root.get_node_or_null("/root/Bgm") as AudioStreamPlayer
	_expect(bgm != null, "Bgm autoload 已注册为常驻 AudioStreamPlayer")
	if bgm == null:
		return
	_expect(bgm.get("bus") == &"Music", "Bgm 挂 Music 总线")
	_expect(bgm.get("process_mode") == Node.PROCESS_MODE_ALWAYS, "Bgm 常进程（暂停菜单下持续）")
	# 3) 唯一性：root 直属子节点（autoload 层）中挂 Music 总线的播放器只有 Bgm
	var music_players: Array = []
	for child in root.get_children():
		if child is AudioStreamPlayer and child.get("bus") == &"Music":
			music_players.append(child)
	_expect(music_players.size() == 1 and music_players[0] == bgm,
		"Music 总线根播放器唯一")
	var tail := bgm.get_node_or_null("FadingOut") as AudioStreamPlayer
	_expect(tail != null and not tail.playing and tail.stream == null, "淡出播放器初始静默")
	var silent_headless := DisplayServer.get_name() == "headless" and AudioServer.get_driver_name() == "Dummy"
	if silent_headless and not OS.has_feature("movie"):
		_expect(not bgm.has_stream_playback(), "无声 headless 启动不创建 BGM 播放实例")
	elif bgm.stream != null:
		_expect(bgm.playing, "有输出或录制时自动播放默认曲目")
	# 4) yield_to_world 暂停 / world_audio 退出恢复（不依赖默认曲目存在）
	if bgm.stream == null:
		bgm.stream = AudioStreamGenerator.new()
	if not bgm.playing:
		bgm.play()
	_expect(bgm.playing, "暂停测试前 BGM 正在播放")
	if not bgm.playing:
		return
	_expect(bgm.get("_active_worlds") == 0, "初始无挂起世界")
	var world := Node.new()
	root.add_child(world)
	bgm.call("yield_to_world", world)
	_expect(bgm.get("stream_paused") == true, "yield_to_world 后 BGM 暂停")
	_expect(bgm.get("_active_worlds") == 1, "挂起世界计数 1")
	world.free()
	_expect(bgm.get("stream_paused") == false, "world_audio 退出后 BGM 恢复")
	_expect(bgm.get("_active_worlds") == 0, "挂起世界计数归零")
	# 5) 双世界嵌套：第一个退出仍暂停，最后一个退出才恢复
	var world_a := Node.new()
	var world_b := Node.new()
	root.add_child(world_a)
	root.add_child(world_b)
	bgm.call("yield_to_world", world_a)
	bgm.call("yield_to_world", world_b)
	_expect(bgm.get("stream_paused") == true, "双世界挂起暂停")
	world_a.free()
	_expect(bgm.get("stream_paused") == true, "剩余世界时保持暂停（不提前恢复）")
	world_b.free()
	_expect(bgm.get("stream_paused") == false, "最后一个世界退出后恢复")
	_expect(bgm.get("_active_worlds") == 0, "挂起世界计数归零（嵌套）")
	# 视图交互还会触发全局按钮和保存音效。停止后等混音线程放开播放实例。
	for player in root.get_node("Sfx").get_children():
		if player is AudioStreamPlayer:
			player.stop()
	var playback: WeakRef = weakref(bgm.get_stream_playback())
	bgm.stop()
	var deadline := Time.get_ticks_msec() + 1000
	while playback.get_ref() != null and Time.get_ticks_msec() < deadline:
		await process_frame
	_expect(playback.get_ref() == null, "停止后释放 BGM 播放实例")


func _finish() -> void:
	if failures == 0:
		print("settings_contract: ALL PASS")
	else:
		printerr("settings_contract: %d FAILURES" % failures)
	quit(1 if failures > 0 else 0)
