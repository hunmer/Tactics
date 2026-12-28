## tests/level_up_presentation_contract.gd — 场内升级薄演出（弹窗）契约
## 运行：godot --headless --path . --script res://tests/level_up_presentation_contract.gd
## 覆盖：静态文本组装（九属性/多级/零成长）、自然超时收尾、键盘与左键跳过、
##       幂等 finished、空 levels 不展示、options.skip 只发音效、cancel 与重入不串场。
extends SceneTree

const PresentationScript = preload("res://scripts/battle/level_up_presentation.gd")
const PixelVBoxScript = preload("res://ui/components/pixel_v_box.gd")
const PixelScrollScript = preload("res://ui/components/pixel_scroll.gd")

var failures: Array[String] = []


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _initialize() -> void:
	call_deferred("_run")


func _label(presentation: Node, node_name: String) -> Label:
	return presentation.find_child(node_name, true, false) as Label


func _flush_frames() -> void:
	await process_frame
	await process_frame


func _unit() -> Dictionary:
	return {&"id": &"p1", &"name": "艾琳", &"faction": &"player", &"level": 2}


func _one_level() -> Array:
	return [{&"level": 2, &"gains": {&"str": {&"from": 4, &"to": 5}, &"luk": {&"from": 3, &"to": 4}}}]


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var presentation := PresentationScript.new()
	_expect(presentation != null, "LevelUpPresentation 可实例化")
	if presentation == null:
		_finish(presentation)
		return
	root.add_child(presentation)
	await _flush_frames()
	_expect(not presentation.is_playing(), "初始无活动演出")

	presentation.show_phase(true, 1)
	_expect(_label(presentation, "PhaseBanner").text.match("第 1 轮*我方回合开始"), "我方横幅")
	presentation.show_phase(false, 2)
	await _flush_frames()
	_expect(presentation._phase_label.text.match("第 2 轮*敌方回合开始"), "敌方横幅")
	var reward_sounds: Array[StringName] = []
	var record_sound := func(cue: StringName): reward_sounds.append(cue)
	presentation.sound_requested.connect(record_sound)
	presentation.play_coin_drop(func(): return Vector2(80, 90), 18)
	presentation.show_rewards({"name":"罗兰", "level":2, "exp":5}, {"amount":10, "levels":[{}]}, 18, {&"armorRing":1, &"hpPotion":2})
	await create_timer(0.15).timeout
	var coin := presentation.get_node_or_null("CoinDrop") as Sprite2D
	_expect(coin != null and coin.texture == PresentationScript.COIN_DROP and coin.frame > 0
		and coin.position == Vector2(80, 90) and coin.offset == Vector2(-80, -78), "先在阵亡格播放金币掉落")
	await create_timer(0.5).timeout
	presentation.sound_requested.disconnect(record_sound)
	_expect(reward_sounds == [&"battle_coin_reward", &"ui_exp_gain", &"ui_exp_gain"], "战斗金币掉落与计数合播一次，跨级前后分别播放经验音效")
	var items := _label(presentation, "ItemRewards")
	_expect(items.text.contains("装备 · 守护之戒") and items.text.contains("道具 · 生命药剂 ×2"), "掉落显示类型与数量")
	var strip := _label(presentation, "CombatRewards")
	_expect(strip != null and strip.text.contains("经验 +10") and _label(strip, "GoldReward").text == "金币 +18" and strip.text.contains("5 / 110"), "跨级经验和金币合并展示")
	await create_timer(0.85).timeout
	var sides := coin.find_children("*", "Sprite2D", false, false)
	_expect(coin.texture == PresentationScript.COIN_COLLECT and coin.frame < PresentationScript.GATHER_FRAMES
		and sides.size() == 4 and sides[0].is_visible_in_tree() and sides[0].position.x > -50.5,
		"收集开始时地面金币仍可见并向中心移动")
	var count := _label(coin, "CoinAmount")
	_expect(count.visible and count.text == "×0", "金币收集从零开始")
	await create_timer(0.8).timeout
	_expect(not is_instance_valid(strip), "奖励条自动收起")
	_expect(is_instance_valid(coin) and coin.texture == PresentationScript.COIN_COLLECT
		and coin.offset == Vector2(-60, -102) and coin.find_children("*", "Sprite2D", false, false).is_empty()
		and count.visible, "汇聚完成后继续显示计数")
	var midway := count.text.trim_prefix("×").to_int()
	_expect(midway > 0 and midway < 18, "计数音播放时金额逐步增长")
	await create_timer(0.8).timeout
	_expect(count.visible and count.text == "×18", "收尾音响起后显示实际掉落金额")
	await create_timer(0.65).timeout
	_expect(not is_instance_valid(coin), "收集完成清理金币")
	_test_statics()
	await _test_natural(presentation)
	await _test_key_skip(presentation)
	await _test_mouse_skip(presentation)
	var speakers: Array[Dictionary] = []
	presentation.voice_requested.connect(func(unit: Dictionary): speakers.append(unit))
	await _test_empty_levels(presentation)
	_expect(speakers.is_empty(), "未升级不播放语音")
	await _test_zero_gains(presentation)
	speakers.clear()
	await _test_multi_level(presentation)
	_expect(speakers == [_unit()], "连升只请求一次本人语音")
	speakers.clear()
	await _test_option_skip(presentation)
	_expect(speakers.is_empty(), "托管跳过弹窗时不播放语音")
	await _test_cancel(presentation)
	await _test_reentrancy(presentation)

	_finish(presentation)


## 静态纯函数：文本组装不依赖节点/场景。
func _test_statics() -> void:
	_expect(PresentationScript.stat_label(&"str") == "力"
		and PresentationScript.stat_label(&"res") == "魔防"
		and PresentationScript.stat_label(&"luk") == "运"
		and PresentationScript.stat_label(&"hp") == "HP"
		and PresentationScript.stat_label(&"mp") == "MP", "九属性中文短名映射正确")
	_expect(PresentationScript.stat_label(&"crit") == "crit", "未知属性键原样显示")
	_expect(PresentationScript.level_range_text([]) == "", "空 levels 无跨度文本")
	_expect(PresentationScript.level_range_text(_one_level()) == "Lv.1 → Lv.2", "单级跨度 Lv.1 → Lv.2")
	_expect(PresentationScript.level_range_text([
		{&"level": 2, &"gains": {}}, {&"level": 3, &"gains": {}}]) == "Lv.1 → Lv.3", "多级连升跨度合成")
	_expect(PresentationScript.level_range_text([
		{&"level": 4, &"gains": {}}, {&"level": 5, &"gains": {}}]) == "Lv.3 → Lv.5",
		"非 Lv.1 起始的两级连升跨度从 first-1 起算（实际 %s）" % PresentationScript.level_range_text([
			{&"level": 4, &"gains": {}}, {&"level": 5, &"gains": {}}]))
	_expect(PresentationScript.level_range_text([
		{&"level": 20, &"gains": {}}]) == "Lv.19 → Lv.20", "封顶单级跨度 Lv.19 → Lv.20")
	var lines := PresentationScript.gain_lines(_one_level())
	_expect(lines == ["力 4 → 5", "运 3 → 4"], "单级成长行按九键序 from → to（实际 %s）" % ", ".join(lines))
	_expect(PresentationScript.gain_lines([{&"level": 2, &"gains": {}}]) == ["没有属性成长"], "零成长条目显示占位行")
	var multi := PresentationScript.gain_lines([
		{&"level": 2, &"gains": {&"hp": {&"from": 18, &"to": 19}}},
		{&"level": 3, &"gains": {&"spd": {&"from": 5, &"to": 6}}},])
	_expect(multi == ["▶ Lv.2", "HP 18 → 19", "▶ Lv.3", "速 5 → 6"], "多级分段带 Lv 段头（实际 %s）" % ", ".join(multi))
	var unknown := PresentationScript.gain_lines([
		{&"level": 2, &"gains": {&"str": {&"from": 4, &"to": 5}, &"crit": {&"from": 0, &"to": 1}}}],)
	_expect(unknown == ["力 4 → 5", "crit 0 → 1"], "未知键按插入序追加在九键之后")


func _test_natural(presentation: PresentationScript) -> void:
	var sounds: Array[StringName] = []
	var finished: Array[bool] = []
	presentation.sound_requested.connect(func(cue: StringName): sounds.append(cue))
	presentation.finished.connect(func(skipped: bool): finished.append(skipped))
	presentation.play(_unit(), _one_level())
	_expect(presentation.is_playing(), "播放中进入活动态")
	await _flush_frames()
	var panel := presentation.find_child("LevelUpPanel", true, false) as Control
	var rect := panel.get_global_rect()
	var badge := presentation.find_child("LevelUpBadge", true, false) as Control
	var art := badge.get_node("Accent") as TextureRect
	_expect(art.is_visible_in_tree() and art.texture.resource_path.ends_with("/level_up_b1.png")
		and art.get_node("Level").text == "2", "升级显示 B1 和新等级")
	_expect(art.get_global_rect().end.y <= rect.position.y - 32 and art.scale.x == art.scale.y,
		"升级徽章等比显示且避开姓名牌")
	_expect(rect.position.y > presentation.size.y * 0.5 and rect.end.y >= presentation.size.y - 28
		and rect.size.x >= presentation.size.x * 0.85, "升级对话横框应贴近底部，留出战场中央")
	var portrait := presentation.find_child("LevelPortrait", true, false) as TextureRect
	_expect(portrait.texture != null and portrait.is_visible_in_tree(), "升级时显示角色立绘")
	_expect(presentation.find_child("LevelUpVBox", true, false) is PixelVBoxScript, "纵向布局使用 PixelVBox 组件")
	var scroll = presentation.find_child("GainsScroll", true, false)
	_expect(scroll is PixelScrollScript, "成长行容器使用 PixelScroll 组件")
	if scroll is PixelScrollScript:
		_expect(scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED
			and scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO,
			"PixelScroll 横向禁用纵向自动（禁横向滚动规范）")
	var card := presentation.find_child("GrowthCard", true, false) as Control
	_expect(card.get_global_rect().end.y <= rect.position.y - 32 and card.get_global_rect().end.x < presentation.size.x * 0.45,
		"左上成长卡不遮挡战场中心与底部姓名牌")
	var left := card.get_node("%StatsLeft")
	var right := card.get_node("%StatsRight")
	_expect(left.get_child_count() == 5 and right.get_child_count() == 4, "九属性分两列")
	_expect(left.get_node("str/Cells/Value").text == "5" and left.get_node("str/Cells/Delta").text == "+1 ↑"
		and right.get_node("luk/Cells/Delta").text == "+1 ↑", "显示新数值和增量")
	_expect(scroll.get_v_scroll_bar().max_value <= scroll.size.y, "九属性无需滚动")
	_expect(_label(presentation, "LevelTitle").text == "艾琳", "标题使用单位名")
	_expect(_label(presentation, "LevelRange").text == "Lv.1 → Lv.2", "跨度行 Lv.1 → Lv.2")
	await create_timer(PresentationScript.AUTO_CLOSE_DURATION + 0.5).timeout
	_expect(finished == [false], "超时自然收尾恰好一次且 skipped=false（实际 %s）" % str(finished))
	_expect(not presentation.is_playing(), "自然收尾后无活动演出")
	_expect(not presentation.find_child("LevelUpDialogue", true, false).visible, "收尾后隐藏弹窗")
	for connection in presentation.sound_requested.get_connections():
		presentation.sound_requested.disconnect(connection.callable)
	for connection in presentation.finished.get_connections():
		presentation.finished.disconnect(connection.callable)
	await _flush_frames()


func _test_key_skip(presentation: PresentationScript) -> void:
	var finished: Array[bool] = []
	presentation.finished.connect(func(skipped: bool): finished.append(skipped))
	presentation.play(_unit(), _one_level())
	var event := InputEventKey.new()
	event.keycode = KEY_SPACE
	event.pressed = true
	presentation._input(event)
	_expect(finished == [true], "Space 跳过收尾一次且 skipped=true")
	_expect(not presentation.is_playing(), "键盘跳过后无活动演出")
	presentation.skip()
	await create_timer(0.30).timeout
	_expect(finished.size() == 1, "重复 skip 不重复收尾（实际 %d 次）" % finished.size())
	for connection in presentation.finished.get_connections():
		presentation.finished.disconnect(connection.callable)
	await _flush_frames()


func _test_mouse_skip(presentation: PresentationScript) -> void:
	var finished: Array[bool] = []
	presentation.finished.connect(func(skipped: bool): finished.append(skipped))
	presentation.play(_unit(), _one_level())
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	presentation._input(event)
	_expect(finished == [true], "左键跳过收尾一次且 skipped=true")
	_expect(not presentation.is_playing(), "左键跳过后无活动演出")
	for connection in presentation.finished.get_connections():
		presentation.finished.disconnect(connection.callable)
	await _flush_frames()


func _test_empty_levels(presentation: PresentationScript) -> void:
	var sounds: Array[StringName] = []
	var finished: Array[bool] = []
	presentation.sound_requested.connect(func(cue: StringName): sounds.append(cue))
	presentation.finished.connect(func(skipped: bool): finished.append(skipped))
	presentation.play(_unit(), [])
	await _flush_frames()
	_expect(not presentation.is_playing(), "空 levels 不展示弹窗")
	_expect(sounds.is_empty() and finished.is_empty(), "空 levels 不发音效不发完成信号")
	for connection in presentation.sound_requested.get_connections():
		presentation.sound_requested.disconnect(connection.callable)
	for connection in presentation.finished.get_connections():
		presentation.finished.disconnect(connection.callable)


func _test_zero_gains(presentation: PresentationScript) -> void:
	var finished: Array[bool] = []
	presentation.finished.connect(func(skipped: bool): finished.append(skipped))
	presentation.play(_unit(), [{&"level": 3, &"gains": {}}])
	_expect(presentation.is_playing(), "零成长条目仍可展示")
	_expect(_label(presentation, "GainsText").text == "没有属性成长", "零成长显示占位行")
	presentation.skip()
	_expect(finished == [true], "零成长弹窗可跳过收尾")
	for connection in presentation.finished.get_connections():
		presentation.finished.disconnect(connection.callable)
	await _flush_frames()


func _test_multi_level(presentation: PresentationScript) -> void:
	presentation.play(_unit(), [
		{&"level": 2, &"gains": {&"hp": {&"from": 18, &"to": 19}, &"str": {&"from": 4, &"to": 5}}},
		{&"level": 3, &"gains": {&"spd": {&"from": 5, &"to": 6}}},])
	_expect(_label(presentation, "LevelRange").text == "Lv.1 → Lv.3", "两级连升跨度 Lv.1 → Lv.3")
	_expect(presentation.find_child("LevelUpBadge", true, false).get_node("Accent/Level").text == "3",
		"连升使用最后一次等级，覆盖上次徽章数字")
	var card := presentation.find_child("GrowthCard", true, false)
	_expect(card.get_node("%StatsLeft/hp/Cells/Value").text == "19"
		and card.get_node("%StatsRight/spd/Cells/Value").text == "6", "连升包含各级成长")
	presentation.skip()
	_expect(not presentation.is_playing(), "多级弹窗可跳过收尾")
	await _flush_frames()


func _test_option_skip(presentation: PresentationScript) -> void:
	var sounds: Array[StringName] = []
	var finished: Array[bool] = []
	presentation.sound_requested.connect(func(cue: StringName): sounds.append(cue))
	presentation.finished.connect(func(skipped: bool): finished.append(skipped))
	presentation.play(_unit(), _one_level(), {&"skip": true})
	await _flush_frames()
	_expect(sounds == [&"ui_levelup"], "托管/敌方 skip 选项仍发升级音效钩子")
	_expect(not presentation.is_playing(), "skip 选项不弹窗立即返回")
	_expect(finished.is_empty(), "skip 选项未展示过弹窗不发 finished")
	for connection in presentation.sound_requested.get_connections():
		presentation.sound_requested.disconnect(connection.callable)
	for connection in presentation.finished.get_connections():
		presentation.finished.disconnect(connection.callable)


func _test_cancel(presentation: PresentationScript) -> void:
	var finished: Array[bool] = []
	presentation.finished.connect(func(skipped: bool): finished.append(skipped))
	presentation.play(_unit(), _one_level())
	_expect(presentation.is_playing(), "cancel 前处于活动态")
	presentation.cancel()
	_expect(finished == [true], "cancel 静默收尾一次")
	_expect(not presentation.is_playing(), "cancel 后无活动演出")
	presentation.cancel()
	await create_timer(0.20).timeout
	_expect(finished.size() == 1, "重复 cancel 幂等")
	for connection in presentation.finished.get_connections():
		presentation.finished.disconnect(connection.callable)
	await _flush_frames()


func _test_reentrancy(presentation: PresentationScript) -> void:
	var finished: Array[bool] = []
	presentation.finished.connect(func(skipped: bool): finished.append(skipped))
	presentation.play(_unit(), _one_level())
	presentation.play({&"id": &"p2", &"name": "罗兰", &"level": 5},
		[{&"level": 6, &"gains": {&"mag": {&"from": 7, &"to": 8}}}])
	_expect(finished == [true], "重入先收尾上一场恰好一次")
	_expect(presentation.is_playing(), "重入后新一场处于活动态")
	_expect(_label(presentation, "LevelTitle").text == "罗兰", "重入展示新一场内容（实际 %s）" % _label(presentation, "LevelTitle").text)
	presentation.skip()
	_expect(finished.size() == 2 and finished[1] == true, "新一场跳过收尾（实际 %s）" % str(finished))
	_expect(not presentation.is_playing(), "重入串场后无残留活动态")
	for connection in presentation.finished.get_connections():
		presentation.finished.disconnect(connection.callable)
	await _flush_frames()


func _finish(presentation: Node) -> void:
	if is_instance_valid(presentation):
		presentation.queue_free()
		await process_frame
	if failures.is_empty():
		print("LEVEL_UP_PRESENTATION_CONTRACT_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
