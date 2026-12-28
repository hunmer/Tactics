## 营地居民按素材身份选择招呼语，与角色档案的日语 sample 对应。
extends RefCounted

const GREETINGS := {
	"npc_creditor": "井墙倒了七年。你问我欠多少？先去看看那口井吧。",
	"npc_inn_hostess": "灰石关来的信都搁在柜上。要是有我儿子的，劳烦叫我一声。",
	"npc_painter": "想画张合像？先把人叫齐。谁站在你身边，得由你来挑。",
	"npc_aman": "灰石关叫阿满的有好几个。你找的是卖豆腐的那个？那就是我了。",
	"npc_lantern_elder": "河水往碎月湾流。灯放在这儿，也能漂到他从前打鱼的地方。",
	"npc_orphan": "我认得河谷的每条小巷。你要找人，拿面包来换消息吧。",
	"npc_basket_weaver": "嫌这筐不结实？把你的行囊放进去，提起来试试。",
	"npc_dike_keeper": "看见堤边那排木桩了吗？二十年前，你父亲也在那儿扛过沙袋。",
	"npc_traveling_peddler": "要翻过山口？来双厚袜子吧，夜里脚底可凉得很。",
	"npc_appraiser": "您瞧这枚印记。它的来头，可比银子本身值钱多了。",
	"npc_merchant": "听说桥塌了。下一批货，得等到什么时候才能到呢？",
	"npc_mystic_shopkeeper": "今晚，一枚金币换一个古老的秘密，如何？",
	"npc_coachman": "坐稳喽！先按住帽子，再管你的行李！",
	"npc_blacksmith": "从我爹那代起，这炉火就没熄过。",
	"npc_fletcher": "用这种颜色的箭羽，傍晚也一眼就能找着。",
	"npc_leatherworker": "肩膀磨得疼？我给你把那一块换成软皮。",
	"npc_quartermaster": "还差三条毛毯，名册上可没写这几个人。",
	"npc_camp_cook": "喂，趁热！把大伙儿那几份也捎过去！",
	"npc_guard": "营门要到天亮才开，请在这儿稍候。",
	"npc_messenger": "过河的孩子们全都平安到啦！一个都没落下！",
	"npc_healer": "哪里疼？轻轻指给我看看就好。",
	"npc_alchemist": "真奇怪，月亮一出来，只有这瓶水会变蓝。",
	"npc_herbalist": "清早摘下的草药，闻起来就是这么香。",
	"npc_nun": "要是夜里睡不着，我就在这儿陪你祈祷。",
	"npc_astromancer": "星辰的位置不会变，走哪条路却由你来选。",
	"npc_drill_instructor": "今天能赢过昨天的自己，就挺起胸膛回去吧！",
	"npc_scholar": "看这页边的字，竟比正文还早了一百年！",
	"npc_innkeeper": "炉火边那个位子，我给你留着呢。",
	"npc_elder": "我小时候，那棵松树也就这么高。",
	"npc_noble": "等议会回信，也是做生意的一部分。",
	"npc_villager": "明年要是还能在这块地上种麦子就好了。",
	"npc_refugee": "哪怕只有今晚也好，能让孩子们睡在屋檐下吗？",
}

const GUESTS := {
	"npc_messenger": "营门内", "npc_refugee": "营门内",
	"npc_lantern_elder": "西侧溪岸，锻炉西边", "npc_merchant": "南侧商铺旁",
	"npc_nun": "东侧医帐旁", "npc_painter": "营火东侧",
	"npc_creditor": "西侧营门外", "npc_aman": "西侧营门内",
	"npc_mystic_shopkeeper": "南侧商铺旁", "npc_orphan": "东侧物资车旁",
	"npc_inn_hostess": "主帐东侧", "npc_basket_weaver": "南侧商铺外",
	"npc_dike_keeper": "主帐外",
}

# 旧版行营仍含已迁往城镇的角色。
const RELOCATED := [
	"npc_appraiser", "npc_coachman", "npc_fletcher", "npc_leatherworker",
	"npc_alchemist", "npc_herbalist", "npc_astromancer", "npc_scholar",
	"npc_innkeeper", "npc_elder", "npc_noble", "npc_villager",
]

const VENDORS := [
	"npc_traveling_peddler", "npc_appraiser", "npc_merchant", "npc_mystic_shopkeeper",
	"npc_blacksmith", "npc_fletcher", "npc_leatherworker", "npc_alchemist", "npc_innkeeper",
]


## 交谈台词：NPC 固定对话组 dialogueId 在同素材 profile.dialogues 里有配对的
## 「<dialogueId>.talk」组时，按交谈次数 count 轮播该组本人（senderId 空串）
## 的台词；缺组 / 无可用台词回落素材招呼语。气泡只播固定组本身，不播 .talk。
static func talk_line(chapter: Dictionary, npc: Dictionary, count: int) -> String:
	var asset_id := str(npc.get("assetId", ""))
	var fixed_id := str(npc.get(&"dialogueId", ""))
	var assets: Variant = chapter.get("user_assets", {})
	var asset: Variant = (assets as Dictionary).get(asset_id, null) if assets is Dictionary else null
	var profile: Variant = (asset as Dictionary).get("profile", null) if asset is Dictionary else null
	var groups: Variant = (profile as Dictionary).get("dialogues", null) if profile is Dictionary else null
	if not fixed_id.is_empty() and groups is Array:
		for group: Variant in groups:
			if not (group is Dictionary) or str((group as Dictionary).get("id", "")) != fixed_id + ".talk":
				continue
			var lines := PackedStringArray()
			var messages: Variant = (group as Dictionary).get("messages", [])
			for message: Variant in (messages if messages is Array else []):
				if message is Dictionary and str((message as Dictionary).get("senderId", "")).is_empty():
					var text := str((message as Dictionary).get("text", "")).strip_edges()
					if not text.is_empty():
						lines.append(text)
			if not lines.is_empty():
				return lines[posmod(count, lines.size())]
	return str(GREETINGS.get(asset_id, "队长，路上小心。"))


static func greeting_audio(chapter: Dictionary, asset_id: String) -> AudioStream:
	var asset: Dictionary = chapter.get("user_assets", {}).get(asset_id, {})
	var sample: Dictionary = asset.get("profile", {}).get("voices", {}).get("sample", {})
	var sha := str(sample.get("sha256", ""))
	if sha.length() != 64 or not sha.is_valid_hex_number():
		return null
	var root := str(chapter.get("studio_blob_root", ""))
	var path := root.path_join("blobs").path_join(sha)
	if root.is_empty():
		root = str(chapter.get("studio_asset_root", "user://custom_assets"))
		path = preload("res://scripts/studio/archive_paths.gd").image_path(root, sha)
	if not FileAccess.file_exists(path):
		return null
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.slice(0, 4).get_string_from_ascii() == "OggS":
		return AudioStreamOggVorbis.load_from_buffer(bytes)
	return AudioStreamWAV.load_from_buffer(bytes)


static func preview_stock() -> String:
	var catalog := ShopCatalog.load_catalog()
	if not catalog.ok:
		return str(catalog.error)
	var lines := PackedStringArray(["地图预览中仅供浏览，请在战役中交易。"])
	for item: Dictionary in catalog.catalog.stock:
		lines.append("%s　%d 金币" % [ItemData.item_name(item.id), item.price])
	return "\n".join(lines)
