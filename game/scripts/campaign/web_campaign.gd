## 仅由 Web 样章构建注册。启动包在音频等常驻节点初始化前挂载。
extends Node

const SAMPLE := "res://web_data/sample.json"
const Riding = preload("res://scripts/characters/riding_frames.gd")
var _packs: Dictionary
var _battle_packs: Dictionary
var _mounted := {}
var _busy := false
var _browser: JavaScriptObject
var quality := preload("res://scripts/campaign/web_quality.gd").new()


func _enter_tree() -> void:
	_browser = JavaScriptBridge.get_interface("window")
	add_child(quality)
	if ProjectSettings.load_resource_pack("/base.zip", false):
		_packs = JSON.parse_string(FileAccess.get_file_as_string("res://web_data/packs.json"))


func open_sample(session: Node) -> Dictionary:
	if not FileAccess.file_exists(SAMPLE):
		return {"ok": false, "error": "样章资源未加载，请刷新网页重试。"}
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAMPLE))
	_battle_packs = source.battle_packs
	return session.open_installed_campaign(StudioInstaller.new(), source)


func _needs_wardrobe() -> bool:
	for unit: Dictionary in CampaignSession.get_profile().get("roster", []):
		var mount := str(unit.get("mountId", ""))
		if mount.is_empty():
			if not Riding.uses_default_horse(unit):
				continue
			mount = "pegasus" if unit.classId == &"pegasusKnight" else "horse"
		var look := String(FreeCharacterSheet.look_for_unit(unit))
		var actor := look.get_slice("@", 0)
		var suit := "job_" + look.get_slice("@", 1) if look.contains("@") else actor
		for layer: String in [mount, actor + "_head", suit + "_outfit"]:
			if not FileAccess.file_exists("res://archive_content/characters/riding/%s.webp" % layer):
				return true
	return false


func ensure_content(level_id: String, kind: String, screen: Node) -> String:
	if kind == "roster":
		return ""
	if _busy:
		return "正在下载资源，请稍后再试。"
	var keys := []
	var chapter := level_id
	if kind == "battle":
		if not _battle_packs.has(level_id):
			return "找不到此章节的战场资源。"
		chapter = str(_battle_packs[level_id]).trim_prefix("battle_")
	if kind in ["opening", "battle"] and not chapter.is_empty():
		# 共享分包列出所有使用章节，直接读档与连续游玩遵循同一份依赖。
		for group: String in _packs:
			if group.begins_with("cast_") and chapter in group.split("_"):
				keys.append(group)
		if keys.is_empty():
			return "找不到章节 %s 的剧情资源。" % chapter
	if kind == "opening":
		if _packs.has(level_id):
			keys.append(level_id)
	elif kind == "wardrobe":
		keys.append("wardrobe")
	elif kind == "battle":
		keys.append_array(["battle_common", _battle_packs[level_id], "wardrobe"])
	for key: String in keys:
		if _mounted.has(key):
			continue
		if key == "wardrobe" and kind == "battle" and not _needs_wardrobe():
			continue
		if not _packs.has(key):
			return "资源清单不完整，请刷新网页。"
		_busy = true
		screen.show_loading("正在加载资源…", true)
		var failure := await _download(key)
		_browser.webStage("", 0)
		screen.hide_loading()
		_busy = false
		if not failure.is_empty():
			push_warning("WebSample %s: %s" % [key, failure])
			return "资源加载失败，请检查网络后重试。\n%s" % failure
		_mounted[key] = true
	return ""


func _download(key: String) -> String:
	var pack: Dictionary = _packs[key]
	var path := "/%s.zip" % key
	var label: String = {
		"battle_common": "正在下载共用战场资源",
		"battle_ch01": "正在下载第一章战场",
		"battle_ch02": "正在下载第二章战场",
		"wardrobe": "正在下载骑乘与换装素材",
	}.get(key, "正在下载剧情")
	if key.begins_with("cast_"):
		label = "正在下载共用角色与配乐" if key.count("_") > 1 else "正在下载本章角色与配乐"
	var transfer = _browser.loadSamplePack(pack.file, path, pack.bytes, pack.sha256, label)
	if transfer == null:
		return "网页加载器不可用，请刷新页面。"
	while not transfer.done:
		await get_tree().process_frame
	if not str(transfer.error).is_empty():
		return str(transfer.error)
	if not ProjectSettings.load_resource_pack(path, false):
		return "无法挂载 " + path
	return ""


func stage(label: String, fraction: float) -> void:
	_browser.webStage(label, fraction)
	await get_tree().process_frame


## 单线程导出按帧让出主线程。只处理当前出战单位，资源由动作和武器缓存去重。
func prepare_attack(battle: Node) -> void:
	var camera: Camera3D = battle.board.camera
	var body: Sprite3D
	var start := Time.get_ticks_msec()
	for sprite: UnitSprite3D in battle._unit_sprites.values():
		if not is_instance_valid(sprite) or sprite.portrait == null:
			continue
		sprite.prepare_attack_visual()
		if body == null and camera.is_position_in_frustum(sprite.portrait.global_position):
			body = sprite.portrait
		if Time.get_ticks_msec() - start >= 8:
			await get_tree().process_frame
			if not is_instance_valid(battle) or not battle.is_inside_tree():
				return
			start = Time.get_ticks_msec()
	var stage_view: ImmersiveStage = battle._immersive_stage
	stage_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	stage_view.prepare_backdrop()
	battle.battle_ui.immersive_presentation_changed.connect(stage_view.prepare_backdrop.unbind(1))
	if is_instance_valid(body):
		await battle.action_anim.hit_feedback.prepare_flash(body)


func finish() -> void:
	_browser.webStage("", 0)
