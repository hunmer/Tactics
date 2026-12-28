## 原型商店：店主、分类货架和横向商品详情。交易经 CampaignSession。
extends SrpgView

const Ui = preload("res://ui/srpg/srpg_ui.gd")
const Palette = preload("res://scripts/ui/ui_theme.gd")
const INK := Color("1a1a24")
const QUALITY_COLORS := {0: Color("c8bfa9"), 1: Color("68bfdf"), 2: Color("ce98fa")}
const PURCHASE_VOICES: Array[AudioStream] = [
	preload("res://assets/audio/voice/shop_purchase.ogg"),
	preload("res://assets/audio/voice/shop_purchase_2.ogg"),
	preload("res://assets/audio/voice/shop_purchase_3.ogg"),
	preload("res://assets/audio/voice/shop_purchase_4.ogg"),
]
const SELL_VOICES: Array[AudioStream] = [
	preload("res://assets/audio/voice/shop_sell_1.ogg"),
	preload("res://assets/audio/voice/shop_sell_2.ogg"),
	preload("res://assets/audio/voice/shop_sell_3.ogg"),
	preload("res://assets/audio/voice/shop_sell_4.ogg"),
]
const CATEGORIES := {
	"items": ["道具", "ITEMS", "药剂刚补过货。", "进来看看吧，旅人。药剂刚补过货。"],
	"weapons": ["武器", "WEAPONS", "哦，想找件趁手的兵器？", "想找件趁手的兵器？试试右边那几件。"],
	"repairs": ["维修", "REPAIR", "哪件武器需要维修？", "按缺损耐久收费，编号对应单位背包格。"],
	"forge": ["强化", "FORGE", "想强化哪一件？", "最高 +3。损坏武器请先维修。"],
	"relics": ["圣物", "RELICS", "圣物都是老物件了，价钱可谈。", "圣物都是老物件了，价钱可谈。"],
}

var _active_category := "items"
var _selected_id := ""
var _stock: Dictionary[String, Dictionary] = {}
var _rows: Dictionary[String, Button] = {}
var _tabs: Dictionary[String, Button] = {}
var _catalog: PixelVBox
var _scroll: PixelScroll
var _board_title: Label
var _funds: Label
var _funds_tween: Tween
var _funds_target := -1
var _greeting: AudioStreamPlayer
var _trade_voice: AudioStreamPlayer
var _voice_delay: Timer
var _bubble: Label
var _footer: Label
var _detail: HBoxContainer
var _buy: Button
var _sell: Button
var _back: Button
var _astrolabe: SrpgMagicCircle


func _init() -> void:
	super._init()
	screen_id = "shop"
	var layout := preload("res://ui/layouts/shop.tscn").instantiate()
	add_child(layout)
	var keeper := layout.get_node("%ShopKeeper") as TextureRect
	keeper.texture = SrpgAssets.portrait("res://assets/characters/busts/mystery_merchant.webp", true)
	_greeting = layout.get_node("%ShopGreeting") as AudioStreamPlayer
	_trade_voice = layout.get_node("%ShopTradeVoice")
	_voice_delay = layout.get_node("%TradeVoiceDelay")
	_voice_delay.timeout.connect(_trade_voice.play)
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			_update_greeting("欢迎光临")
			_greeting.play()
		else:
			_greeting.stop()
			_voice_delay.stop()
			_trade_voice.stop()
			_finish_funds()
	)
	_touch_size(layout.get_node("%Footer"), 0, 0, ComponentThemeScript.FONT_DIALOGUE)
	_astrolabe = layout.get_node("%Astrolabe")
	_funds = layout.get_node("%ShopFunds")
	_bubble = layout.get_node("%ShopFeedback")
	_buy = layout.get_node("%ShopBuy")
	_sell = layout.get_node("%ShopSell")
	_back = layout.get_node("%ShopBack")
	_board_title = layout.get_node("%BoardTitle")
	_scroll = layout.get_node("%ShopShelfScroll")
	_catalog = layout.get_node("%Catalog")
	_detail = layout.get_node("%Detail")
	_footer = layout.get_node("%Footer")
	var bubble := _bubble.get_parent() as PanelContainer
	var tail := layout.get_node("%BubbleTail") as Polygon2D
	bubble.resized.connect(func() -> void: tail.position = Vector2(38, bubble.size.y - 1))
	_buy.pressed.connect(_request.bind("shop.buy"))
	_sell.pressed.connect(_request.bind("shop.sell"))
	_back.pressed.connect(_request.bind("shop.back"))
	for button: Button in [_buy, _sell, _back]:
		button.gui_input.connect(_on_navigation.bind(button, false))
	for category: String in CATEGORIES:
		var tab := layout.get_node("%ShopTab_" + category) as Button
		tab.pressed.connect(_change_category.bind(category, false))
		tab.gui_input.connect(_on_navigation.bind(tab, false))
		_tabs[category] = tab
		_touch_size(tab, 68, 0, ComponentThemeScript.FONT_DIALOGUE)
	_touch_size(layout.get_node("%ShopDetails"), 144)
	_touch_size(_bubble, 0, 0, ComponentThemeScript.FONT_DIALOGUE)
	_touch_labels(_detail)


func _layout_body() -> void:
	var bubble := _bubble.get_parent() as PanelContainer
	var keeper := bubble.get_parent() as VBoxContainer
	# 手机页签已标明分类，收起重复标题，给货架留下两行空间。
	_board_title.get_parent().visible = not _phone
	_scroll.get_node("../Divider02").visible = not _phone
	bubble.size_flags_horizontal = SIZE_EXPAND_FILL if _phone else SIZE_SHRINK_BEGIN
	keeper.size_flags_stretch_ratio = 0.36 if _phone else 0.56


func _rebuild() -> void:
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var focused_id := str(focused.get_meta("shop_item_id", "")) if focused != null else ""
	if _funds_target != int(model.get("gold", -1)) or reduce_motion:
		_finish_funds()
	_back.tooltip_text = str(model.get("back_text", "返回"))
	_astrolabe.reduce_motion = reduce_motion
	_stock.clear()
	for entry: Dictionary in model.get("stock", []):
		_stock[str(entry["id"])] = entry
	_rebuild_rows()
	if _rows.has(focused_id):
		_rows[focused_id].grab_focus()


func _finish_funds() -> void:
	if _funds_tween:
		_funds_tween.kill()
	_funds_target = int(model.get("gold", -1))
	_funds.text = "%s G" % str(model.get("gold", "—"))


func play_trade(balance: int, selling: bool) -> void:
	_greeting.stop()
	var choices := (SELL_VOICES if selling else PURCHASE_VOICES).duplicate()
	choices.erase(_trade_voice.stream)
	_trade_voice.stream = choices.pick_random()
	# 先听金币声，余额动画结束时店主再开口。
	_voice_delay.start()
	if _funds_tween:
		_funds_tween.kill()
	var start := _funds.text.to_int()
	# 上一笔动画尚未结束时，反向交易从上一笔实际余额开始。
	if (selling and start >= balance) or (not selling and start <= balance):
		start = _funds_target
		_funds.text = "%d G" % start
	_funds_target = balance
	if reduce_motion:
		_funds.text = "%d G" % balance
		return
	_funds_tween = create_tween()
	_funds_tween.tween_method(func(value: float) -> void:
		_funds.text = "%d G" % roundi(value)
	, float(start), float(balance), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _rebuild_rows() -> void:
	var saved_scroll := _scroll.scroll_vertical
	Ui.clear_children(_catalog)
	_rows.clear()
	var group := ButtonGroup.new()
	for id: String in _stock:
		var entry := _stock[id]
		if str(entry.get("category", "items")) != _active_category:
			continue
		var row := _make_row(entry)
		row.toggle_mode = true
		row.button_group = group
		_catalog.add_child(row)
		_rows[id] = row
	if not _rows.has(_selected_id):
		_selected_id = str(_rows.keys().front()) if not _rows.is_empty() else ""
	if _rows.is_empty():
		_catalog.add_child(Ui.placeholder(str(model.get("error", {"repairs": "所有武器耐久已满", "forge": "暂无可强化武器"}.get(_active_category, "此分类暂无商品")))))
	_board_title.text = "货架 · %s" % CATEGORIES[_active_category][1]
	for key: String in _tabs:
		var tab := _tabs[key] as SrpgButton
		tab.skin = ComponentThemeScript.SRPG_TAB_ACTIVE if key == _active_category else ComponentThemeScript.SRPG_TAB
	_tabs[_active_category].set_pressed_no_signal(true)
	var category: Array = CATEGORIES[_active_category]
	_footer.text = "%s暂未到货。" % category[0] if _rows.is_empty() and _active_category not in ["repairs", "forge"] else str(category[3])
	_update_selection()
	_scroll.set_deferred("scroll_vertical", saved_scroll)


func _make_row(entry: Dictionary) -> Button:
	var id := str(entry["id"])
	var button := Ui.button("", "", ComponentThemeScript.SRPG_PICKER_ROW)
	button.name = "ShopItem_" + id
	button.set_meta("shop_item_id", id)
	button.tooltip_text = str(entry["name"]) + "\n" + str(entry.get("description", ""))
	button.custom_minimum_size.y = 62
	_touch_size(button, 86)
	button.pressed.connect(_select.bind(id))
	button.focus_entered.connect(_select.bind(id))
	button.gui_input.connect(_on_navigation.bind(button, true))
	var margin := PixelMargin.new()
	margin.set_margin_all(8)
	margin.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	button.add_child(Ui.full_rect(margin))
	var line := Ui.hbox(10)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(line)
	var frame := Ui.icon("square_frame_04.png", _frame_color(entry), 46)
	frame.name = "ShopStockFrame"
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(frame)
	var art := TextureRect.new()
	art.name = "ShopStockIcon"
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_set_icon(art, entry)
	frame.add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.offset_left = 6
	art.offset_top = 6
	art.offset_right = -6
	art.offset_bottom = -6
	var title := _row_label(str(entry["name"]))
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(title)
	var remaining := int(entry.get("remaining", -1))
	if remaining > 0:
		line.add_child(_row_label("余 %d" % remaining, ComponentThemeScript.SRPG_CAPTION))
	var price_color := ComponentThemeScript.SRPG_GOLD
	if remaining == 0:
		price_color = ComponentThemeScript.SRPG_MUTED
	elif int(entry["price"]) > int(model.get("gold", 0)):
		price_color = ComponentThemeScript.SRPG_RED
	var tag := Ui.info_card(Color(_frame_color(entry), 0.55), 2, 5)
	tag.custom_minimum_size.x = 90
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(tag)
	var price := _row_label("售罄" if remaining == 0 else "%d G" % entry["price"], price_color)
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.add_child(price)
	var owned := _row_label("持有  %d" % entry.get("owned", 0), ComponentThemeScript.SRPG_CAPTION)
	owned.custom_minimum_size.x = 68
	owned.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(owned)
	return button


func _row_label(caption: String, variation := ComponentThemeScript.SRPG_TEXT) -> Label:
	var label := Ui.label(caption, variation)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_touch_size(label, 0, 0, ComponentThemeScript.FONT_DIALOGUE)
	return label


func _frame_color(entry: Dictionary) -> Color:
	return QUALITY_COLORS.get(entry.get("quality", -1), Palette.SRPG_DARK_GOLD)


func _set_icon(art: TextureRect, entry: Dictionary) -> void:
	art.texture = entry.get("icon") as Texture2D
	art.self_modulate = Color.WHITE
	if art.texture == null:
		art.texture = SrpgAssets.ui_texture("icon_potion.png")
		art.self_modulate = Palette.SRPG_DARK_GOLD


func restore_trade_selection(id: String) -> void:
	if _rows.has(id):
		_select(id)
		_rows[id].grab_focus()


func _select(id: String) -> void:
	if id == _selected_id or not _rows.has(id):
		return
	_selected_id = id
	_update_selection()


func _update_selection() -> void:
	var entry: Dictionary = _stock.get(_selected_id, {})
	_buy.text = {"repairs": "维修", "forge": "强化"}.get(_active_category, "购买")
	_sell.visible = _active_category not in ["weapons", "repairs", "forge"]
	_buy.disabled = not bool(entry.get("can_buy", false))
	_sell.disabled = not bool(entry.get("can_sell", false))

	var title := _detail.get_node("Info/Name") as Label
	var description := _detail.get_node("Info/Description") as Label
	var status := _detail.get_node("Info/Status") as Label
	var frame := _detail.get_node("ItemFrame") as TextureRect
	frame.visible = not entry.is_empty()
	description.visible = frame.visible
	status.visible = frame.visible
	_detail.get_node("BuyQuote").visible = frame.visible
	_detail.get_node("SellQuote").visible = frame.visible and _sell.visible
	title.text = str(entry.get("name", "暂无商品详情"))
	title.tooltip_text = title.text
	if entry.is_empty():
		return
	for id: String in _rows:
		_rows[id].set_pressed_no_signal(id == _selected_id)
	frame.self_modulate = _frame_color(entry)
	_set_icon(frame.get_node("ShopItemIcon"), entry)
	description.text = str(entry.get("description", ""))
	description.tooltip_text = description.text
	var limit := int(entry.get("remaining", -1))
	status.text = "持有 %d 件" % entry.get("owned", 0)
	if limit > 0:
		status.text += "   ·   本周期剩 %d 件" % limit
	if not str(entry.get("reason", "")).is_empty():
		status.text += "   ·   " + str(entry["reason"])
	status.tooltip_text = status.text
	var verb := str({"repairs": "维修", "forge": "强化"}.get(_active_category, "买入"))
	_update_quote(false, verb, int(entry["price"]), not _buy.disabled, limit == 0)
	if _sell.visible:
		_update_quote(true, "卖出", int(entry.get("sell_price", 0)), not _sell.disabled, false)


func _update_quote(selling: bool, verb: String, price: int, available: bool, sold_out: bool) -> void:
	var side := "Sell" if selling else "Buy"
	var body := _detail.get_node(side + "Quote/Body")
	var amount := body.get_node("Price") as Label
	var balance := body.get_node("Shop" + side + "Balance") as Label
	var gold := int(model.get("gold", 0))
	var change := price if selling else -price
	amount.text = "%s  %+d G" % [verb, change] if available else verb + "  —"
	amount.theme_type_variation = ComponentThemeScript.SRPG_MUTED
	balance.theme_type_variation = ComponentThemeScript.SRPG_CAPTION
	if available:
		amount.theme_type_variation = ComponentThemeScript.SRPG_GREEN if selling else ComponentThemeScript.SRPG_GOLD
		balance.text = "余额  %d G" % (gold + change)
	elif sold_out:
		balance.text = "本周期售罄"
	elif not selling and price > gold:
		balance.text = "还差 %d G" % (price - gold)
		balance.theme_type_variation = ComponentThemeScript.SRPG_RED
	else:
		balance.text = "暂不可" + verb


func _change_category(category: String, focus_rows: bool) -> void:
	if category == _active_category:
		return
	_active_category = category
	_selected_id = ""
	_scroll.scroll_vertical = 0
	_update_greeting(str(CATEGORIES[category][2]))
	_rebuild_rows()
	if focus_rows:
		focus_first()


func _on_navigation(event: InputEvent, source: Control, shelf_row: bool) -> void:
	var horizontal := int(event.is_action_pressed("ui_right", true)) - int(event.is_action_pressed("ui_left", true))
	var vertical := int(event.is_action_pressed("ui_down", true)) - int(event.is_action_pressed("ui_up", true))
	if horizontal != 0:
		source.accept_event()
		var categories := CATEGORIES.keys()
		_change_category(categories[wrapi(categories.find(_active_category) + horizontal, 0, categories.size())], true)
	elif vertical != 0 and not _rows.is_empty():
		source.accept_event()
		var ids := _rows.keys()
		var id: String = ids[wrapi(ids.find(_selected_id) + vertical, 0, ids.size())]
		_rows[id].grab_focus()
	elif shelf_row and (event.is_action_pressed("confirm") or event.is_action_pressed("ui_accept")):
		source.accept_event()
		_request("shop.buy")


func _request(action: String) -> void:
	if action == "shop.sell" and not _sell.visible:
		return
	emit_action(action, {"item_id": _selected_id})


func _update_greeting(message: String, success := true) -> void:
	_bubble.text = message
	_bubble.add_theme_color_override("font_color", INK if success else Color("872f36"))


func show_feedback(message: String, success: bool) -> void:
	_update_greeting(message, success)
	if _buy.disabled and _rows.has(_selected_id):
		_rows[_selected_id].grab_focus()


func focus_first() -> void:
	var target: Button = _rows.get(_selected_id, _tabs[_active_category])
	if target.is_visible_in_tree():
		target.grab_focus()
