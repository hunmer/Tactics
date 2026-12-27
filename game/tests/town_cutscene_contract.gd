## town_cutscene_contract.gd — 地图剧场在小镇场景地图上的真实演出（M3 demo 验收）：
## 灰石关驿站地图（game-archive 工作区）→ loader → campaign_town 预览模式 → 播放
## 「议事厅前 · 求和之争」：旁白框、队长走到议员身旁且两人对面、气泡逐句推进、
## 驿站长异步走近、演出期间输入与闲逛冻结、结束后黑边收起镜头回到队长；
## 第二个剧场用 #n 引用同素材居民并 Esc 跳过到终态。
extends SceneTree

const Loader := preload("res://scripts/core/battlefield_loader.gd")
const ArchivePaths := preload("res://scripts/studio/archive_paths.gd")
const CaptionsOverlay := preload("res://scripts/battle/story_captions_overlay.gd")
const Cutscene := preload("res://scripts/story/cutscene_script.gd")
const GREYSTONE := "projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/maps/d4d35c80-4afa-4359-9e30-0d0f74e5cd88"

var _fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var root_dir := ArchivePaths.data_root().path_join(GREYSTONE)
	var document: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(root_dir.path_join("info.json"))).document
	document.merge(JSON.parse_string(FileAccess.get_file_as_string(root_dir.path_join("blocks.json"))), true)
	var loaded := Loader.load_battlefield_inline(document)
	if not loaded.ok:
		push_error("地图加载失败：%s" % loaded.error)
		quit(1)
		return
	var town = load("res://scripts/scenes/campaign_town.gd").new()
	town.chapter = loaded.chapter
	town.studio_preview = true
	town.cutscene_auto_advance = 0.0
	root.add_child(town)
	await process_frame
	await process_frame
	_check(town.cutscenes().size() == 2, "地图挂了两个剧场")
	await _check_emotes(town)
	await _check_council(town)
	await _check_refugees(town)
	_check(not await town.play_cutscene("missing"), "不存在的剧场返回 false")
	await _check_entry(town)
	await _check_cell_target(town)
	town.queue_free()
	await process_frame
	_check(await preload("res://tests/fixtures/sfx_cleanup.gd").release(self), "退出前释放地图音效")
	if _fails == 0:
		print("TOWN_CUTSCENE_CONTRACT_OK")
	quit(1 if _fails > 0 else 0)


func _check_emotes(town: Node) -> void:
	var overlay := CaptionsOverlay.new()
	overlay.staged = true
	town.add_child(overlay)
	overlay.play({}, {"lines": []})
	var line := {"handle": town.actor, "speaker": {}, "speaker_key": "hero",
		"text": "走吧。", "line": -1, "emotion": "neutral"}
	overlay.say(line)
	await process_frame
	var marker := overlay.get_node_or_null("SpeakerMarker") as Node2D
	var dots := overlay.find_child("Speaking", true, false) as Sprite2D
	_check(marker != null and marker.visible and dots != null, "普通台词显示头顶三点")
	if dots != null:
		_check(dots.get_rect().size == Vector2(64, 44) and dots.global_scale == Vector2.ONE, "发言气泡原尺寸")
		var first := dots.frame
		dots._process(1.0)
		_check(dots.frame == (first + 10) % 30, "三点每秒播放十帧")
		dots._process(2.0)
		_check(dots.frame == first, "三秒后循环")
	overlay._on_action("dialogue.advance", {})
	_check(not is_instance_valid(marker), "推进台词清除发言标记")
	line.handle = null
	for key in ["narrator", "absent"]:
		line.speaker_key = key
		overlay.say(line)
		_check(overlay.find_child("Speaking", true, false) == null, "旁白或缺席角色无发言标记")
		overlay.cancel_line()
	var kinds := ["alert", "question", "silence", "anger"]
	for kind in kinds:
		var sfx = root.get_node("Sfx")
		var cue := StringName("emote_" + kind)
		sfx._last_play_at.erase(cue)
		overlay.say({"handle": town.actor, "speaker": {"name": "测试"}, "speaker_key": "hero",
			"text": "…", "line": -1, "emotion": "neutral", "emote": kind})
		await process_frame
		var icon := overlay.get_node_or_null("SpeakerMarker") as Sprite2D
		_check(icon != null and icon.visible and icon.position.y < town.board.camera.unproject_position(
			town.actor.global_position + Vector3.UP * town.actor.get_head_y()).y, kind + " 显示在演员头顶")
		_check(sfx._last_play_at.has(cue), kind + " 表情出现时播放音效")
		sfx._last_play_at.erase(cue)
		if icon != null:
			var start := kinds.find(kind) * 54
			_check(icon.texture != null and icon.get_rect().size == Vector2(72, 72)
				and icon.frame == start, kind + " 从对应表情首帧开始")
			icon._age = 0.25
			icon._process(47.0 / 30.0)
			_check(icon.frame == start + 7, kind + " 入场后播放浮动序列")
			icon._process(0.0)
			_check(icon.frame == start + 7, kind + " 循环不重复入场")
		await process_frame
		_check(not sfx._last_play_at.has(cue), kind + " 表情持续显示不重复播放")
		overlay.cancel_line()
		_check(not is_instance_valid(icon), "中断台词立即清除表情")
	overlay.stop()
	await process_frame


func _check_council(town: Node) -> void:
	var hero: Dictionary = town.hero
	var envoy: Dictionary = _unit(town, "npc_noble")
	var keeper: Dictionary = _unit(town, "npc_innkeeper")
	var hero_start: Vector2i = hero.position
	var done := [false]
	town.cutscene_finished.connect(func(id: String) -> void: done[0] = id == "inn_council_rift", CONNECT_ONE_SHOT)
	town.play_cutscene("inn_council_rift")
	await process_frame
	_check(town.is_staging() and town._cinematic, "演出开始：锁输入并进入黑边")
	_check(not town.step(Vector2i.LEFT) and hero.position == hero_start, "演出期间方向键不能走动")
	var saw_box := false
	var saw_bubble := false
	var bubble_faced := false
	var deadline := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < deadline:
		if done[0]:
			break
		var box: Node = _box(town)
		if box != null:
			saw_box = true
			box._view.emit_action("dialogue.advance", {})
		var bubble: Node = town.get_node_or_null("CutsceneBubble")
		if bubble != null and bubble.displayed and bubble.speaker == town._unit_sprites[envoy.id]:
			saw_bubble = bubble.get_node_or_null("Speaking") != null
			var hero_sprite: UnitSprite3D = town.actor
			var envoy_sprite: UnitSprite3D = town._unit_sprites[envoy.id]
			bubble_faced = GridSystem.distance(hero.position, envoy.position) == 1 \
				and hero_sprite.get_facing_world().dot(envoy_sprite.global_position - hero_sprite.global_position) > 0.0 \
				and envoy_sprite.get_facing_world().dot(hero_sprite.global_position - envoy_sprite.global_position) > 0.0
		await process_frame
	_check(done[0], "剧场在限时内播完")
	_check(saw_box, "旁白行走对话框")
	_check(saw_bubble, "议员台词在其头顶气泡显示")
	_check(bubble_faced, "议员说话时队长已站到身旁且两人面对面")
	_check(GridSystem.distance(keeper.position, hero.position) == 1, "驿站长走到队长身旁")
	_check(town._homes[keeper.id] == keeper.position, "走动过的居民以终点为新的闲逛中心")
	_check(not town.is_staging() and not town._cinematic, "结束后解锁输入并收起黑边")
	_check(town._follow_actor and town._follow_target == null, "镜头回到跟随队长")
	_check(town.get_node_or_null("CutsceneBubble") == null or not town.get_node("CutsceneBubble").displayed, "气泡已收起")


func _check_refugees(town: Node) -> void:
	var aunt: Dictionary = _unit(town, "npc_refugee_aunt")
	var mother: Dictionary = _unit(town, "npc_refugee")
	var done := [false]
	town.cutscene_finished.connect(func(_id: String) -> void: done[0] = true, CONNECT_ONE_SHOT)
	town.play_cutscene("refugee_aunt_plea")
	await process_frame
	await process_frame
	var key := InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = true
	root.push_input(key)
	var deadline := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < deadline:
		if done[0]:
			break
		await process_frame
	_check(done[0], "Esc 跳过后剧场结束（预览不退出）")
	_check(GridSystem.distance(town.hero.position, aunt.position) == 1, "跳过后队长仍落到大娘身旁")
	_check(GridSystem.distance(mother.position, aunt.position) == 1, "抱孩子的妇人走到大娘身旁")
	_check(town.is_inside_tree(), "Esc 由剧场消费，不触发预览退出")


## 首次进入（on_enter）：只播 on_enter 剧场、播放前落盘已看标记、再次进入不重播；
## 预览模式无替身时不自动播放。
func _check_entry(town: Node) -> void:
	var session := FakeSession.new()
	root.add_child(session)
	var played: Array[String] = []
	var record := func(id: String) -> void: played.append(id)
	town.cutscene_finished.connect(record)
	await town.play_entry_cutscenes()
	_check(played.is_empty(), "预览模式不自动播放进入剧场")
	town.cutscene_auto_advance = 0.0
	town.play_entry_cutscenes(session)
	await process_frame
	var key: String = town.entry_cutscene_key()
	_check(key == "cutscene:fr_greystone_pass_inn", "已看标记键按地图 id：%s" % key)
	_check(session.seen.get(key, []) == ["inn_council_rift"], "播放前已落盘已看标记")
	var deadline := Time.get_ticks_msec() + 60000
	while town.is_staging() and Time.get_ticks_msec() < deadline:
		var box: Node = _box(town)
		if box != null:
			box._view.emit_action("dialogue.advance", {})
		await process_frame
	await process_frame
	_check(played == ["inn_council_rift"], "只播 on_enter 剧场：%s" % str(played))
	await town.play_entry_cutscenes(session)
	_check(played.size() == 1, "再次进入不重播")
	town.cutscene_finished.disconnect(record)
	session.queue_free()


## 格子目标：目标格被他人占用时改走最近的空邻格；走到自己脚下是空操作。
func _check_cell_target(town: Node) -> void:
	var guard: Dictionary = _unit(town, "npc_guard")
	var occupied: Array = [guard.position.x, guard.position.y]
	town.chapter.cutscenes.append(Cutscene.parse([{"id": "cell_target", "steps": [
		{"op": "move", "actor": "@leader", "to": occupied, "run": true},
		{"op": "move", "actor": "npc_guard", "to": occupied},
	]}]).cutscenes[0])
	await town.play_cutscene("cell_target")
	_check(GridSystem.distance(town.hero.position, guard.position) == 1, "目标格被占时走到其邻格：%s" % str(town.hero.position))
	_check(guard.position == Vector2i(occupied[0], occupied[1]), "走到自己脚下不移动")
	_check(town.grid.unit_at(town.hero.position.x, town.hero.position.y).get("id") == town.hero.id, "网格占位随走位更新")


class FakeSession:
	extends Node
	var seen := {}

	func story_seen_scenes(chapter_id: String) -> Array:
		return seen.get(chapter_id, [])

	func mark_story_scene_seen(chapter_id: String, scene_id: String) -> void:
		var list: Array = seen.get_or_add(chapter_id, [])
		if not list.has(scene_id):
			list.append(scene_id)


func _unit(town: Node, asset_id: String, nth := 0) -> Dictionary:
	var hits: Array = town.chapter.npcUnits.filter(func(unit: Dictionary) -> bool: return String(unit.get("assetId", "")) == asset_id)
	return hits[nth] if hits.size() > nth else {}


func _box(town: Node) -> Node:
	for child in town.get_children():
		if child.get_script() == CaptionsOverlay and is_instance_valid(child._view):
			return child
	return null


func _check(condition: bool, message: String) -> void:
	if not condition:
		_fails += 1
		push_error("[town_cutscene] " + message)
