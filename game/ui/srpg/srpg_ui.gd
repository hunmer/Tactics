## srpg_ui.gd — SRPG 视图共享的 Pixel* 装配工厂；不在业务层创建样式
class_name SrpgUi
extends RefCounted

const ComponentThemeScript = preload("res://ui/theme/component_theme.gd")
const UIThemeScript = preload("res://scripts/ui/ui_theme.gd")
const Riding = preload("res://scripts/characters/riding_frames.gd")
const Assets = preload("res://ui/srpg/srpg_assets.gd")
const ButtonScript = preload("res://ui/srpg/srpg_button.gd")
const ProgressScript = preload("res://ui/srpg/srpg_progress_bar.gd")
const FrameScene = preload("res://ui/layouts/frame.tscn")
const CircleScript = preload("res://ui/srpg/srpg_magic_circle.gd")
const NodePortraitScene = preload("res://ui/layouts/node_portrait.tscn")
const PortraitShader = preload("res://ui/srpg/srpg_portrait.gdshader")

const ActionSlotScene = preload("res://ui/layouts/action_slot.tscn")
const ResourceMeterScene = preload("res://ui/layouts/resource_meter.tscn")
const InfoRowScene = preload("res://ui/layouts/info_row.tscn")


static func skill_slot(image: Texture2D, mp: int, cooldown: int = 0) -> SrpgActionSlot:
	var slot: SrpgActionSlot = ActionSlotScene.instantiate()
	slot.set_skill(image, mp, cooldown)
	return slot


static func item_slot(image: Texture2D, quantity: int) -> SrpgActionSlot:
	var slot: SrpgActionSlot = ActionSlotScene.instantiate()
	slot.set_item(image, quantity)
	return slot


static func resource_meter(title: String, image: Texture2D, skin: StringName, current: int, capacity: int) -> SrpgResourceMeter:
	var meter: SrpgResourceMeter = ResourceMeterScene.instantiate()
	meter.configure(title, image, skin)
	meter.set_amount(current, capacity)
	return meter


static func status_badge(title: String, image: Texture2D, turns: int, beneficial: bool) -> SrpgInfoRow:
	var row: SrpgInfoRow = InfoRowScene.instantiate()
	row.set_status(title, image, turns, beneficial)
	return row


static func objective(title: String, progress: int, target: int) -> SrpgInfoRow:
	var row: SrpgInfoRow = InfoRowScene.instantiate()
	row.set_objective(title, progress, target)
	return row


static func campaign_page_margin() -> PixelMargin:
	var margin := PixelMargin.new()
	margin.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	full_rect(margin)
	return margin


static func menu_page(parent: Control, title: String, subtitle: String, tint: Color) -> PixelVBox:
	var backdrop := Panel.new()
	backdrop.theme_type_variation = ComponentThemeScript.SRPG_DIALOG_BG
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(full_rect(backdrop))
	var astrolabe := icon("magic_circle_05.png", Color(tint, 0.10), 0)
	parent.add_child(full_rect(astrolabe))
	for edge in ["tl", "tr", "bl", "br"]:
		corner(parent, edge, tint)
	var margin := campaign_page_margin()
	margin.set_margin_all(ComponentThemeScript.SRPG_SCREEN_MARGIN)
	parent.add_child(margin)
	var page := vbox(ComponentThemeScript.SPACE_MD)
	margin.add_child(page)
	var header := hbox()
	header.add_child(label(title, ComponentThemeScript.SRPG_DISPLAY))
	header.add_child(label(subtitle, ComponentThemeScript.SRPG_GOLD))
	page.add_child(header)
	page.add_child(divider("divider_04.png", tint))
	return page


static func full_rect(control: Control) -> Control:
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return control


static func vbox(gap: int = ComponentThemeScript.SPACE_SM) -> PixelVBox:
	var box := PixelVBox.new()
	box.gap = gap
	return box


static func hbox(gap: int = ComponentThemeScript.SPACE_SM) -> PixelHBox:
	var box := PixelHBox.new()
	box.gap = gap
	return box


static func grid(columns: int = 2) -> PixelGrid:
	var grid := PixelGrid.new()
	grid.columns = maxi(1, columns)
	grid.h_gap = ComponentThemeScript.SPACE_SM
	grid.v_gap = ComponentThemeScript.SPACE_SM
	return grid


static func scroll() -> PixelScroll:
	return PixelScroll.new()


static func info_card(border: Color, accent_width: int = 1, padding: int = 8) -> PanelContainer:
	var card := PanelContainer.new()
	var style := UIThemeScript.flat_style(Color(UIThemeScript.SRPG_DEEP_INK, 0.72), border, 1, 0, float(padding))
	style.border_width_left = accent_width
	card.add_theme_stylebox_override("panel", style)
	return card


static func label(
	text_value: String, variation: StringName = ComponentThemeScript.SRPG_TEXT, wrap: bool = false
) -> Label:
	var label := Label.new()
	label.text = text_value
	label.theme_type_variation = variation
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


static func button(
	text_value: String, icon_file: Variant = "", skin: StringName = ComponentThemeScript.SRPG_PLAQUE_BUTTON
) -> SrpgButton:
	var button: SrpgButton = ButtonScript.new()
	button.text = text_value
	button.skin = skin
	button.theme_type_variation = skin
	button.custom_minimum_size.y = (
		ComponentThemeScript.SRPG_BLADE_HEIGHT if skin == ComponentThemeScript.SRPG_BLADE_BUTTON
		else ComponentThemeScript.SRPG_PLAQUE_HEIGHT
	)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT if skin == ComponentThemeScript.SRPG_BLADE_BUTTON else HORIZONTAL_ALIGNMENT_CENTER
	if icon_file is Texture2D:
		button.icon = icon_file
	elif icon_file is String and not icon_file.is_empty():
		button.icon = Assets.ui_texture(icon_file)
	return button


static func artwork(
	file: String, extent: Vector2, tint: Color = UIThemeScript.SRPG_DARK_GOLD,
	mirror_x := false, mirror_y := false
) -> SrpgArtwork:
	var art := SrpgArtwork.new()
	art.configure(file, extent, tint, mirror_x, mirror_y)
	return art


static func icon(
	file_or_path: String, tint: Color = UIThemeScript.SRPG_DARK_GOLD,
	icon_size: int = ComponentThemeScript.SRPG_ICON_SIZE
) -> SrpgArtwork:
	return artwork(file_or_path, Vector2.ONE * icon_size, tint)


static func divider(
	file_name: String = "divider_01.png", tint: Color = UIThemeScript.SRPG_DARK_GOLD,
	extent := Vector2.ONE * ComponentThemeScript.SRPG_DIVIDER_HEIGHT
) -> SrpgArtwork:
	var rect := artwork(file_name, extent, tint)
	rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return rect


static func progress(
	current: float, maximum: float, skin: StringName = ComponentThemeScript.SRPG_HP_BAR,
	height: int = ComponentThemeScript.SPACE_SM
) -> SrpgProgressBar:
	var bar: SrpgProgressBar = ProgressScript.new()
	bar.skin = skin
	bar.theme_type_variation = skin
	bar.max_value = maxf(maximum, 1.0)
	bar.value = clampf(current, 0.0, bar.max_value)
	bar.show_percentage = false
	bar.custom_minimum_size.y = height
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return bar


static func frame(
	variation: StringName = ComponentThemeScript.SRPG_PANEL,
	background: StringName = ComponentThemeScript.SRPG_PANEL_BG,
	margin: int = ComponentThemeScript.SPACE_MD
) -> SrpgFrame:
	var frame: SrpgFrame = FrameScene.instantiate()
	frame.panel_variation = variation
	frame.background_variation = background
	frame.content_margin = margin
	frame.refresh_skin()
	return frame


## 64px 帧的原生脚点一致。将约 44px 高的有效区域放在预览中心。
static func unit_preview(unit: Dictionary, preview_size := Vector2.ZERO, held := {}) -> Control:
	var character_id := StringName(unit.get("look", unit.get("character_id", "")))
	var mount := String(unit.get("mount_id", ""))
	var mounted := not mount.is_empty() and mount in Riding.MOUNTS
	var frames: SpriteFrames
	if mounted:
		var gait := 0 if Riding.is_horse(mount) else 2
		frames = SpriteFrames.new()
		frames.add_animation(&"idle")
		frames.set_animation_speed(&"idle", Riding.FPS[gait])
		for i in (1 if gait == 0 else 12):
			frames.add_frame(&"idle", Riding.frame(character_id, gait, 1, i, mount))
	else:
		frames = FreeCharacterSheet.front_idle_frames(character_id)
	if frames == null:
		return portrait(str(unit.get("portrait", unit.get("id", ""))), false, "left", true, preview_size)
	var preview := Control.new()
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.clip_contents = true
	preview.custom_minimum_size = preview_size
	var sprite := AnimatedSprite2D.new()
	sprite.name = "IdleSprite"
	sprite.sprite_frames = frames
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.offset.y = -8.0 if mounted else -10.0
	preview.add_child(sprite)
	var extent := Vector2.ONE * (float(Riding.SIZE) if mounted else 44.0)
	if not held.is_empty():
		extent = extent.max(_attach_preview_weapon(sprite, held, mount if mounted else ""))
	var fit := func() -> void:
		sprite.position = preview.size * 0.5
		sprite.scale = Vector2.ONE * minf(preview.size.x / extent.x, preview.size.y / extent.y)
	preview.resized.connect(fit)
	fit.call()
	sprite.play(&"idle")
	return preview


static func _attach_preview_weapon(sprite: AnimatedSprite2D, data: Dictionary, mount: String) -> Vector2:
	const WeaponVisual = preload("res://scripts/iso/weapon_visual.gd")
	var layers: Array[Texture2D] = []
	var extent := Vector2.ZERO
	var ratio := 1.0 if mount.is_empty() else 2.0
	for frame in sprite.sprite_frames.get_frame_count(&"idle"):
		var image := WeaponVisual.preview_layer(data, sprite.sprite_frames.get_frame_texture(&"idle", frame), frame, mount)
		layers.append(ImageTexture.create_from_image(image))
		# 武器层四周留有透明边，按实际刀尖和握柄范围缩放，整段待机共用同一比例。
		var bounds := Rect2(image.get_used_rect())
		if bounds.has_area():
			var center := Vector2(image.get_size()) * 0.5 - sprite.offset / ratio
			extent = extent.max((bounds.position - center).abs().max((bounds.end - center).abs()) * 2.0 * ratio)
	var weapon := Sprite2D.new()
	weapon.name = "HeldWeapon"
	weapon.position = sprite.offset
	weapon.scale = Vector2.ONE * ratio
	weapon.texture = layers[0]
	sprite.add_child(weapon)
	sprite.frame_changed.connect(func(): weapon.texture = layers[sprite.frame])
	return extent


static func portrait(
	value: String, bust: bool, side: String = "left", circular: bool = false,
	portrait_size: Vector2 = Vector2.ZERO
) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = Assets.portrait(value, bust)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if not bust else TextureRect.STRETCH_KEEP_ASPECT_COVERED
	rect.flip_h = Assets.should_flip(value, side)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if portrait_size != Vector2.ZERO:
		rect.custom_minimum_size = portrait_size
		rect.size = portrait_size
	if circular:
		var material := ShaderMaterial.new()
		material.shader = PortraitShader
		rect.material = material
	return rect


## 仅给外圈着色，头像保留原色并随光环等比缩放。
static func node_portrait(
	character: String, ring := "ring_01.png", tint := UIThemeScript.SRPG_DARK_GOLD, diameter := 144
) -> SrpgArtwork:
	var node: SrpgArtwork = NodePortraitScene.instantiate()
	node.configure(ring, Vector2.ONE * diameter, tint)
	node.size = node.custom_minimum_size
	var head := node.get_node("Portrait") as TextureRect
	head.texture = Assets.portrait(character)
	return node


static func magic_circle(
	file_name: String, tint: Color, diameter: int, clockwise: bool = true,
	seconds_per_turn: float = ComponentThemeScript.SRPG_ROTATION_SECONDS
) -> SrpgMagicCircle:
	var circle: SrpgMagicCircle = CircleScript.new()
	circle.configure(file_name, Vector2.ONE * diameter, tint)
	circle.size = circle.custom_minimum_size
	circle.set_motion(seconds_per_turn, clockwise)
	return circle


static func corner(
	parent: Control, corner_name: String, tint: Color = UIThemeScript.SRPG_DARK_GOLD, file_name := "corner_04.png"
) -> void:
	var rect := icon(file_name, tint, ComponentThemeScript.SRPG_CORNER_SIZE)
	parent.add_child(rect)
	rect.size = Vector2(ComponentThemeScript.SRPG_CORNER_SIZE, ComponentThemeScript.SRPG_CORNER_SIZE)
	match corner_name:
		"tr":
			rect.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
			rect.position.x -= ComponentThemeScript.SRPG_CORNER_SIZE
			rect.flip_h = true
			rect.flip_v = true
		"bl":
			rect.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
			rect.position.y -= ComponentThemeScript.SRPG_CORNER_SIZE
		"br":
			rect.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
			rect.position -= Vector2(ComponentThemeScript.SRPG_CORNER_SIZE, ComponentThemeScript.SRPG_CORNER_SIZE)
			rect.flip_h = true
		_:
			rect.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
			rect.flip_v = true


static func clear_children(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()


static func spacer(vertical: bool = true) -> Control:
	var control := Control.new()
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if vertical:
		control.size_flags_vertical = Control.SIZE_EXPAND_FILL
	else:
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return control


static func placeholder(text_value: String = "暂无数据 · 等待系统接入") -> Label:
	var label := label(text_value, ComponentThemeScript.SRPG_MUTED, true)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label
