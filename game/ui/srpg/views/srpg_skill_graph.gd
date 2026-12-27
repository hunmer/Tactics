## srpg_skill_graph.gd — 底部圆心半圆弧星盘；三态节点与 arc/line 连线
class_name SrpgSkillGraph
extends Control

signal node_selected(node_id: String)
signal unlock_finished

const ComponentThemeScript = preload("res://ui/theme/component_theme.gd")
const UIThemeScript = preload("res://scripts/ui/ui_theme.gd")
const Ui = preload("res://ui/srpg/srpg_ui.gd")
const StarFill := preload("res://ui/srpg/star_fill.gdshader")
const LINK_SECONDS := 0.32
const FILL_SECONDS := 0.86

var nodes: Array = []
var links: Array = []
var selected_node_id: String = ""
var _accent := Color.WHITE
var _pulse: Tween
var _entries: Dictionary = {}
var _path: Dictionary = {}
var _unit_id := ""
var _activations := {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_layout_nodes)
	visibility_changed.connect(_on_visibility_changed)


func _on_visibility_changed() -> void:
	if is_visible_in_tree():
		return
	_unit_id = ""
	if _pulse:
		_pulse.kill()
	for effect in _activations.values():
		effect.tween.kill()
	_activations.clear()


func set_model(value: Dictionary) -> void:
	var previous := _entries
	_entries = {}
	var unit := str(value.get("unit_id", ""))
	var same_unit := not unit.is_empty() and unit == _unit_id
	_unit_id = unit
	var reduced := bool(value.get("reduce_motion", false))
	nodes = value.get("nodes", [])
	links = value.get("links", [])
	selected_node_id = str(value.get("selected_node_id", ""))
	_accent = value.get("tint", UIThemeScript.SRPG_BONE)
	if _pulse:
		_pulse.kill()
	_pulse = null
	Ui.clear_children(self)
	for value_node: Variant in nodes:
		if not value_node is Dictionary:
			continue
		var node: Dictionary = value_node
		var node_id := str(node.get("id", ""))
		if node_id.is_empty():
			continue
		var state := str(node.get("state", "locked"))
		var skin := ComponentThemeScript.SRPG_NODE_LOCKED
		match state:
			"unlocked":
				skin = ComponentThemeScript.SRPG_NODE_UNLOCKED
			"available":
				skin = ComponentThemeScript.SRPG_NODE_AVAILABLE
		var button := Ui.button("", "", skin)
		button.custom_minimum_size = Vector2.ZERO
		button.name = "SkillNode_" + node_id
		button.tooltip_text = "预留位置" if node.get("placeholder", false) else "%s\n%s" % [node.get("name", node_id), node.get("description", "")]
		button.pressed.connect(func() -> void: node_selected.emit(node_id))
		add_child(button)
		# 会话写入成功才会回填 unlocked。选中其他节点时保留尚在播放的填充。
		if state == "unlocked" and same_unit:
			if _activations.has(node_id):
				_add_fill(button, _activations[node_id].material)
			elif previous.has(node_id) and previous[node_id].node.get("state") == "available":
				if reduced:
					unlock_finished.emit()
				else:
					_start_unlock(node_id, button)
		var art := Ui.artwork("", Vector2.ZERO, Color.WHITE)
		art.name = "Art"
		art.texture = node_texture(node)
		# 图集使用整张纹理的 UV，头像的圆形遮罩会误裁边缘格。
		if not art.texture is AtlasTexture:
			art.material = ShaderMaterial.new()
			art.material.shader = Ui.PortraitShader
		if state == "locked":
			art.self_modulate = Color(UIThemeScript.SRPG_PARCHMENT, 0.55)
		elif not node.get("icon_texture") and state == "unlocked":
			art.self_modulate = UIThemeScript.SRPG_DEEP_INK
		button.add_child(art)
		art.anchor_left = 0.14
		art.anchor_top = 0.14
		art.anchor_right = 0.86
		art.anchor_bottom = 0.86
		var tint := UIThemeScript.SRPG_LEY_BLUE if state == "available" else UIThemeScript.SRPG_DARK_GOLD
		if state == "locked":
			tint = Color(UIThemeScript.SRPG_PARCHMENT, 0.35)
		elif state == "unlocked" and value.has("tint"):
			tint = _accent
		var selected_available := state == "available" and node_id == selected_node_id
		var halo := Ui.icon("ring_03.png" if selected_available or node.get("kind") == "ultimate" else "ring_01.png", tint, 0)
		halo.name = "Ornament"
		button.add_child(Ui.full_rect(halo))
		if selected_available:
			halo.set_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, -3)
		var focus_ring := halo
		if node_id == selected_node_id and not selected_available:
			var selected_ring := Ui.icon("ring_03.png", Color("ffda73"), 0)
			selected_ring.name = "Selection"
			button.add_child(Ui.full_rect(selected_ring))
			selected_ring.offset_left = -4
			selected_ring.offset_top = -4
			selected_ring.offset_right = 4
			selected_ring.offset_bottom = 4
			focus_ring = selected_ring
		if node_id == selected_node_id and not reduced:
			_breathe(focus_ring)
		_entries[node_id] = {"button": button, "node": node}
	for id in _activations.keys():
		if not same_unit or not _entries.has(id) or _entries[id].node.get("state") != "unlocked":
			_activations[id].tween.kill()
			_activations.erase(id)
	_trace_selection()
	_layout_nodes()


func _breathe(ring: TextureRect) -> void:
	ring.resized.connect(func(): ring.pivot_offset = ring.size * 0.5)
	ring.pivot_offset = ring.size * 0.5
	_pulse = create_tween().set_loops().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_pulse.tween_property(ring, "modulate:a", 0.55, 0.85)
	_pulse.tween_property(ring, "scale", Vector2.ONE * 1.07, 0.85)
	_pulse.chain().tween_property(ring, "modulate:a", 1.0, 0.85)
	_pulse.parallel().tween_property(ring, "scale", Vector2.ONE, 0.85)


func _add_fill(button: Button, material: ShaderMaterial) -> void:
	var cover := ColorRect.new()
	cover.name = "StarFill"
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.material = material
	button.add_child(Ui.full_rect(cover))


func _start_unlock(id: String, button: Button) -> void:
	var material := ShaderMaterial.new()
	material.shader = StarFill
	material.set_shader_parameter("ink", UIThemeScript.SRPG_DEEP_INK)
	material.set_shader_parameter("accent", _accent)
	material.set_shader_parameter("progress", 0.0)
	_add_fill(button, material)
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_activations[id] = {tween=tween, material=material, line=0.0}
	tween.tween_method(func(t: float):
		_activations[id].line = t
		queue_redraw(), 0.0, 1.0, LINK_SECONDS)
	tween.tween_property(material, "shader_parameter/progress", 1.0, FILL_SECONDS)
	tween.tween_callback(func():
		_activations.erase(id)
		_entries[id].button.get_node("StarFill").queue_free()
		queue_redraw()
		unlock_finished.emit())


static func node_texture(node: Dictionary) -> Texture2D:
	var image: Variant = node.get("icon_texture")
	if image is Texture2D:
		return image
	if node.get("kind") == "root" and image is String and not image.is_empty():
		var portrait := SrpgAssets.portrait(image)
		if portrait != null:
			return portrait
	var fallback := "icon_lock.png" if node.get("state", "locked") == "locked" else "icon_crystal.png"
	var file := str(node.get("icon", ""))
	return SrpgAssets.ui_texture(file if not file.is_empty() else fallback)


func _trace_selection() -> void:
	_path.clear()
	var pending := [selected_node_id]
	while not pending.is_empty():
		var id: String = pending.pop_back()
		if _path.has(id) or not _entries.has(id):
			continue
		_path[id] = true
		for link in links:
			if link is Dictionary and link.get("to") == id:
				pending.append(str(link.get("from", "")))


func _center_pixel() -> Vector2:
	return Vector2(size.x * 0.5, size.y * 0.92)


func _normalized_to_pixel(point: Vector2) -> Vector2:
	# 非方形区域只在底部居中的正方形内等比缩放，圆不会被拉成椭圆。
	var side := minf(size.x, size.y)
	return Vector2(
		size.x * 0.5 + (point.x - 0.5) * side,
		size.y * 0.92 - (0.92 - point.y) * side
	)


func _node_position(node: Dictionary) -> Vector2:
	var point := Vector2(0.5, 0.42)
	if node.get("position") is Vector2:
		point = node["position"]
	else:
		var radius := clampf(float(node.get("r", 0.5)), 0.0, 1.0)
		var angle := deg_to_rad(float(node.get("deg", 90.0)))
		point = Vector2(0.5 + 0.5 * radius * cos(angle), 0.92 - 0.5 * radius * sin(angle))
	return _normalized_to_pixel(point)


func get_node_center(node_id: String) -> Vector2:
	if not _entries.has(node_id):
		return Vector2.INF
	return _node_position(_entries[node_id]["node"])


func _layout_nodes() -> void:
	# 相邻层间距为短边的 15%，窄窗口给选中环留出空间。
	var diameter := minf(ComponentThemeScript.SRPG_NODE_SIZE, floorf(minf(size.x, size.y) * 0.13))
	for entry: Dictionary in _entries.values():
		var button: SrpgButton = entry["button"]
		button.position = _node_position(entry["node"]) - Vector2.ONE * diameter * 0.5
		button.size = Vector2.ONE * diameter
	queue_redraw()


func get_link_endpoints(link: Dictionary) -> PackedVector2Array:
	var from_id := str(link.get("from", ""))
	var to_id := str(link.get("to", ""))
	if not _entries.has(from_id) or not _entries.has(to_id):
		return PackedVector2Array()
	return PackedVector2Array([get_node_center(from_id), get_node_center(to_id)])


func _draw() -> void:
	var center := _center_pixel()
	var tiers := {}
	for entry: Dictionary in _entries.values():
		var tier := int(entry.node.get("tier", 0))
		if tier > 0 and not tiers.has(tier):
			tiers[tier] = true
			var distance := center.distance_to(_node_position(entry.node))
			if distance > 1.0:
				draw_arc(center, distance, PI * 1.07, PI * 1.93, 96, Color(UIThemeScript.SRPG_DARK_GOLD, 0.26), 1.0, true)
	for value: Variant in links:
		if not value is Dictionary:
			continue
		var endpoints := get_link_endpoints(value)
		if endpoints.size() != 2:
			continue
		var from_point := endpoints[0]
		var to_point := endpoints[1]
		var color := Color(UIThemeScript.SRPG_PARCHMENT, 0.38)
		var to_node: Dictionary = _entries[str(value.get("to", ""))]["node"]
		if str(to_node.get("state", "locked")) == "unlocked":
			color = _accent
		elif str(to_node.get("state", "locked")) == "available":
			color = UIThemeScript.SRPG_LEY_BLUE
		var highlighted := _path.has(str(value.get("from", ""))) and _path.has(str(value.get("to", "")))
		if highlighted:
			color = Color("ffda73")
		var width := 3.5 if highlighted else 2.0
		if str(value.get("kind", "line")) == "arc":
			var radius := center.distance_to(from_point)
			var start := (from_point - center).angle()
			var end := (to_point - center).angle()
			while end - start > PI:
				end -= TAU
			while end - start < -PI:
				end += TAU
			if radius > 1.0:
				draw_arc(center, radius, start, end, 32, color, width, true)
		else:
			var target := str(value.get("to", ""))
			if _activations.has(target):
				var progress: float = _activations[target].line
				draw_line(from_point, to_point, Color(UIThemeScript.SRPG_PARCHMENT, 0.28), 2.0, true)
				var inset: Vector2 = from_point.direction_to(to_point) * _entries[target].button.size.x * 0.5
				from_point += inset
				to_point = from_point.lerp(to_point - inset, progress)
				if progress < 1.0:
					draw_circle(to_point, 4.0, UIThemeScript.SRPG_BONE, true, -1.0, true)
			if highlighted:
				draw_line(from_point, to_point, Color(color, 0.2), 9.0, true)
			draw_line(from_point, to_point, color, width, true)
