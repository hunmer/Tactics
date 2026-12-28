## 松溪行营对话入口。编号、窗口、前置对应 story/sidequests/README.md。
extends RefCounted

const QUESTS := {
	"03": {"npc": "npc_creditor", "title": "上门的债主", "start": 3, "end": 12,
		"goal": "守住营门五回合。别伤到拄杖的债主，先听他把旧账说完。"},
	"04": {"npc": "npc_aman", "title": "迟到的家书", "start": 2, "end": 13,
		"goal": "在十二次行动内走访三处聚落。用烫伤、歌谣和半匹布辨认收信人。"},
	"07": {"npc": "npc_mystic_shopkeeper", "title": "蓝灯的寻物单", "start": 5, "end": 15,
		"goal": "进入废村钟楼，取回蓝灯的灯罩。别透过灯罩看月亮。"},
	"13": {"npc": "npc_lantern_elder", "title": "补一盏河灯", "start": 2, "end": 15,
		"goal": "竹骨已经扎好了。帮我找一张灯纸、一点灯油和一支笔吧。"},
	"21": {"npc": "npc_creditor", "title": "那口井的墙", "start": 5, "end": 12,
		"requires": "03", "branch": "B", "goal": "守住水井六回合，保护两名砌墙的村民。"},
	"26": {"npc": "npc_orphan", "title": "河谷的小老鼠们", "start": 7, "end": 13,
		"goal": "在河谷仓库找到三个藏起来的孩子，击败人贩头子。"},
	"28": {"npc": "npc_inn_hostess", "title": "驿站里的告发", "start": 9, "end": 13,
		"goal": "避开悬赏队，护送精灵同伴到达渡口。"},
	"31": {"npc": "npc_basket_weaver", "title": "烬民进城", "start": 10, "end": 13,
		"goal": "帮烬民做成五笔买卖。有人挑事也别动手。"},
	"37": {"npc": "npc_dike_keeper", "title": "父亲守过的堤", "start": 12, "end": 15,
		"goal": "在旧堤坚守八回合，护住下游三个村子。"},
	"40": {"npc": "npc_painter", "title": "一张合影", "start": 8, "end": 11,
		"goal": "召集能到场的同伴，替大家排好合像的站位。"},
	"45": {"npc": "npc_mystic_shopkeeper", "title": "赊出去的药", "start": 7, "end": 13,
		"requires": "07", "goal": "去猎户村讨药钱，先清掉围村的狼群。"},
	"46": {"npc": "npc_mystic_shopkeeper", "title": "另一盏灯", "start": 9, "end": 13,
		"requires": "45", "goal": "九次行动内沿背风处的蓝光追到尽头。"},
	"47": {"npc": "npc_mystic_shopkeeper", "title": "打烊的地方", "start": 10, "end": 13,
		"requires": "46", "goal": "夺回货仓深处的灯油柜。不要使用炸弹。"},
	"48": {"npc": "npc_mystic_shopkeeper", "title": "不收钱的那件", "start": 11, "end": 15,
		"requires": "47", "goal": "在行商启程前回答她的三个问题。"},
}

const SUPPLIES := {
	"npc_quartermaster": ["paper", "旧军令", "军令早就作废了。折好，别让风把它卷走。"],
	"npc_merchant": ["paper", "旧账页", "这一页的账清了，背面还空着呢。"],
	"npc_nun": ["paper", "布道书残页", "这页已经散了。让上面的祷词陪它走一程吧。"],
	"npc_traveling_peddler": ["oil", "灯油", "两滴就够了，多了会浸透灯纸。"],
	"npc_painter": ["pen", "画笔", "借你一支细的。写完记得把笔尖洗净。"],
}

const PAPER_REACTIONS := {
	"npc_quartermaster": "老兵认出了军令上的印，向灯敬了一礼。",
	"npc_merchant": "商人看着那张账页，轻声说，这笔就算两清了。",
	"npc_nun": "修女认出了残页上的祷词，低声唱了起来。",
}


static func valid(records: Variant) -> bool:
	if records is not Dictionary:
		return false
	for id in records:
		var entry: Variant = records[id]
		if id not in QUESTS or entry is not Dictionary or entry.get("state") not in ["active", "A", "B"]:
			return false
		for field in entry:
			if field == "state":
				continue
			if id == "13" and field == "sheltered" and entry[field] == true:
				continue
			if id != "13" or entry[field] not in SUPPLIES or SUPPLIES[entry[field]][0] != field:
				return false
		if id == "13":
			if entry.has("sheltered") and not missing(entry).is_empty():
				return false
			if entry.state != "active" and not entry.has("sheltered"):
				return false
	return true


static func available(id: String, records: Dictionary, chapter: int) -> bool:
	var q: Dictionary = QUESTS[id]
	if records.has(id) or (chapter > 0 and (chapter < q.start or chapter > q.end)):
		return false
	if not q.has("requires"):
		return true
	var prior: String = records.get(q.requires, {}).get("state", "")
	return prior in ["A", "B"] and prior == q.get("branch", prior)


static func visitor_choices(context: Dictionary, guests: Dictionary) -> Array:
	var choices := []
	for id: String in QUESTS:
		var quest: Dictionary = QUESTS[id]
		if not guests.has(quest.npc):
			continue
		if not context.records.has(id) and not available(id, context.records, context.chapter):
			continue
		var state := str(context.records.get(id, {}).get("state", ""))
		var label := "可接" if state.is_empty() else ("进行中" if state == "active" else "回顾")
		choices.append({"id": id, "label": "%s · %s · %s" % [label, quest.title, guests[quest.npc].unit.name]})
	return choices


static func options(npc: String, records: Dictionary, chapter: int) -> Array:
	var out := []
	if npc == "npc_quartermaster" and not records.is_empty():
		out.append({"id": "journal", "label": "查看委托簿"})
	var lamp: Dictionary = records.get("13", {})
	if lamp.get("state") == "active" and npc in SUPPLIES:
		var item: Array = SUPPLIES[npc]
		if not lamp.has(item[0]):
			out.append({"id": "supply", "label": "河灯 · 取%s" % item[1]})
	for id in QUESTS:
		var q: Dictionary = QUESTS[id]
		if q.npc != npc:
			continue
		var state: String = records.get(id, {}).get("state", "")
		if not state.is_empty() or available(id, records, chapter):
			var label := "支线" if state.is_empty() else ("进行中" if state == "active" else "回顾")
			out.append({"id": id, "label": "%s · %s" % [label, q.title]})
		elif not q.has("requires") and chapter < q.start:
			out.append({"id": "locked", "label": "第 %d 章开放 · %s" % [q.start, q.title], "enabled": false})
	return out


static func journal(records: Dictionary) -> String:
	var lines := PackedStringArray()
	for id in records:
		var q: Dictionary = QUESTS[id]
		if records[id].state != "active":
			lines.append("已完成 · %s" % q.title)
		elif id == "13":
			var todo := missing(records[id])
			lines.append("补一盏河灯 · " + ("回去找河灯老人" if todo.is_empty() else "、".join(todo)))
		else:
			lines.append("已登记 · %s　%s" % [q.title, q.goal])
	return "\n".join(lines)


static func tracked_id(profile: Dictionary) -> String:
	var id := str(profile.get("tracked_quest", ""))
	return id if profile.get("sidequests", {}).get(id, {}).get("state") == "active" else ""


static func progress(id: String, entry: Dictionary, compact := false) -> String:
	if id != "13":
		return "已登记委托，任务场景尚未开放。"
	var todo := missing(entry)
	var count := "已收集材料  %d / 3" % (3 - todo.size())
	if todo.is_empty():
		return count + "\n返回河灯老人身边，" + ("选择题字的人。" if entry.has("sheltered") else "选择放灯地点。")
	if compact:
		for i in todo.size():
			todo[i] = todo[i].get_slice("（", 0)
		return count + "　还缺" + "、".join(todo)
	return count + "\n还需收集\n• " + "\n• ".join(todo)


static func missing(lamp: Dictionary) -> Array[String]:
	var todo: Array[String] = []
	if not lamp.has("paper"):
		todo.append("灯纸（军需书记官、商会大商人或修女任选一人）")
	if not lamp.has("oil"):
		todo.append("灯油（背包行脚商贩）")
	if not lamp.has("pen"):
		todo.append("画笔（流动画师）")
	return todo


static func detail(id: String, records: Dictionary) -> Dictionary:
	var q: Dictionary = QUESTS[id]
	var entry: Dictionary = records.get(id, {})
	var text: String = q.goal
	var choices := []
	if entry.is_empty():
		choices.append({"id": "accept", "label": "接下委托"})
	elif entry.state == "active":
		if id == "13":
			var todo := missing(entry)
			if not todo.is_empty():
				text = "还缺这些东西：\n" + "\n".join(todo)
			elif not entry.has("sheltered"):
				text = "灯扎好了。今晚北风大，你看从哪儿下水？"
				choices = [{"id": "wind", "label": "去迎风的桥头"}, {"id": "shelter", "label": "去背风的河湾"}]
			else:
				text = "这里背风，就在这儿放灯吧。还剩一张%s，你想让谁写？" % SUPPLIES[entry.paper][1]
				choices = [{"id": "A", "label": "写下思念的人"}, {"id": "B", "label": "让同伴写"}]
		else:
			choices.append({"id": "withdraw", "label": "撤回委托"})
	else:
		text = "委托已完成。"
		if id == "13":
			text = "我把名字写得很慢，怕一写完，灯就要走了。" if entry.state == "A" else "同伴写完，把纸折了两次。你没有问上面写着谁。"
			text += "\n%s\n河面的光顺流而下，没有人催着回营。" % PAPER_REACTIONS[entry.paper]
	if id != "13" and entry.get("state", "active") == "active":
		text += "\n可登记委托，任务场景尚未开放。"
	return {"text": text, "choices": choices}


## 只允许当前居民实际提供的操作。战斗委托不能从对话直接结算。
static func apply(records: Dictionary, chapter: int, npc: String, id: String, action: String) -> String:
	if id not in QUESTS and id != "supply":
		return ""
	if not options(npc, records, chapter).any(func(o): return o.id == id):
		return ""
	if id == "supply":
		if action != "collect":
			return ""
		records["13"][SUPPLIES[npc][0]] = npc
		return SUPPLIES[npc][2]
	if not detail(id, records).choices.any(func(o): return o.id == action):
		return ""
	match action:
		"accept":
			records[id] = {"state": "active"}
			return "已接下《%s》。\n%s" % [QUESTS[id].title, detail(id, records).text]
		"withdraw":
			records.erase(id)
			return "已撤回委托。"
		"wind":
			return "风把火苗吹灭了。往背风的河湾走走吧。"
		"shelter":
			records[id]["sheltered"] = true
			return "灯芯亮了。"
		"A", "B":
			records[id].state = action
			return detail(id, records).text
	return ""
