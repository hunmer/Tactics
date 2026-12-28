## 战役商店按当前存档校验报价，在副本中准备交易。保存与通知由 CampaignSession 负责。
extends RefCounted

const Roster := preload("res://scripts/campaign/campaign_roster.gd")
const ItemDataScript := preload("res://scripts/core/items.gd")
const ShopCatalogScript := preload("res://scripts/campaign/shop_catalog.gd")

var _state: Dictionary
var _in_battle: bool


func _init(state: Dictionary, in_battle: bool) -> void:
	_state = state
	_in_battle = in_battle


## 货架视图（只读，不落盘）。返回 {ok, gold, clear_index, stock:[...]}；
## stock 条目 {id, name, price, limit_per_clear, remaining, affordable_count, max_buyable}：
## - remaining：本限购周期剩余可购数，-1 = 不限购（limit_per_clear == 0）。
## - affordable_count：仅金币维度最多可购数（gold / price），-1 = 免费不限。
## - max_buyable：综合限购与金币后的「本次最多还能买几件」，-1 = 双双不限。
## 限购周期唯一基准 = completed_levels.size()：周期推进（新关首通）后旧计数
## 自动视作清零，repeat 通关 / 保存重载都不刷新额度。
func list_shop() -> Dictionary:
	if _state.is_empty():
		return {"ok": false, "error": "尚未加载冒险档案"}
	var loaded: Dictionary = ShopCatalogScript.load_catalog()
	if not loaded.get("ok", false):
		return {"ok": false, "error": str(loaded.error)}
	var clear_index := int(_state.completed_levels.size())
	var counts: Dictionary = _current_purchase_counts()
	var stock: Array = []
	for entry: Variant in loaded.catalog.stock:
		var item_id := StringName(String(entry.id))
		var price := int(entry.price)
		var limit := int(entry.limit_per_clear)
		var bought := int(counts.get(String(item_id), 0))
		var remaining := -1 if limit <= 0 else maxi(0, limit - bought)
		var affordable := -1 if price <= 0 else int(int(_state.gold) / price)
		var max_buyable := _cap_buyable(affordable, remaining)
		stock.append({
			"id": String(item_id),
			"name": str(ItemDataScript.item_name(item_id)),
			"price": price,
			"sell_price": _shop_sell_price(price),
			"limit_per_clear": limit,
			"remaining": remaining,
			"affordable_count": affordable,
			"max_buyable": max_buyable,
		})
	return {"ok": true, "error": "", "gold": int(_state.gold), "clear_index": clear_index, "stock": stock}


## 买入每件实例满 uses 直接入公共库存；若该物品未被任何携带方案行覆盖，
## 则给队长（roster 首名）行追加 {id, count:1}（已覆盖不重复追加）——下次出征
## 自动带上；FIFO 补给拿不完的留在库存。
## count 取 Variant 并在函数内严格校验（bool/float/字符串一律拒绝）：
## int 形参会在调用点被隐式截断（1.5→1、true→1）或直接抛原生类型错误炸掉
## 调用方（String 经 Variant 通道，2026-11-18 实测），无法返回友好 error。
func buy_item(item_id: String, count: Variant = 1) -> Dictionary:
	if _state.is_empty():
		return {"ok": false, "error": "尚未加载冒险档案"}
	if _in_battle:
		return {"ok": false, "error": "战斗进行中，不能购买"}
	if count is not int or int(count) < 1:
		return {"ok": false, "error": "购买数量必须是正整数（收到 %s）" % str(count)}
	var wanted := StringName(String(item_id))
	var loaded: Dictionary = ShopCatalogScript.load_catalog()
	if not loaded.get("ok", false):
		return {"ok": false, "error": str(loaded.error)}
	var entry := ShopCatalogScript.entry_for(String(wanted))
	if entry.is_empty():
		return {"ok": false, "error": "商店不出售：%s" % String(wanted)}
	var price := int(entry.price)
	var limit := int(entry.limit_per_clear)
	var clear_index := int(_state.completed_levels.size())
	var counts: Dictionary = _current_purchase_counts()
	var bought := int(counts.get(String(wanted), 0))
	if limit > 0 and bought + count > limit:
		var remaining := maxi(0, limit - bought)
		return {
			"ok": false,
			"error": "限购：本周期（已通关 %d 关）最多还能购买 %d 件 %s" % [clear_index, remaining, String(wanted)],
		}
	var cost := price * int(count)
	if cost > int(_state.gold):
		return {"ok": false, "error": "金币不足（需要 %d，持有 %d）" % [cost, int(_state.gold)]}
	var max_uses := maxi(1, int(ItemDataScript.get_item(wanted).get("uses", 0)))
	var inventory_new: Array = _state.inventory.duplicate(true)
	for _c in count:
		inventory_new.append({"id": wanted, "uses": max_uses})
	var counts_new: Dictionary = counts.duplicate(true)
	counts_new[String(wanted)] = bought + count
	var templates_new: Array = _state.carry_templates.duplicate(true)
	if wanted != ItemDataScript.RECLASS_SEAL and not _templates_cover(templates_new, wanted) and not templates_new.is_empty():
		(templates_new[0] as Array).append({"id": wanted, "count": 1})
	var staged := _state.duplicate()
	staged.merge({
		"gold": int(_state.gold) - cost,
		"inventory": inventory_new,
		"carry_templates": templates_new,
		"shop_purchases": {"clear_index": clear_index, "counts": counts_new},
		"saved_at": Time.get_unix_time_from_system(),
	}, true)
	var remaining_after := -1 if limit <= 0 else maxi(0, limit - (bought + count))
	var receipt := {
		"ok": true,
		"error": "",
		"id": String(wanted),
		"count": count,
		"total_cost": cost,
		"gold": int(staged.gold),
		"remaining": remaining_after,
	}
	return {ok = true, staged = staged, receipt = receipt}


## 按单件半价批量回收货架商品。卖出不返还本周期购买额度。
func sell_item(item_id: String, count: Variant = 1) -> Dictionary:
	if _state.is_empty():
		return {"ok": false, "error": "尚未加载冒险档案"}
	if _in_battle:
		return {"ok": false, "error": "战斗进行中，不能卖出"}
	var entry := ShopCatalogScript.entry_for(item_id)
	if entry.is_empty():
		return {"ok": false, "error": "商店不收购此物品"}
	var price := _shop_sell_price(int(entry.price))
	if price == 0:
		return {"ok": false, "error": "该物品不能卖出"}
	if count is not int or count < 1:
		return {ok = false, error = "卖出数量必须是正整数"}
	var inventory: Array = []
	var sold := 0
	for item: Dictionary in _state.inventory:
		if sold < count and str(item.get("id", "")) == item_id:
			sold += 1
		else:
			inventory.append(item)
	if sold != count:
		return {ok = false, error = "持有数量不足"}
	price *= sold
	var staged := _state.duplicate()
	staged["inventory"] = inventory
	staged["gold"] = int(_state.gold) + price
	staged["saved_at"] = Time.get_unix_time_from_system()
	var receipt := {ok = true, id = item_id, count = sold, total_gain = price, gold = int(staged.gold)}
	return {ok = true, staged = staged, receipt = receipt}


func _shop_sell_price(price: int) -> int:
	return maxi(1, floori(price / 2.0)) if price > 0 else 0


## 报价绑定收货人。维修还绑定格号、武器和耐久，提交时重新报价。
func weapon_offers() -> Array[Dictionary]:
	var offers: Array[Dictionary] = []
	if _state.is_empty() or _in_battle:
		return offers
	for unit in _state.roster:
		for id in WeaponData.PRICES:
			if not WeaponData.can_wield(unit, id):
				continue
			for quality in WeaponData.QUALITIES.size():
				var key := "weapon_%s_%s" % [unit.id, id]
				if quality > 0:
					key += "_q%d" % quality
				offers.append({id = key, unit_id = unit.id, category = "weapons", quality = quality,
					weapon_id = id, slot = -1, price = WeaponData.PRICES[id] * (quality + 1)})
		for slot in unit.weaponBag.size():
			var entry: Dictionary = unit.weaponBag[slot]
			var level := int(entry.get("upgrade", 0))
			var key := "%s_%d_%s_%d_%d_%d" % [unit.id, slot, entry.id, entry.uses, entry.get("quality", 0), level]
			var price := WeaponData.repair_price(entry)
			if price > 0:
				offers.append({id = "repair_" + key, category = "repairs", unit_id = unit.id,
					weapon_id = entry.id, slot = slot, price = price})
			if level < WeaponData.MAX_UPGRADE and entry.uses > 0 and WeaponData.owner_matches(unit, entry):
				offers.append({id = "forge_" + key, category = "forge", unit_id = unit.id,
					weapon_id = entry.id, slot = slot, price = ceili(WeaponData.PRICES[entry.id] * 0.5 * (level + 1))})
	return offers


func purchase_weapon_offer(offer_id: String, count: Variant = 1) -> Dictionary:
	for offer in weapon_offers():
		if offer.id != offer_id:
			continue
		if count is not int or count < 1 or (offer.slot >= 0 and count != 1):
			return {ok = false, error = "无效的交易数量"}
		if count > int(_state.gold / offer.price):
			return {ok = false, error = "金币不足"}
		var staged := _state.duplicate(true)
		var unit := Roster.find_unit(staged, offer.unit_id)
		if offer.slot < 0:
			for i in count:
				WeaponData.add_weapon(unit, offer.weapon_id, -1, offer.quality)
		elif offer.category == "forge":
			var entry: Dictionary = unit.weaponBag[offer.slot]
			entry.upgrade = int(entry.get("upgrade", 0)) + 1
		else:
			unit.weaponBag[offer.slot].uses = WeaponData.WEAPONS[offer.weapon_id].uses
		var cost := int(offer.price) * int(count)
		staged.gold -= cost
		var receipt := {ok = true, gold = staged.gold, cost = cost, count = count}
		return {ok = true, staged = staged, receipt = receipt, offer = offer}
	return {ok = false, error = "报价已失效，请重新选择"}


## 当前限购周期内的已购计数（周期推进则旧计数视作清零；不修改 _state）。
func _current_purchase_counts() -> Dictionary:
	var purchases: Variant = _state.get("shop_purchases", null)
	if purchases is not Dictionary:
		return {}
	var record: Dictionary = purchases
	if int(record.get("clear_index", -1)) != int(_state.completed_levels.size()):
		return {}
	var raw_counts: Variant = record.get("counts", {})
	return raw_counts if raw_counts is Dictionary else {}


## 综合可购上限：-1 视为不限，双双不限返回 -1。
func _cap_buyable(gold_cap: int, limit_cap: int) -> int:
	if gold_cap < 0 and limit_cap < 0:
		return -1
	if gold_cap < 0:
		return limit_cap
	if limit_cap < 0:
		return gold_cap
	return mini(gold_cap, limit_cap)


## 物品是否已被任意携带方案行覆盖（购买补模板的判据）。
func _templates_cover(templates: Array, item_id: StringName) -> bool:
	for row: Variant in templates:
		if row is not Array:
			continue
		for entry: Variant in row:
			if entry is Dictionary and StringName(String((entry as Dictionary).get("id", ""))) == item_id:
				return true
	return false
