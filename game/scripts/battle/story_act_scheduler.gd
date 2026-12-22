## story_act_scheduler.gd — 章回剧情幕的触发调度（纯逻辑，无场景依赖）。
##
## 输入：StoryCaptions 解析产物（captions dict）。职责：按 trigger 声明把四类
## 事件（pre_battle / turn_start / boss_engage / battle_won）映射到应播的幕，
## 并做一次性去重（本局内播过/已标记的幕不再返回）。不做任何 IO 与节点操作
## ——battle.gd 表现层拿调度结果自行播放，结算内核不受影响。
class_name StoryActScheduler
extends RefCounted

const Captions := preload("res://scripts/story/story_captions.gd")


const PRE_TRIGGERS := ["pre_battle", "pre_battle_prep", "pre_battle_clash"]
const POST_TRIGGERS := ["post_battle", "post_battle_night", "camp_night", "post_battle_choice"]
const CONDITIONAL_POST_PREFIX := "post_battle_"

var _scenes: Array = []
var _played: Dictionary = {}
var _choices: Array = []
var _required: Array = []


func _init(captions: Dictionary = {}) -> void:
	setup(captions)


## overrides: {scene_id: trigger}，给没有战斗事件支撑的幕指定时机；
## required: 胜利时仍未播的关键幕 id，在战后幕之前补播。
## 同一时机可有多幕，按文件顺序逐次取出（调用方循环到返回 {}）。
func setup(captions: Dictionary, overrides: Dictionary = {}, required: Array = []) -> void:
	_scenes = []
	_played = {}
	_choices = []
	_required = required
	for scene: Variant in captions.get("scenes", []):
		var record: Dictionary = (scene as Dictionary).duplicate()
		record["trigger"] = str(overrides.get(record.get("id"), record.get("trigger", "")))
		_scenes.append(record)


## 已看幕（来自战役侧持久化标记）注入：直接视为已播。
func mark_seen(scene_ids: Array) -> void:
	for scene_id: Variant in scene_ids:
		_played[str(scene_id)] = true


## 本章已做出的抉择 id（决定 post_battle_<后缀> 条件幕是否播放）。
func add_choices(choice_ids: Array) -> void:
	for choice_id: Variant in choice_ids:
		_choices.append(str(choice_id))


## 战前应播的下一幕（没有则返回 {}）。
func pre_battle_act() -> Dictionary:
	return _claim_first(func(trigger: String) -> bool: return PRE_TRIGGERS.has(trigger))


## 第 N 回合开始应播的下一幕。
func act_for_turn(turn_number: int) -> Dictionary:
	if turn_number < 1:
		return {}
	return _claim_first(func(trigger: String) -> bool: return Captions.trigger_fire_turn(trigger) == turn_number)


## boss 接战幕：boss_engage 与 boss_engage_or_turn_<N>。
## turn_number >= 1 时表示回合兜底：只取 N <= turn_number 的 or_turn 幕；
## -1 表示 boss 确实接战，无视回合门槛。
func boss_engage_act(turn_number: int = -1) -> Dictionary:
	return _claim_first(func(trigger: String) -> bool:
		if trigger == "boss_engage":
			return turn_number < 1
		var number := Captions.trigger_boss_turn_number(trigger)
		return number >= 1 and (turn_number < 1 or number <= turn_number))


## 回合开始的统一入口：先取 boss 回合兜底幕，再取本回合幕。
func act_for_boss_or_turn(turn_number: int) -> Dictionary:
	if turn_number < 1:
		return {}
	var boss_act := boss_engage_act(turn_number)
	if not boss_act.is_empty():
		return boss_act
	return act_for_turn(turn_number)


## boss 血量过半 / 被击败时应播的下一幕。
func boss_state_act(below_half: bool, defeated: bool) -> Dictionary:
	return _claim_first(func(trigger: String) -> bool:
		return (trigger == "boss_hp_below_50" and (below_half or defeated)) \
			or (trigger == "boss_defeated" and defeated))


## 战斗胜利后应播的下一幕：先补播错过的关键幕与 boss 幕，再按文件顺序播战后幕。
func post_battle_act() -> Dictionary:
	for scene: Dictionary in _scenes:
		var trigger := str(scene.get("trigger", ""))
		if _required.has(scene.get("id")) or trigger in ["boss_defeated", "boss_hp_below_50"]:
			var missed := _claim(scene)
			if not missed.is_empty():
				return missed
	return _claim_first(func(trigger: String) -> bool:
		if POST_TRIGGERS.has(trigger):
			return true
		if not trigger.begins_with(CONDITIONAL_POST_PREFIX):
			return false
		var wanted := trigger.trim_prefix(CONDITIONAL_POST_PREFIX)
		return _choices.any(func(choice_id: String) -> bool: return choice_id.begins_with(wanted)))


## 抉择指向的分支幕（按 id）；不在本章文件里返回 {}。
func scene_by_id(scene_id: String) -> Dictionary:
	for scene: Dictionary in _scenes:
		if str(scene.get("id", "")) == scene_id:
			return _claim(scene)
	return {}


## 幕是否已经播过/标记过（测试用）。
func has_played(scene_id: String) -> bool:
	return _played.has(scene_id)


func _claim_first(matches: Callable) -> Dictionary:
	for scene: Dictionary in _scenes:
		if not _played.has(str(scene.get("id", ""))) and matches.call(str(scene.get("trigger", ""))):
			return _claim(scene)
	return {}


## 取走一幕：未播过则登记并返回；已播过返回 {}（幂等）。
func _claim(scene: Dictionary) -> Dictionary:
	var scene_id := str(scene.get("id", ""))
	if scene_id.is_empty() or _played.has(scene_id):
		return {}
	_played[scene_id] = true
	return scene
