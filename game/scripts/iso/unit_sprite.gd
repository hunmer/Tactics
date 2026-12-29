## iso/unit_sprite.gd — 真实 3D 等距单位立绘、HP 条与头顶文本
##
## 保留 UnitSprite3D 类名及 setup/update_state/move_along_path/fade_alpha API。
## 立绘、HP 与 Label3D 均进入深度缓冲，统一使用 Camera3D 投影。
## 角色图集优先于职业默认图集，移动使用三向循环。
class_name UnitSprite3D
extends Node3D

signal position_changed

const IsoProjection = preload("res://scripts/iso/iso_projection_3d.gd")
const BattleSky = preload("res://scripts/iso/battle_sky.gd")
const Riding = preload("res://scripts/characters/riding_frames.gd")
const Sheet = preload("res://scripts/characters/free_character_sheet.gd")
const Animator = preload("res://scripts/characters/free_character_animator.gd")
const StatusFx = preload("res://scripts/iso/unit_status_fx.gd")
const YAW_EPSILON := 0.001
const SHORT_ATTACK_TIMELINE := [0, 0, 1, 1, 2, 2, 3, 3, 3, 4, 4, 4, 5, 5, 5, 5]

var unit: Dictionary
var portrait: Sprite3D
var show_profession_icon := false:
	set(value):
		if show_profession_icon != value:
			show_profession_icon = value
			_refresh_status_badges()
## 战场本体受光，演出代理和血条仍保持原有亮度。
var portrait_receives_battle_light := false
var battle_sun: DirectionalLight3D
var battle_moon: DirectionalLight3D
var _moon_highlight: ShaderMaterial
var _moon_frame := Rect2()
var battle_sky: BattleSky
var _board: IsoBoard
var _battle_foot_shadow: Sprite3D
var _hp_bar: Sprite3D
var _name_label: Label3D
var _hp_bar_y: float = 0.06
var _head_y: float = _VISIBLE_TOP_FALLBACK
var _pointer_hovered := false
var _outlined := false
var _hover_outline: Sprite3D
var _outline_source: Texture2D
var _outline_region := Rect2()
var _hover_marker: Node3D
var _hover_material: StandardMaterial3D
var _hover_phase := 0.0
var _attack_preview_active := false
var _attack_preview_phase := 0.0
var show_low_hp_pulse := false
var _low_hp := false
var _low_hp_phase := 0.0
## 上次头顶锚点的立绘签名；换姿态后只更新伤害数字和指针位置。
var _hp_bar_y_key := ""
## 常驻血条默认显示，编辑器中的单位预览可以关闭。
var hold_death_visual := false
var _persistent_bar_visible := true
var hide_bar_for_dialogue := false:
	set(value):
		hide_bar_for_dialogue = value
		if _hp_bar != null:
			_refresh_hp_bar()
var _level_fn: Callable = Callable()
var stair_profiles: Dictionary = {}
var _stair_camera_offset_y := 0.0
# 沉浸舞台模式：独立 SubViewport 相机（纯演出代理）。
var _stage_camera: Camera3D = null
var _stage_visual_facing := Vector3.ZERO
var _character_id: StringName
var _animator: FreeCharacterAnimator
# P3 自定义角色素材：StudioUnitVisual.resolve_frame 的结果（texture/atlas/
# frame_width/frame_height/cols/frame_count/scale/anchor/actions）。setup 前注入；
# 非空时立绘走自定义帧（无动画器），缺失/失败时不注入 → 安全走内置图集路径。
# anchor（render.pivot 解析出的帧内锚点像素）落在单位原点；actions 为声明的
# 动作帧（未声明的姿态回落帧 0，run 按 fps 轮播）。
var _studio_frame: Dictionary = {}
const MAP_MOUNT_SCALE := 1.2
const WeaponVisual = preload("res://scripts/iso/weapon_visual.gd")
var weapon_chapter: Dictionary = {}
var show_idle_weapon := true
var _weapon_key := ""
var _directional_action := "idle_front"
var _held: WeaponVisual
var _attack_frame := 0
var _dodge_frame := 0
var _throw_frame := 0
var _studio_throw_frames := PackedInt32Array()
var _studio_dodge_frames := PackedInt32Array()
var _attack_has_aim := false
var _native_pixel_size := 0.0
var _studio_loop_elapsed := 0.0
var _lower_staff := false
var _studio_eight_way := false
var _studio_run_directional := false
var _studio_hurt_faces_left := false
var _pose: StringName = CharacterSheet.POSE_IDLE
var _has_diagonal_atlas := false
var _diagonal_clip := Vector3i.ZERO
var _idle_frames: SpriteFrames
var _mount := ""
var _switch_mount := ""
var _switch_time := 0.0
var _fall_index := 0
var _ride_gait := -1
var flying_over_obstacle := false
var _ride_direction := 0
var _pose_elapsed := 0.0
var _hurt_hold := 0.0
const SWITCH_SECONDS := 0.60
const STEP_SECONDS := 0.18
## 城镇飞行立绘须后于水面波光（1）和瀑布白沫（2）绘制。
const FLIGHT_RENDER_PRIORITY := 3
var strolling := false
var _run_sample := Vector3.INF
var _diagonal_cell := -1
# 世界空间朝向（水平），由相机投影解析成屏幕朝向。
var _facing_world := Vector3(0.0, 0.0, 1.0)
var _last_camera_yaw := 1.0e20
var _last_map_perspective := false
# 头顶状态图标行（buff/debuff → StatusIcons 图标 + 剩余回合数字）。
var _status_badges: UnitStatusBadges = null
var _status_effects := {}

const FACTION_COLOR := {
	player = Color(0.376, 0.647, 0.980),
	enemy = Color(0.973, 0.443, 0.443),
	ally = Color(0.290, 0.867, 0.502),
	other = Color(0.984, 0.749, 0.141),
}
const FACTION_NAME := {
	player = "我方",
	enemy = "敌方",
	ally = "友军",
	other = "中立",
}
const _HP_BAR_W := 18
const _HP_BAR_H := 2
const _HP_BAR_OPACITY := 0.65
const _HP_BAR_TRACK := Color(0.07, 0.07, 0.07)
## 血条与"可见头顶"的间距（像素，32px=1 世界单位）。血条 Y 不再用整张画布高度
## 定位，而是按立绘 alpha 实际可见范围计算。
const _HP_BAR_GAP_PX := 8.0
## 立绘 alpha 扫描阈值（0-255）：低于此视为透明留白/压缩噪声。
const _VISIBLE_ALPHA_MIN := 13
## 无立绘/扫描失败时的头顶兜底高度（世界单位）。
const _VISIBLE_TOP_FALLBACK := 1.0
const _LABEL_Y := 66.0
const _FOOT_SHADOW_LIFT := 0.012

static var _hp_bar_textures: Dictionary = {}
static var _foot_shadow_texture: GradientTexture2D

func _notification(what: int) -> void:
	if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED:
		position_changed.emit()


func _enter_tree() -> void:
	add_to_group("building_occlusion_units")


func setup(p_unit: Dictionary, board: IsoBoard, p_level_fn := Callable()) -> void:
	unit = p_unit
	_board = board
	_level_fn = p_level_fn
	_build_visual()
	if portrait != null:
		_battle_foot_shadow = _add_foot_shadow(IsoProjection.GRID_STEP * 0.8)

## 沉浸舞台代理初始化：坐标走 IsoProjection.grid_to_world(level 0)，
## 相机取舞台 SubViewport 的独立相机；unit 为舞台持有的深拷贝，不写回真实数据。
func setup_stage(p_unit: Dictionary, p_camera: Camera3D, visual_facing := Vector3.ZERO, chapter: Dictionary = {}) -> void:
	unit = p_unit
	_stage_camera = p_camera
	_stage_visual_facing = visual_facing
	_board = null
	_build_visual()
	if portrait != null:
		var shadow := _add_foot_shadow(0.95)
		shadow.scale.y = 0.8
		if (portrait.texture.get_size() == Vector2(64, 64) or is_riding()):
			_equip_weapon(chapter)
			if _held != null:
				_sync_held_weapon()


func _refresh_map_weapon() -> void:
	if _board == null or not show_idle_weapon or portrait == null or portrait.texture == null:
		return
	if portrait.texture.get_size() != Vector2(64, 64) and not is_riding():
		return
	# 换装、换武器和回溯均可能保留原节点。只有外观变化才重新解析快照与纹理。
	var key := "%s:%s:%s" % [_character_id, _mount, WeaponVisual.weapon_id(unit)]
	if key == _weapon_key:
		return
	_weapon_key = key
	if _held != null:
		portrait.remove_child(_held)
		_held.queue_free()
		_held = null
	_equip_weapon(weapon_chapter)
	if _held != null:
		_sync_held_weapon()


func _sync_held_weapon() -> void:
	var face_left := _stage_camera != null and _pose == CharacterSheet.POSE_IDLE and portrait.flip_h
	if _board != null and not _switch_mount.is_empty():
		_held.sync(portrait, &"hidden", 0)
	elif (_pose in [CharacterSheet.POSE_IDLE, CharacterSheet.POSE_RUN] and _studio_eight_way
			and unit.get("assetId") == &"unit_imperial_cavalry" and _held.equipment.kind == "lance"):
		_held.sync(portrait, _pose, 0, "", "cavalry_" + _directional_action)
	elif _pose == CharacterSheet.POSE_RUN and _ride_gait in [0, 1]:
		_held.sync(portrait, _pose, 0, _mount, "gallop" if _ride_gait == 1 else "ride", _ride_direction)
	elif _board != null and _pose == CharacterSheet.POSE_RUN:
		var camera := _active_camera()
		var delta := _map_direction(camera, _facing_world) if _last_map_perspective else CharacterSheet.facing_screen_delta(camera, global_position, _facing_world)
		# 武器与身体共用镜像，挂点按未翻转的源帧计算。
		if portrait.flip_h:
			delta.x = -delta.x
		_held.sync(portrait, _pose, 0, _mount, "back", Riding.direction(delta))
	elif _pose in [CharacterSheet.POSE_IDLE, CharacterSheet.POSE_RUN] and _ride_gait >= 0:
		_held.sync(portrait, _pose, 0, _mount, "ride", _ride_direction)
	elif (_pose == CharacterSheet.POSE_IDLE and _animator != null
			and portrait.texture is AtlasTexture and Sheet.layered(_character_id)):
		# 换装待机是独立的六帧横条，直接取身体当前列。
		var strip := portrait.texture as AtlasTexture
		var column := int(strip.region.position.x / strip.region.size.x)
		_held.sync(portrait, _pose, column, "", _directional_action, 0, face_left)
	else:
		_held.sync(portrait, _pose, _attack_frame, _mount, "", 0, face_left)


func _equip_weapon(chapter: Dictionary) -> void:
	var equipment := WeaponVisual.resolve(unit, chapter)
	if not equipment.is_empty():
		_held = WeaponVisual.new()
		_held.setup(equipment, portrait)
		var frames: PackedInt32Array = _studio_frame.get("actions", {}).get("attack", {}).get("frames", PackedInt32Array())
		if frames.size() == 6 and _studio_frame.get("cols", 0) == 6:
			_held.bind_archer(String(unit.get("assetId", "")))


func _add_foot_shadow(diameter: float) -> Sprite3D:
	if _foot_shadow_texture == null:
		var gradient := Gradient.new()
		gradient.colors = PackedColorArray([Color(0.04, 0.05, 0.03, 0.55), Color(0.04, 0.05, 0.03, 0.0)])
		_foot_shadow_texture = GradientTexture2D.new()
		_foot_shadow_texture.gradient = gradient
		_foot_shadow_texture.fill = GradientTexture2D.FILL_RADIAL
		_foot_shadow_texture.fill_from = Vector2(0.5, 0.5)
		_foot_shadow_texture.fill_to = Vector2(1.0, 0.5)
	var shadow := Sprite3D.new()
	shadow.name = "FootShadow"
	shadow.texture = _foot_shadow_texture
	shadow.pixel_size = diameter / float(_foot_shadow_texture.get_width())
	shadow.rotation.x = -PI * 0.5
	shadow.position.y = _FOOT_SHADOW_LIFT
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.render_priority = -1
	add_child(shadow)
	return shadow


func _sync_battle_foot_shadow() -> void:
	if _battle_foot_shadow == null or not _level_fn.is_valid():
		return
	# 跨高低格移动时，角色高度会插值，阴影仍落在脚下地块顶面。
	var cell := IsoProjection.world_to_grid(global_position)
	var surface_y := _b2_cell_world(cell).y + _FOOT_SHADOW_LIFT
	if stair_profiles.has(cell):
		surface_y = global_position.y + _FOOT_SHADOW_LIFT
	if not is_equal_approx(_battle_foot_shadow.global_position.y, surface_y):
		_battle_foot_shadow.global_position.y = surface_y

func _b2_cell_world(pos: Vector2i) -> Vector3:
	var lvl := float(_level_fn.call(pos.x, pos.y)) if _level_fn.is_valid() else 0.0
	return IsoProjection.grid_to_world(pos, lvl)

func setup_placed(placed: Dictionary, board: IsoBoard) -> void:
	var stats: Dictionary = placed.get(&"stats", {})
	var adapted := {
		id = placed.get(&"id"),
		classId = placed.get(&"classId"),
		characterId = placed.get(&"characterId", &""),
		mountId = placed.get(&"mountId", ""),
		jobOutfit = placed.get(&"jobOutfit", false),
		faction = placed.get(&"faction"),
		stats = stats,
		hp = placed.get(&"currentHp", stats.get(&"hp", 1)),
		position = Vector2i(int(placed.get(&"cellX", 0)), int(placed.get(&"cellY", 0))),
		hasActed = false,
		isDead = false,
	}
	if placed.has("outfitId"):
		adapted.outfitId = placed.outfitId
	setup(adapted, board)

func _configure_billboard(sprite: SpriteBase3D) -> void:
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.shaded = false


func _configure_studio_normal_material() -> void:
	if portrait == null:
		return
	var albedo_atlas: Variant = _studio_frame.get("albedo_atlas")
	var normal_atlas: Variant = _studio_frame.get("normal_atlas")
	if not (albedo_atlas is Texture2D and normal_atlas is Texture2D):
		return
	var material := StandardMaterial3D.new()
	material.albedo_texture = albedo_atlas
	material.normal_enabled = true
	material.normal_texture = normal_atlas
	material.normal_scale = 1.0
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if portrait.shaded else BaseMaterial3D.SHADING_MODE_UNSHADED
	material.metallic_specular = 0.0
	material.roughness = 1.0
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.alpha_scissor_threshold = 0.1
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	# Sprite3D already supplies atlas UVs for the current AtlasTexture region.
	portrait.material_override = material


## 注入自定义角色立绘帧（必须在 setup/setup_world/setup_stage 之前调用）：
## frame = StudioUnitVisual.resolve_frame(...) 的成功结果。空字典 = 不注入。
## 有动作声明时使用其 run/attack 帧序，其他姿态沿用代表帧。
func set_studio_frame(frame: Dictionary) -> void:
	_studio_frame = frame if frame.get("texture", null) is Texture2D else {}
	var actions: Dictionary = _studio_frame.get("actions", {})
	_studio_throw_frames = actions.get("throw", {}).get("frames", PackedInt32Array())
	_studio_dodge_frames = actions.get("dodge_back", {}).get("frames", PackedInt32Array())
	_studio_eight_way = actions.has_all(["idle_se", "idle_ne"])
	_studio_run_directional = actions.has_all(["run_left", "run_up", "run_down"])
	# 六列战斗图集的第 0 帧与侧身待机同朝左，其他八向图集沿用朝右原帧。
	var hurt: PackedInt32Array = actions.get("hurt", {}).get("frames", PackedInt32Array())
	var idle_left: PackedInt32Array = actions.get("idle_left", {}).get("frames", PackedInt32Array())
	_studio_hurt_faces_left = (_studio_frame.get("cols", 1) == 6
		and not hurt.is_empty() and hurt[0] == 0
		and not idle_left.is_empty() and idle_left[0] == 84)

func copy_battle_visual(original: UnitSprite3D) -> void:
	if not original._studio_frame.is_empty():
		var visual := original._studio_frame.duplicate()
		# The stage must not advance the board portrait's mutable atlas region.
		if visual.texture is AtlasTexture:
			visual.texture = visual.texture.duplicate()
		set_studio_frame(visual)


func refresh_outfit(animate_switch := false) -> void:
	if _animator == null:
		return
	var look := Sheet.look_for_unit(unit)
	var mount := Riding.selected(unit)
	var old_mount := _mount
	var switching := not _switch_mount.is_empty()
	_switch_mount = ""
	if animate_switch and mount != old_mount and _pose == CharacterSheet.POSE_IDLE:
		_switch_mount = old_mount if mount.is_empty() else mount
		_switch_time = 0.0
	if look == _character_id and mount == _mount:
		_refresh_map_weapon()
		if switching:
			_refresh_pose_texture()
		return
	_mount = mount
	# 换装沿用当前动作、朝向和步频。set_character 会清空移动计时。
	_character_id = look
	_animator.character_id = look
	_diagonal_cell = -1
	_has_diagonal_atlas = CharacterSheet.has_diagonal_atlas(_character_id)
	_refresh_pose_texture()
	_refresh_map_weapon()
	if _held != null:
		_sync_held_weapon()


func _build_visual() -> void:
	_mount = Riding.selected(unit)
	_character_id = Sheet.look_for_unit(unit)
	if not _studio_frame.is_empty():
		# 自定义角色按当前姿态初始化，未声明动作时使用帧 0。显示高度对齐内置
		# 64px 帧语义（frame_height 归一到内置 FRAME_HEIGHT 的世界高度）。
		var fh := maxi(1, int(_studio_frame.get("frame_height", Sheet.FRAME_HEIGHT)))
		var fw := maxi(1, int(_studio_frame.get("frame_width", fh)))
		var anchor: Vector2 = _studio_frame.get("anchor", Vector2(float(fw) * 0.5, float(fh) - 1.0))
		portrait = Sprite3D.new()
		portrait.texture = _studio_frame["texture"]
		if _studio_eight_way:
			_refresh_pose_texture()
		else:
			_apply_studio_pose_frame()
		portrait.pixel_size = Sheet.pixel_size() * float(Sheet.FRAME_HEIGHT) / float(fh) \
				* float(_studio_frame.get("scale", 1.0))
		if _board != null and unit.get("assetId") in [&"unit_imperial_cavalry", &"unit_wyvern_rider"]:
			portrait.pixel_size *= MAP_MOUNT_SCALE
		# 锚点像素（render.pivot/pivot_space 解析）落在单位原点：
		# position = (anchor - frame/2) * pixel_size。
		# 默认 anchor = (fw/2, fh-1)，与内置 foot_anchor [w/2, h-1] 数值一致
		# （fh=64 时 position.y = (h/2-1)*ps，与内置公式完全对齐）。
		portrait.position = Vector3(
			(anchor.x - float(fw) * 0.5) * portrait.pixel_size,
			(anchor.y - float(fh) * 0.5) * portrait.pixel_size, 0.0)
		_configure_billboard(portrait)
		portrait.shaded = portrait_receives_battle_light and _stage_camera == null
		_configure_studio_normal_material()
		add_child(portrait)
		_head_y = _visible_top_world() + _HP_BAR_GAP_PX / 32.0
	elif Sheet.sheet_exists(_character_id):
		_animator = Animator.new(_character_id)
		_has_diagonal_atlas = CharacterSheet.has_diagonal_atlas(_character_id)
		portrait = Sprite3D.new()
		portrait.texture = CharacterSheet.character_frame(_character_id, CharacterSheet.FRAME_FRONT)
		portrait.pixel_size = Sheet.pixel_size()
		portrait.position.y = Sheet.foot_offset().y * portrait.pixel_size
		if _mount != "":
			_start_ride(Vector2.DOWN)
		_configure_billboard(portrait)
		portrait.shaded = portrait_receives_battle_light and _stage_camera == null
		add_child(portrait)
		_head_y = _visible_top_world() + _HP_BAR_GAP_PX / 32.0
	else:
		var texture := ProfessionVisual.static_texture(unit.get(&"classId", &""))
		if texture != null:
			portrait = Sprite3D.new()
			portrait.texture = texture
			portrait.pixel_size = Sheet.pixel_size() * Sheet.FRAME_HEIGHT / float(texture.get_height())
			var bottom := texture.get_image().get_used_rect().end.y
			portrait.position.y = (bottom - texture.get_height() * 0.5) * portrait.pixel_size
			_configure_billboard(portrait)
			portrait.shaded = portrait_receives_battle_light and _stage_camera == null
			add_child(portrait)
			_head_y = _visible_top_world() + _HP_BAR_GAP_PX / 32.0
	if portrait != null:
		_native_pixel_size = Sheet.pixel_size() if _ride_gait >= 0 else portrait.pixel_size
	_hp_bar = Sprite3D.new()
	_hp_bar.pixel_size = 1.0 / 32.0
	_hp_bar.position = Vector3(0.0, _hp_bar_y, 0.0)
	_hp_bar.offset.y = -4.0
	_configure_billboard(_hp_bar)
	_hp_bar.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	_hp_bar.no_depth_test = true
	_hp_bar.render_priority = 2
	add_child(_hp_bar)
	if unit.get("critical", false) or unit.get(&"reinforcement", false):
		var mark := Sprite3D.new()
		if unit.get("critical", false):
			mark.name = "CriticalMark"
			mark.texture = preload("res://addons/at-icons/control/shield.svg")
		else:
			mark.name = "ReinforcementMark"
			mark.texture = preload("res://assets/markers/reinforcement.svg")
		_configure_billboard(mark)
		mark.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		mark.no_depth_test = true
		mark.render_priority = 3
		const MARK_SCALE := 0.6
		mark.pixel_size = _hp_bar.pixel_size * MARK_SCALE
		mark.offset = (_hp_bar.offset + Vector2(-14, 0)) / MARK_SCALE
		_hp_bar.add_child(mark)
	_name_label = Label3D.new()
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.no_depth_test = false
	_name_label.pixel_size = 1.0 / 32.0
	_name_label.font_size = 12
	_name_label.outline_size = 3
	_name_label.outline_modulate = Color.BLACK
	_name_label.position = Vector3(0.0, _LABEL_Y / 32.0, 0.0)
	# 任务要求隐藏头顶名称标签：节点保留（update_state 仍写文本以兼容外部调用），仅不渲染。
	_name_label.visible = false
	add_child(_name_label)
	_status_badges = UnitStatusBadges.new()
	_status_badges.name = "StatusBadges"
	add_child(_status_badges)
	_sync_status_badges_anchor()
	update_state()

## 立绘"可见头顶"的世界高度：从贴图顶部向下找第一行有效 alpha，
## 透明留白不计入高度。
func _visible_top_world() -> float:
	if portrait == null or portrait.texture == null:
		return _VISIBLE_TOP_FALLBACK
	var tex := portrait.texture as Texture2D
	var image: Image = null
	var region := Rect2i(Vector2i.ZERO, Vector2i(tex.get_width(), tex.get_height()))
	if tex is AtlasTexture:
		# Sprite3D 把 AtlasTexture 的 region 当作整张四边形绘制，头顶行需换算回大图坐标。
		var atlas_tex := tex as AtlasTexture
		if atlas_tex.atlas == null:
			return _VISIBLE_TOP_FALLBACK
		image = CharacterSheet.source_pixels(atlas_tex.atlas)
		region = Rect2i(atlas_tex.region)
	else:
		image = CharacterSheet.source_pixels(tex)
	if image == null or image.is_empty() or region.size.x <= 0 or region.size.y <= 0:
		return _VISIBLE_TOP_FALLBACK
	var tex_h := tex.get_height()
	# 行优先向下扫，行内隔 2px 采样即够定位头顶行。
	for y in range(region.position.y, region.end.y):
		var x := region.position.x
		while x < region.end.x:
			if image.get_pixel(x, y).a8 > _VISIBLE_ALPHA_MIN:
				var local_y := float(y - region.position.y)
				return portrait.position.y + (tex_h * 0.5 - local_y + portrait.offset.y) * portrait.pixel_size
			x += 2
	return _VISIBLE_TOP_FALLBACK

## 将当前血量和空槽合在一张纹理中，避免叠放的底条盖住阵营色。
static func _hp_bar_texture(fill_width: int, faction_color: Color) -> Texture2D:
	var textures: Dictionary = _hp_bar_textures.get_or_add(faction_color, {})
	if not textures.has(fill_width):
		var image := Image.create(_HP_BAR_W, _HP_BAR_H, false, Image.FORMAT_RGBA8)
		image.fill(Color(_HP_BAR_TRACK, faction_color.a))
		if fill_width > 0:
			image.fill_rect(Rect2i(0, 0, fill_width, _HP_BAR_H), faction_color)
		textures[fill_width] = ImageTexture.create_from_image(image)
	return textures[fill_width]

func _build_name_label(u: Dictionary) -> String:
	var faction_key: StringName = u[&"faction"]
	var faction_text: String = FACTION_NAME.get(faction_key, "")
	var prof_name: String = ProfessionData.profession_name(u[&"classId"])
	var lv: int = int(u.get(&"level", 1))
	return "%s · %s Lv.%d" % [faction_text, prof_name, lv]

func _process(delta: float) -> void:
	_sync_battle_foot_shadow()
	_refresh_hp_bar_y()
	_track_camera_yaw()
	var pose_delta := delta
	if _run_sample.is_finite():
		# 自由移动按水平路程推进。每格切换 tween 时不计入停顿或高度差。
		var travel := global_position - _run_sample
		pose_delta = Vector2(travel.x, travel.z).length() / IsoProjection.GRID_STEP * STEP_SECONDS
		_run_sample = global_position
	if not _switch_mount.is_empty():
		_switch_time += delta
		if _switch_time >= SWITCH_SECONDS:
			_switch_mount = ""
		_refresh_pose_texture()
	elif _pose == &"raise_staff":
		var action: Dictionary = _studio_frame.actions.raise_staff
		_pose_elapsed = clampf(_pose_elapsed + (-delta * 2.0 if _lower_staff else delta), 0.0, (action.frames.size() - 1) / action.fps)
		if _lower_staff and _pose_elapsed <= 0.0:
			set_pose(&"idle")
		else:
			_apply_studio_frame_index(action.frames[roundi(_pose_elapsed * action.fps)])
	elif _ride_gait >= 0:
		_pose_elapsed += pose_delta
		_apply_ride_frame()
	elif _diagonal_clip.y > 0:
		_pose_elapsed += pose_delta
		_apply_diagonal_frame()
	elif _idle_frames != null:
		_pose_elapsed += pose_delta
		_apply_idle_frame()
	elif _pose == CharacterSheet.POSE_RUN:
		if _animator != null:
			if _animator.advance(pose_delta):
				portrait.texture = _animator.current_texture()
		else:
			_advance_studio_loop(pose_delta)
	elif (_studio_eight_way or strolling or _last_map_perspective) and _pose == CharacterSheet.POSE_IDLE and not _studio_frame.is_empty():
		_advance_studio_loop(delta)
	if portrait != null:
		if _low_hp:
			_low_hp_phase = fmod(_low_hp_phase + delta * TAU / 1.6, TAU)
		var tint := _portrait_tint(portrait.modulate.a)
		if _attack_preview_active and not bool(unit.get(&"isDead", false)):
			_attack_preview_phase += delta * TAU * 4.0
			var pulse := 0.52 + 0.24 * sin(_attack_preview_phase)
			tint.g *= pulse
			tint.b *= pulse
		portrait.modulate = tint
		_sync_moonlight()
	if _held != null:
		_sync_held_weapon()
	if _hover_outline != null and _hover_outline.visible:
		_sync_hover_outline()
	if _hover_marker != null and _hover_marker.visible:
		_hover_phase += delta * TAU
		# 指针跳动基准锚在有状态图标时抬到状态行上方，指针不遮挡图标/数字。
		_hover_marker.position.y = _hover_anchor_y() + 0.32 + sin(_hover_phase) * 0.06
		var camera := _active_camera()
		if camera != null:
			_hover_marker.rotation.y = camera.global_rotation.y
		if bool(unit.get(&"isDead", false)):
			_hover_marker.visible = false


## 只叠加在战场立绘上。受击闪白临时接管 overlay，结束后恢复原材质。
func _sync_moonlight() -> void:
	if portrait.material_overlay != null and portrait.material_overlay != _moon_highlight:
		return
	if not portrait.shaded or not is_instance_valid(battle_moon) or not battle_moon.is_visible_in_tree() or portrait.texture == null:
		if portrait.material_overlay != null:
			portrait.material_overlay = null
		return
	if _moon_highlight == null:
		_moon_highlight = ShaderMaterial.new()
		_moon_highlight.shader = preload("res://shaders/unit_moonlight.gdshader")
		_moon_highlight.set_shader_parameter("to_moon", battle_moon.global_basis.z)
	if portrait.material_overlay == null:
		portrait.material_overlay = _moon_highlight
	var light := Color(battle_moon.light_color, battle_moon.light_energy)
	if _moon_highlight.get_shader_parameter("moonlight") != light:
		_moon_highlight.set_shader_parameter("moonlight", light)
	var tex := portrait.texture
	var rect: Rect2 = tex.region if tex is AtlasTexture else Rect2(Vector2.ZERO, tex.get_size())
	if _moon_frame != rect:
		_moon_frame = rect
		_moon_highlight.set_shader_parameter("frame_rect", Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y))
	if tex is AtlasTexture:
		tex = tex.atlas
	if _moon_highlight.get_shader_parameter("sheet") != tex:
		_moon_highlight.set_shader_parameter("sheet", tex)


func _portrait_tint(alpha: float) -> Color:
	var base := 0.58 if bool(unit.get(&"hasActed", false)) else 1.0
	if portrait.shaded and is_instance_valid(battle_sun):
		# 为白天的直射光预留高光空间，夜间直射归零时恢复原亮度。
		base *= 1.0 - clampf(battle_sun.light_energy * 0.24, 0.0, 0.15)
	var tint := Color(base, base, base, alpha)
	if battle_sky != null and portrait.shaded and portrait.is_visible_in_tree():
		# 颜色变化弱于地面，避免同已行动的灰度混淆，血条和指针保持原色。
		var shade := battle_sky.portrait_shade(portrait.global_position)
		tint *= Color(1.0 - 0.16 * shade, 1.0 - 0.13 * shade, 1.0 - 0.09 * shade)
	if _low_hp and not _attack_preview_active and not unit.get(&"isDead", false):
		var pulse := 0.65 + 0.35 * cos(_low_hp_phase)
		tint.g *= pulse
		tint.b *= pulse
	return tint


## 攻击预览目标的轻量红色闪烁，与行动灰度叠加。
func set_attack_preview(value: bool) -> void:
	value = value and not bool(unit.get(&"isDead", false))
	if _attack_preview_active == value:
		return
	_attack_preview_active = value
	if _attack_preview_active:
		_attack_preview_phase = 0.0
	elif portrait != null:
		portrait.modulate = _portrait_tint(portrait.modulate.a)


func is_attack_preview_active() -> bool:
	return _attack_preview_active


## 独立绘制轮廓，避免占用受击闪白的 material_overlay。
func set_pointer_hovered(value: bool, keep_outline := false) -> void:
	var alive := not bool(unit.get(&"isDead", false))
	value = value and alive
	if value != _pointer_hovered:
		_pointer_hovered = value
		_refresh_hp_bar()
	var outlined := value or (keep_outline and alive)
	if outlined == _outlined:
		return
	_outlined = outlined
	if not outlined or portrait == null:
		if _hover_outline != null:
			_hover_outline.hide()
		return
	if _hover_outline == null:
		_hover_outline = Sprite3D.new()
		_hover_outline.name = "HoverOutline"
		_hover_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_configure_billboard(_hover_outline)
		portrait.add_child(_hover_outline)
	_sync_hover_outline()
	_hover_outline.show()


func _sync_hover_outline() -> void:
	_hover_outline.pixel_size = portrait.pixel_size
	_hover_outline.flip_h = portrait.flip_h
	_hover_outline.offset = portrait.offset
	var tex := portrait.texture
	var region: Rect2 = tex.region if tex is AtlasTexture else Rect2()
	if _outline_source == tex and _outline_region == region:
		return
	_outline_source = tex
	_outline_region = region
	if tex == null:
		_hover_outline.texture = null
		return
	# 工作台角色转向和换帧会原地修改 AtlasTexture.region。
	if not tex.has_meta(&"hover_outlines"):
		tex.set_meta(&"hover_outlines", {})
	var outlines: Dictionary = tex.get_meta(&"hover_outlines")
	if not outlines.has(region):
		var mask := CharacterSheet.frame_mask(tex)
		var radius := maxi(1, roundi(float(tex.get_height()) / Sheet.FRAME_HEIGHT))
		var pad := Vector2i.ONE * radius
		var area := Rect2i(Vector2i.ZERO, mask.get_size())
		var ink := Image.create_empty(mask.get_width(), mask.get_height(), false, Image.FORMAT_RGBA8)
		var edge := Image.create_empty(mask.get_width() + 2 * radius, mask.get_height() + 2 * radius, false, Image.FORMAT_RGBA8)
		ink.fill(Color("ffdf48"))
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if x != 0 or y != 0:
					edge.blit_rect_mask(ink, mask, area, pad + Vector2i(x, y))
		ink.fill(Color.TRANSPARENT)
		edge.blit_rect_mask(ink, mask, area, pad)
		outlines[region] = ImageTexture.create_from_image(edge)
	_hover_outline.texture = outlines[region]


## 复用体素路径箭头，立起后尖端朝下；只在第一次悬浮时创建。
func set_hovered(value: bool, attack_target := false) -> void:
	value = value and not bool(unit.get(&"isDead", false))
	if not value:
		if _hover_marker != null:
			_hover_marker.visible = false
		return
	if _hover_marker == null:
		_hover_marker = Node3D.new()
		_hover_marker.name = "HoverPointer"
		_hover_marker.visible = false
		add_child(_hover_marker)
		var arrow := MeshInstance3D.new()
		arrow.mesh = preload("res://assets/markers/path_marker.obj")
		arrow.rotation.x = -PI * 0.5
		arrow.scale = Vector3.ONE * 0.16
		arrow.position = -(arrow.transform.basis * arrow.mesh.get_aabb().get_center())
		_hover_material = StandardMaterial3D.new()
		_hover_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_hover_material.no_depth_test = true
		_hover_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		arrow.material_override = _hover_material
		arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_hover_marker.add_child(arrow)
	if not _hover_marker.visible:
		_hover_phase = 0.0
		_hover_marker.position.y = _hover_anchor_y() + 0.32
	_hover_material.albedo_color = FACTION_COLOR[&"enemy"] if attack_target else Color(1.0, 0.82, 0.2)
	_hover_marker.visible = true


## 按立绘在屏幕上的真实矩形拾取，角色身体上方也能悬浮命中。
func hit_test_screen(screen_pos: Vector2) -> bool:
	var camera := _active_camera()
	if camera == null or portrait == null or not visible or bool(unit.get(&"isDead", false)):
		return false
	if camera.is_position_behind(global_position):
		return false
	var feet := camera.unproject_position(global_position)
	var head := camera.unproject_position(global_position + Vector3.UP * _head_y)
	var height := absf(feet.y - head.y)
	var half_width := maxf(height * 0.3, 8.0)
	return Rect2(Vector2(feet.x - half_width, head.y), Vector2(half_width * 2.0, height + 4.0)).has_point(screen_pos)


## 切换投影时即使相机没有旋转，也要重选移动和待机动画。
func _track_camera_yaw() -> void:
	if _animator == null and _studio_frame.is_empty():
		return
	var locomotion := _pose == CharacterSheet.POSE_RUN or _pose == CharacterSheet.POSE_IDLE
	if not _has_diagonal_atlas and not locomotion:
		return
	var camera := _active_camera()
	if camera == null:
		return
	var yaw: float = camera.rotation.y
	var projection_changed: bool = locomotion and _last_map_perspective != (camera.get(&"map_perspective") == true)
	if absf(yaw - _last_camera_yaw) < YAW_EPSILON and not projection_changed:
		return
	_last_camera_yaw = yaw
	_refresh_pose_texture()


func _active_camera() -> Camera3D:
	if _stage_camera != null and is_instance_valid(_stage_camera):
		return _stage_camera
	if _board != null:
		return _board.camera
	return null


## 立绘签名（贴图 id + pixel_size + position.y）变化时重算可见头顶。
func _refresh_hp_bar_y() -> void:
	if portrait == null or portrait.texture == null:
		return
	var key := "%s:%.6f:%.6f" % [
		portrait.texture.get_instance_id(),
		portrait.pixel_size,
		portrait.position.y,
	]
	if key == _hp_bar_y_key:
		return
	_hp_bar_y_key = key
	_head_y = _visible_top_world() + _HP_BAR_GAP_PX / 32.0
	_sync_status_badges_anchor()


## 头顶姿态变化（换帧/换立绘）重算 _head_y 后，状态行锚点跟随头顶。
func _sync_status_badges_anchor() -> void:
	if _status_badges != null:
		_status_badges.position.y = _status_badges.anchor_y(_head_y)


## hover 指针参考高度：头顶有图标时抬到图标行上方。
func _hover_anchor_y() -> float:
	if _status_badges != null:
		return _status_badges.top_world_y(_head_y)
	return _head_y

func play_support_heart(speed: float) -> void:
	var previous := get_node_or_null("SupportHeart")
	if previous != null:
		previous.free()
	var heart := AnimatedSprite3D.new()
	heart.name = "SupportHeart"
	heart.sprite_frames = preload("res://assets/fx/emote_heart/emote-heart.tres")
	heart.pixel_size = UnitStatusBadges.PIXEL_SIZE
	heart.position.y = _hover_anchor_y()
	heart.offset.y = 26 # 单帧 56×64，锚点 (28, 58)。
	_configure_billboard(heart)
	heart.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	heart.no_depth_test = true
	heart.render_priority = UnitStatusBadges.ICON_RENDER_PRIORITY + 1
	heart.speed_scale = speed
	heart.animation_finished.connect(heart.queue_free)
	add_child(heart)
	heart.play()


## 与血条同显隐，剧情演出及转为友军时收起。
func set_recruit_mark(enabled: bool) -> void:
	var mark := _hp_bar.get_node_or_null("RecruitMark") as Sprite3D
	if mark == null and enabled:
		mark = Sprite3D.new()
		mark.name = "RecruitMark"
		mark.texture = preload("res://assets/markers/recruit.svg")
		_configure_billboard(mark)
		mark.no_depth_test = true
		mark.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		mark.render_priority = 3
		mark.pixel_size = _hp_bar.pixel_size * 0.8
		mark.offset.y = 14
		_hp_bar.add_child(mark)
	if mark != null:
		mark.visible = enabled


## 常驻血条显隐开关，恢复时按当前 HP 刷新纹理。
func set_persistent_bar_visible(visible_: bool) -> void:
	_persistent_bar_visible = visible_
	if _hp_bar != null:
		_refresh_hp_bar()


func _refresh_hp_bar() -> void:
	var max_hp := maxi(1, EquipmentData.capacity_hp(unit))
	var hp := clampi(int(unit.get(&"hp", 0)), 0, max_hp)
	# 与战场低血量警报一致，复用血条计算的装备后生命上限。
	_low_hp = show_low_hp_pulse and hp > 0 and hp * 4 <= max_hp
	if not _low_hp:
		_low_hp_phase = 0.0
	_hp_bar.visible = _persistent_bar_visible and not hide_bar_for_dialogue and hp > 0
	if not _hp_bar.visible:
		return
	var width := _HP_BAR_W
	if hp < max_hp:
		width = clampi(roundi(float(hp) / max_hp * _HP_BAR_W), 1, _HP_BAR_W - 1)
	var faction_color: Color = FACTION_COLOR.get(unit.get(&"faction", &"other"), Color.WHITE)
	faction_color.a = 1.0 if _pointer_hovered else _HP_BAR_OPACITY
	_hp_bar.texture = _hp_bar_texture(width, faction_color)

## 常驻血条位于脚底；伤害数字与指针使用独立头顶锚点。
func get_head_y() -> float:
	_refresh_hp_bar_y()
	return _head_y

## 可见身高（世界单位）：脚底原点到可见头顶，不含头顶血条间隙
## （_head_y 已含 _HP_BAR_GAP_PX/32，此处扣除）。取缓存值——签名未变不重扫图像，
## 换帧/换立绘时由 _refresh_hp_bar_y 按签名刷新；含立绘 pixel_size 与节点 Y 缩放。
## 供表现层按角色真实可见尺寸等比缩放特效，勿用整帧高度（会把透明留白也算进去）。
func visible_body_height() -> float:
	_refresh_hp_bar_y()
	return maxf(0.0, (_head_y - _HP_BAR_GAP_PX / 32.0) * maxf(scale.y, 0.0))

func get_bar_y() -> float:
	return _hp_bar_y


func update_state() -> void:
	_refresh_map_weapon()
	if _board != null and (not _status_effects.is_empty() or not unit.get("buffs", []).is_empty()):
		StatusFx.refresh(self, _status_effects, [] if unit.get("isDead", false) else unit.buffs,
			maxf(_head_y - _HP_BAR_GAP_PX / 32.0, 0.1))
	if hold_death_visual and unit.get("isDead", false):
		_refresh_hp_bar()
		return
	if _stage_camera != null or _board != null:
		global_position = _b2_cell_world(unit[&"position"])
	else:
		return
	_sync_battle_foot_shadow()
	_refresh_hp_bar()
	var faction_key: StringName = unit[&"faction"]
	_name_label.modulate = FACTION_COLOR.get(faction_key, Color.WHITE)
	_name_label.text = _build_name_label(unit)
	# ALPHA_CUT_DISCARD 会裁掉半透明像素；存活单位始终不透明，仅用RGB区分已行动。
	_set_children_alpha(1.0)
	# 无立绘单位（classId 无素材的 fallback 路径）没有可灰度对象，跳过而非崩溃。
	if portrait != null:
		portrait.modulate = _portrait_tint(1.0)
	visible = not bool(unit[&"isDead"])
	_refresh_status_badges()


func _refresh_status_badges() -> void:
	if _status_badges != null:
		if bool(unit.get(&"isDead", false)):
			_status_badges.clear()
		else:
			var profession_icon: Texture2D = null
			if show_profession_icon:
				profession_icon = ProfessionVisual.profession_icon(unit[&"classId"])
			_status_badges.refresh(unit.get(&"buffs", []), profession_icon)

func _set_children_alpha(a: float) -> void:
	for c in get_children():
		if c is SpriteBase3D or c is Label3D:
			c.modulate.a = a
	# 状态行是 Node3D 容器，单独联动图标、文字及描边的淡出。
	if _status_badges != null:
		_status_badges.set_alpha(a)

func fade_alpha(a: float) -> void:
	_set_children_alpha(a)

## 记录移动方向并用相机投影选择图集朝向。
func face_movement(target: Vector3) -> void:
	set_facing_world(target - global_position)


func move_along_path(path: Array, on_done: Callable, on_step := Callable(),
		continuous := false, speed_scale := 1.0) -> void:
	if path.is_empty():
		_stair_camera_offset_y = 0.0
		on_done.call()
		return
	var tween := create_tween().set_speed_scale(speed_scale)
	append_path(tween, path, on_step, continuous)
	tween.tween_callback(update_state)
	tween.tween_callback(on_done)


## 只编排移动表现。战斗在落位后刷新状态，避免按旧逻辑坐标回跳。
func append_path(tween: Tween, path: Array, on_step: Callable, continuous := false,
		camera: Camera3D = null, step_seconds := STEP_SECONDS, on_motion := Callable()) -> void:
	_stair_camera_offset_y = 0.0
	# 移动时按屏幕朝向播放循环，结束切回站姿。
	# 自定义 studio 帧同样进入（有 actions 声明时 run 轮播，否则静态）。
	if (_animator != null or not _studio_frame.is_empty()) and not bool(unit.get(&"isDead", false)):
		if continuous and not _run_sample.is_finite():
			_run_sample = global_position
		if not continuous or _pose != CharacterSheet.POSE_RUN:
			set_pose(CharacterSheet.POSE_RUN)
	var previous := IsoProjection.world_to_grid(global_position)
	for cell in path:
		var target := _b2_cell_world(cell)
		tween.tween_callback(func(): face_movement(target))
		var duration := 0.65 if strolling else step_seconds
		var profile: Dictionary = stair_profiles.get(previous, {})
		if (profile.get("down", false) and cell - previous == profile.axis) \
				or (profile.get("up", false) and previous - cell == profile.axis):
			tween.tween_method(_walk_stairs.bind(_b2_cell_world(previous), target), 0.0, 1.0, duration)
		else:
			tween.tween_property(self, "global_position", target, duration)
		if camera != null:
			tween.parallel().tween_property(camera, "focus_position", target, duration)
		if on_motion.is_valid():
			tween.parallel().tween_method(on_motion, 0.0, 1.0, duration)
		previous = cell
		if on_step.is_valid():
			tween.tween_callback(on_step.bind(cell))
	tween.tween_callback(func():
		if not continuous and (_animator != null or not _studio_frame.is_empty()):
			set_pose(CharacterSheet.POSE_IDLE)
	)

func _walk_stairs(t: float, start: Vector3, end: Vector3) -> void:
	var point := start.lerp(end, t)
	# 脚底逐级落在踏面上，镜头沿同一段路的连续坡线移动，抵达格心时偏移归零。
	var tread := roundf(t * 3.0) / 3.0
	_stair_camera_offset_y = (t - tread) * (end.y - start.y)
	point.y = lerpf(start.y, end.y, tread)
	global_position = point


func camera_follow_position() -> Vector3:
	return global_position + Vector3.UP * _stair_camera_offset_y


func get_facing_world() -> Vector3:
	return _facing_world

func set_facing_world(facing_dir: Vector3) -> void:
	var flat := Vector3(facing_dir.x, 0.0, facing_dir.z)
	if flat.length_squared() <= 0.0:
		return
	_facing_world = flat.normalized()
	_refresh_pose_texture()
	# 路径 Tween 在 _process 后转向，渲染前同步新朝向的月光轮廓。
	if _moon_highlight != null:
		_sync_moonlight()
	if _held != null and _pose in [CharacterSheet.POSE_IDLE, CharacterSheet.POSE_RUN]:
		_sync_held_weapon()

## 透视地图移动与待机使用同一朝向，其余姿态优先使用双斜向动画。
## facing_dir 为世界空间水平朝向；省略时保持当前 _facing_world。
func set_pose(pose: StringName, facing_dir := Vector3.INF) -> void:
	_attack_has_aim = false
	if facing_dir != Vector3.INF:
		var flat := Vector3(facing_dir.x, 0.0, facing_dir.z)
		if flat.length_squared() > 0.0:
			_facing_world = flat.normalized()
			_attack_has_aim = pose == CharacterSheet.POSE_ATTACK
	if _animator == null:
		# 自定义 studio 帧（无动画器）也消费姿态：换代表帧 / 触发 run 轮播。
		if _studio_frame.is_empty():
			return
	if _pose == CharacterSheet.POSE_DOWNED and is_riding():
		portrait.offset = Vector2.ZERO
	if pose != CharacterSheet.POSE_IDLE:
		_switch_mount = ""
	if pose == CharacterSheet.POSE_THROW:
		_throw_frame = 0
	if pose == CharacterSheet.POSE_DODGE:
		_dodge_frame = 0
	if pose == CharacterSheet.POSE_DOWNED:
		_fall_index = 0
		if not _status_effects.is_empty():
			StatusFx.refresh(self, _status_effects, [], 0.0)
	if pose != CharacterSheet.POSE_RUN:
		_run_sample = Vector3.INF
	if pose == CharacterSheet.POSE_ATTACK:
		_attack_frame = 0
		_refresh_map_weapon()
		if _board != null and not show_idle_weapon and _held == null and (is_riding() or not weapon_chapter.is_empty() or uses_bow()):
			if portrait != null and portrait.texture != null and (portrait.texture.get_size() == Vector2(64, 64) or is_riding()):
				_equip_weapon(weapon_chapter)
	elif _pose == CharacterSheet.POSE_ATTACK:
		if _board != null and not show_idle_weapon and _held != null:
			_held.hide()
			_held.queue_free()
			_held = null
		portrait.pixel_size = _native_pixel_size
		portrait.offset = Vector2.ZERO
		if not _studio_frame.is_empty():
			portrait.flip_h = false
	if _pose != pose or pose == CharacterSheet.POSE_HURT:
		_hurt_hold = 0.0
		_pose_elapsed = 0.0
		_studio_loop_elapsed = 0.0
	_pose = pose
	_refresh_pose_texture()
	if _moon_highlight != null:
		_sync_moonlight()
	if _held != null and pose != CharacterSheet.POSE_ATTACK:
		_sync_held_weapon()

func raise_staff() -> bool:
	if not _studio_frame.get("actions", {}).has("raise_staff"):
		return false
	_lower_staff = false
	set_pose(&"raise_staff")
	return true


func lower_staff(immediate: bool) -> void:
	if _pose != &"raise_staff":
		return
	if immediate:
		set_pose(&"idle")
	else:
		_lower_staff = true


func get_pose() -> StringName:
	return _pose

## 按当前姿态和相机朝向刷新图集帧。
func has_weapon_audio() -> bool:
	return _held != null and _held.equipment.cue.has("sound")


func uses_bow() -> bool:
	if _held != null:
		return _held.equipment.action == "bow_shoot"
	return WeaponData.unit_weapon(unit).get("type") == &"bow"


func uses_staff() -> bool:
	if _held != null:
		return _held.equipment.action == "staff_cast"
	return WeaponData.unit_weapon(unit).get("type") in [&"anima", &"dark", &"staff"]


func attack_impact() -> int:
	if _held != null and not _held.mounted_action(_mount).is_empty():
		return WeaponVisual.MOUNT_IMPACT
	return _held.impact if _held != null else 6


## 只生成图集，不切姿势、不触发武器的声音或命中回调。
func prepare_attack_visual() -> void:
	if _held != null:
		_held.prepare_cue()
	if is_riding():
		var strike := _held.mounted_action(_mount) if _held != null else ""
		Riding.special_frame(_character_id, _mount, Riding.Special.ATTACK, 0, strike)
	elif _studio_frame.is_empty() and Sheet.layered(_character_id):
		var action := String(_held.equipment.action) if _held != null else "sword_slash"
		Sheet.Outfits.frame(_character_id, action, 0)


# 工坊 64×64 右向投掷条，前六帧握持，第七帧松手。坐标相对帧中心，Y 向上。
const THROW_GRIP := [Vector2(-6, -11), Vector2(-9, -15), Vector2(-12, -14),
	Vector2(-12, -2), Vector2(-11, 4), Vector2(-13, 1), Vector2(19, 2)]
const THROW_RELEASE := 6
const THROW_COUNT := 16
const THROW_STEP := 0.08


func has_throw_frames() -> bool:
	if not _studio_frame.is_empty():
		return _studio_throw_frames.size() == THROW_COUNT
	return _animator != null and not is_riding() and Sheet.layered(_character_id)


func set_throw_frame(value: float) -> void:
	if _pose != CharacterSheet.POSE_THROW:
		return
	_throw_frame = clampi(floori(value), 0, THROW_COUNT - 1)
	if _studio_frame.is_empty():
		portrait.texture = Sheet.Outfits.frame(_character_id, "throw", _throw_frame)
	else:
		_apply_studio_frame_index(_studio_throw_frames[_throw_frame])


func throw_grip(index: int) -> Vector3:
	var point: Vector2 = THROW_GRIP[clampi(index, 0, THROW_RELEASE)]
	if portrait.flip_h:
		point.x = -point.x
	var camera := _active_camera()
	var axes := camera.global_basis if camera != null else Basis.IDENTITY
	var pixel := portrait.pixel_size * portrait.texture.get_height() / 64.0 * global_basis.get_scale().y
	return portrait.global_position + (axes.x * point.x + axes.y * point.y) * pixel


func has_dodge_frames() -> bool:
	if not _studio_frame.is_empty():
		return _studio_dodge_frames.size() == 8
	return _animator != null and not is_riding() and Sheet.layered(_character_id)


func set_dodge_frame(value: float) -> void:
	if _pose != CharacterSheet.POSE_DODGE:
		return
	_dodge_frame = clampi(floori(value), 0, 7)
	if not _studio_frame.is_empty():
		_apply_studio_frame_index(_studio_dodge_frames[_dodge_frame])
	else:
		portrait.texture = Sheet.Outfits.frame(_character_id, "dodge_back", _dodge_frame)


func set_attack_frame(value: float) -> void:
	if _pose != CharacterSheet.POSE_ATTACK:
		return
	_attack_frame = clampi(roundi(value), 0, CharacterSheet.ATTACK_COUNT - 1)
	_refresh_pose_texture()


func _apply_attack_frame() -> bool:
	if not _studio_frame.is_empty():
		var frames: PackedInt32Array = _studio_frame.get("actions", {}).get("attack", {}).get("frames", PackedInt32Array())
		if _held != null and not _held.bow_columns.is_empty():
			_apply_studio_frame_index(frames[_held.bow_columns[_attack_frame]])
		elif frames.size() == 6:
			# 72 帧图集将攻击收在一行。沿用舞台的 16 拍时序，第 6 拍进入出击帧。
			_apply_studio_frame_index(frames[SHORT_ATTACK_TIMELINE[_attack_frame]])
		elif frames.size() == CharacterSheet.ATTACK_COUNT:
			_apply_studio_frame_index(frames[_attack_frame])
		else:
			return false
	else:
		var tex: AtlasTexture
		if Sheet.layered(_character_id):
			var action := String(_held.equipment.action) if _held != null else "sword_slash"
			tex = Sheet.Outfits.frame(_character_id, action, _attack_frame)
		else:
			tex = Sheet.atlas_cell(_character_id, CharacterSheet.ATTACK_START_ROW + _attack_frame / 6, _attack_frame % 6)
		if tex == null:
			return false
		portrait.texture = tex
	var facing := _facing_world if _attack_has_aim or _stage_visual_facing == Vector3.ZERO else _stage_visual_facing
	var dx := CharacterSheet.facing_screen_delta(_active_camera(), global_position, facing).x
	var source := _held.attack_facing if _held != null else CharacterSheet.FOOT_ATTACK_FACING
	portrait.flip_h = CharacterSheet.needs_flip(dx, source)
	portrait.pixel_size = _native_pixel_size
	# 攻击图脚底在 y=60，待机在 y=63，仅下移三像素对齐。
	portrait.offset.y = -3.0
	if _held != null:
		_held.sync(portrait, _pose, _attack_frame)
	return true


func _map_direction(camera: Camera3D, visual_facing: Vector3) -> Vector2:
	# 只按水平视角取朝向，避免角色偏离画面中心后透视投影改变朝向。
	# 45° 分界沿用未旋转的按键方向，留出相机缓动的角度误差。
	var facing := Vector2(visual_facing.x, visual_facing.z).rotated(camera.rotation.y - YAW_EPSILON)
	if _mount != "":
		return facing
	# 斜视地图的 W/S 分别沿右上、左下移动。保留这两个方向的斜向帧，
	# A/D 沿用侧身动作，街景正前后及无斜向图集的角色仍走四向。
	if _has_diagonal_atlas and facing.x * facing.y < 0.0 and minf(absf(facing.x), absf(facing.y)) >= sin(PI / 8.0):
		return facing
	return Vector2(facing.x, 0.0) if absf(facing.x) > absf(facing.y) else Vector2(0.0, facing.y)


func _start_ride(delta: Vector2) -> bool:
	_ride_direction = Riding.direction(delta)
	var moving := _pose == CharacterSheet.POSE_RUN
	if Riding.is_horse(_mount):
		_ride_gait = 1 if moving and not (strolling or _last_map_perspective) else 0
		if _board != null and _pose == CharacterSheet.POSE_IDLE:
			_ride_gait = Riding.HORSE_IDLE
	else:
		_ride_gait = 3 if moving or flying_over_obstacle else 2
	_diagonal_clip = Vector3i.ZERO
	_diagonal_cell = -1
	return _apply_ride_frame()


# 以脚底为缩放原点，武器和描边从 portrait 读取同一像素尺寸。
func _set_ride_size(mount: String) -> void:
	var size := Sheet.pixel_size()
	if _board != null and (Riding.is_horse(mount) or mount.begins_with("wyvern")):
		size *= MAP_MOUNT_SCALE
	portrait.position.y = Sheet.foot_offset().y * size
	portrait.pixel_size = size * Sheet.FRAME_HEIGHT / Riding.SIZE


func _apply_ride_frame() -> bool:
	var index := int(_pose_elapsed * Riding.FPS[_ride_gait])
	if _ride_gait == 0 and _pose in [CharacterSheet.POSE_IDLE, CharacterSheet.POSE_HURT]:
		index = 0
	var image := Riding.frame(_character_id, _ride_gait, _ride_direction, index, _mount)
	if image == null:
		_ride_gait = -1
		return false
	portrait.flip_h = false
	portrait.texture = image
	_set_ride_size(_mount)
	return true


## Sprite3D 的透明绘制顺序对应 2D 的 z_index，保留地格和镜头坐标。
func set_flight_overlay(enabled: bool) -> void:
	if flying_over_obstacle == enabled:
		return
	flying_over_obstacle = enabled
	portrait.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED if enabled else SpriteBase3D.ALPHA_CUT_DISCARD
	portrait.no_depth_test = enabled
	portrait.render_priority = FLIGHT_RENDER_PRIORITY if enabled else 0
	_refresh_pose_texture()


func rides_wyvern() -> bool:
	return is_riding() and not Riding.is_horse(_mount)


func is_riding() -> bool:
	return _mount != "" and _animator != null


func tween_mount_fall(tween: Tween, speed := 1.0) -> void:
	if is_riding():
		tween.tween_method(_set_fall_frame, 0.0, float(Riding.LAST_FRAME[Riding.Special.FALL]), 0.65 / speed)


func _set_fall_frame(value: float) -> void:
	if _pose == CharacterSheet.POSE_DOWNED:
		_fall_index = roundi(value)
		_refresh_pose_texture()


func _apply_special_ride() -> bool:
	var mount := _mount
	var action := Riding.Special.ATTACK
	var index := _attack_frame
	if not _switch_mount.is_empty():
		mount = _switch_mount
		action = Riding.Special.DISMOUNT if _mount.is_empty() else Riding.Special.MOUNT
		index = int(_switch_time * (Riding.LAST_FRAME[action] + 1) / SWITCH_SECONDS)
	elif _pose == CharacterSheet.POSE_DOWNED:
		action = Riding.Special.FALL
		index = _fall_index
	elif _pose != CharacterSheet.POSE_ATTACK:
		return false
	var strike := _held.mounted_action(mount) if action == Riding.Special.ATTACK and _held != null else ""
	var tex := Riding.special_frame(_character_id, mount, action, index, strike)
	if tex == null:
		return false
	var facing := _facing_world if _attack_has_aim or _stage_visual_facing == Vector3.ZERO else _stage_visual_facing
	var dx := CharacterSheet.facing_screen_delta(_active_camera(), global_position, facing).x
	portrait.flip_h = CharacterSheet.needs_flip(dx, CharacterSheet.MOUNT_ATTACK_FACING)
	_set_ride_size(mount)
	if action in [Riding.Special.ATTACK, Riding.Special.FALL]:
		var layout := Riding.HORSE_ATTACK_LAYOUT if Riding.is_horse(mount) else Riding.WYVERN_ATTACK_LAYOUT
		portrait.pixel_size *= layout.x
		portrait.offset.y = layout.y
	portrait.texture = tex
	if _held != null:
		_held.sync(portrait, _pose, _attack_frame, mount)
	_diagonal_clip = Vector3i.ZERO
	_diagonal_cell = -1
	return true


func _refresh_pose_texture() -> void:
	_ride_gait = -1
	_idle_frames = null
	if (is_riding() or not _switch_mount.is_empty()) and _apply_special_ride():
		return
	if _animator != null and _mount.is_empty():
		portrait.pixel_size = _native_pixel_size
		portrait.position.y = Sheet.foot_offset().y * _native_pixel_size
	if _pose == CharacterSheet.POSE_THROW and has_throw_frames():
		_diagonal_clip = Vector3i.ZERO
		_diagonal_cell = -1
		var dx := CharacterSheet.facing_screen_delta(_active_camera(), global_position, _facing_world).x
		portrait.flip_h = CharacterSheet.needs_flip(dx, CharacterSheet.Facing.RIGHT)
		set_throw_frame(_throw_frame)
		return
	if _pose == CharacterSheet.POSE_DODGE and has_dodge_frames():
		_diagonal_clip = Vector3i.ZERO
		_diagonal_cell = -1
		var dx := CharacterSheet.facing_screen_delta(_active_camera(), global_position, _facing_world).x
		portrait.flip_h = CharacterSheet.needs_flip(dx, CharacterSheet.Facing.RIGHT)
		set_dodge_frame(_dodge_frame)
		return
	if _pose == CharacterSheet.POSE_ATTACK and _apply_attack_frame():
		_diagonal_clip = Vector3i.ZERO
		_diagonal_cell = -1
		return
	var camera := _active_camera()
	_last_map_perspective = camera != null and camera.get(&"map_perspective") == true
	if _animator == null:
		if _studio_frame.is_empty():
			return
		var directional := _studio_eight_way or strolling or _last_map_perspective
		if _pose == CharacterSheet.POSE_RUN:
			directional = directional or _studio_run_directional
		if (directional and _pose == CharacterSheet.POSE_IDLE) or (_pose == CharacterSheet.POSE_RUN and (directional or _studio_loop_elapsed > 0.0)):
			_advance_studio_loop(0.0)
		else:
			portrait.flip_h = false
			if _studio_eight_way and _pose == CharacterSheet.POSE_HURT:
				var facing := _facing_world if _stage_visual_facing == Vector3.ZERO else _stage_visual_facing
				var dx := CharacterSheet.facing_screen_delta(camera, global_position, facing).x
				var source := CharacterSheet.Facing.LEFT if _studio_hurt_faces_left else CharacterSheet.Facing.RIGHT
				portrait.flip_h = CharacterSheet.needs_flip(dx, source)
			_apply_studio_pose_frame()
		return
	var visual_facing := _facing_world if _stage_visual_facing == Vector3.ZERO else _stage_visual_facing
	var delta: Vector2
	if _last_map_perspective and (_pose == CharacterSheet.POSE_RUN or _pose == CharacterSheet.POSE_IDLE):
		delta = _map_direction(camera, visual_facing)
	else:
		delta = CharacterSheet.facing_screen_delta(camera, global_position, visual_facing)
	if _mount != "" and _pose in [CharacterSheet.POSE_IDLE, CharacterSheet.POSE_RUN, CharacterSheet.POSE_HURT] and _start_ride(delta):
		return
	if _has_diagonal_atlas:
		var clip_direction := delta
		# 地图与舞台横向受击都用朝右的斜向序列，避免回退到旧版朝左单帧。
		if (_pose == CharacterSheet.POSE_HURT or (_stage_camera != null and _pose == CharacterSheet.POSE_IDLE)) and absf(delta.y) <= 0.0001:
			clip_direction.y = absf(delta.x)
		_diagonal_clip = CharacterSheet.diagonal_clip(_pose, clip_direction)
		if _diagonal_clip.y > 0:
			portrait.flip_h = CharacterSheet.needs_flip(delta.x, CharacterSheet.Facing.RIGHT)
			_apply_diagonal_frame()
			return
		_diagonal_cell = -1
	var running := _pose == CharacterSheet.POSE_RUN
	_animator.set_locomotion(running, delta)
	if running:
		portrait.texture = _animator.current_texture()
		portrait.flip_h = _animator.current_flip_h()
		return
	var resolved := CharacterSheet.resolve_pose(_pose, delta)
	var frame: int = resolved[&"frame"]
	portrait.flip_h = resolved[&"flip"]
	if _pose == CharacterSheet.POSE_IDLE:
		_directional_action = Sheet.Outfits.ROWS[CharacterSheet.POSE_CELLS[frame].y]
	if _last_map_perspective and _pose == CharacterSheet.POSE_IDLE:
		_idle_frames = Sheet.idle_frames(_character_id, CharacterSheet.POSE_CELLS[frame].y)
		if _idle_frames != null:
			_apply_idle_frame()
			return
	portrait.texture = CharacterSheet.character_frame(_character_id, frame)


func _apply_idle_frame() -> void:
	var index := int(_pose_elapsed * _idle_frames.get_animation_speed(&"idle")) % _idle_frames.get_frame_count(&"idle")
	portrait.texture = _idle_frames.get_frame_texture(&"idle", index)


func hold_hurt_frame(seconds: float) -> void:
	_hurt_hold = seconds


func _apply_diagonal_frame() -> void:
	var frame := int(_pose_elapsed * _diagonal_clip.z)
	# 受击第三帧后仰，在回稳前停留。格挡不设置停留时间。
	if _pose == CharacterSheet.POSE_HURT and frame >= 2:
		frame = maxi(2, int((_pose_elapsed - _hurt_hold) * _diagonal_clip.z))
	# 工坊斜向待机有六帧，直接读取以免越过旧图集四帧待机区进入奔跑段。
	if _pose == CharacterSheet.POSE_IDLE and Sheet.layered(_character_id):
		_directional_action = "idle_ne" if _diagonal_clip.x == CharacterSheet.DIAGONAL_DIRECTION_FRAMES else "idle_se"
		portrait.texture = Sheet.Outfits.frame(_character_id, _directional_action, frame)
		_diagonal_cell = -1
		return
	if _pose == CharacterSheet.POSE_IDLE or _pose == CharacterSheet.POSE_RUN:
		frame %= _diagonal_clip.y
	else:
		frame = mini(frame, _diagonal_clip.y - 1)
	var cell := _diagonal_clip.x + frame
	if cell != _diagonal_cell:
		_diagonal_cell = cell
		portrait.texture = CharacterSheet.diagonal_frame(_character_id, cell)


# ---------------------------------------------------------------------------
# P3 自定义角色帧（studio）：姿态代表帧选择与 run 轮播。
# ---------------------------------------------------------------------------

## studio 自定义帧的姿态代表帧：已声明的 pose → frames[0]；未声明 → 帧 0
## （不猜动作分组）。移动与居民待机由 _process/_advance_studio_loop 推进。
func _apply_studio_pose_frame() -> void:
	if portrait == null:
		return
	var actions: Dictionary = _studio_frame.get("actions", {})
	var decl: Variant = actions.get(String(_pose), {})
	var frames := PackedInt32Array()
	if decl is Dictionary:
		var raw: Variant = (decl as Dictionary).get("frames", PackedInt32Array())
		if raw is PackedInt32Array:
			frames = raw
	_apply_studio_frame_index(frames[0] if not frames.is_empty() else 0)


## 切换自定义帧的图集 region（idx = 行优先帧索引，锚点沿用帧 0 的解析结果：
## 帧格约定各帧同格，锚定稳定）。无帧格整图只有帧 0，不切。
func _apply_studio_frame_index(idx: int) -> void:
	if portrait == null:
		return
	var fw := maxi(1, int(_studio_frame.get("frame_width", Sheet.FRAME_HEIGHT)))
	var fh := maxi(1, int(_studio_frame.get("frame_height", fw)))
	var cols := maxi(1, int(_studio_frame.get("cols", 1)))
	var frame_count := maxi(1, int(_studio_frame.get("frame_count", 1)))
	idx = clampi(idx, 0, frame_count - 1)
	var region := Rect2i((idx % cols) * fw, (idx / cols) * fh, fw, fh)
	if portrait.texture is AtlasTexture:
		var atlas_tex := portrait.texture as AtlasTexture
		if atlas_tex.region != Rect2(region):
			atlas_tex.region = Rect2(region)


## 八向战斗单位按相机水平朝向分区，侧身源朝左，斜向源朝右。
func _studio_directional_action() -> String:
	var camera := _active_camera()
	var world := _facing_world if _stage_visual_facing == Vector3.ZERO else _stage_visual_facing
	var facing := Vector2(world.x, world.z).rotated(camera.rotation.y if camera != null else 0.0)
	var gait := "idle" if _pose == CharacterSheet.POSE_IDLE else ("walk" if strolling or _last_map_perspective else "run")
	var sector := roundi(absf(facing.angle()) / (PI / 4.0))
	if sector == 0 or sector == 4:
		portrait.flip_h = CharacterSheet.needs_flip(facing.x, CharacterSheet.Facing.LEFT)
		return gait + "_left"
	if sector == 2:
		return gait + ("_up" if facing.y < 0.0 else "_down")
	portrait.flip_h = CharacterSheet.needs_flip(facing.x, CharacterSheet.Facing.RIGHT)
	return gait + ("_ne" if facing.y < 0.0 else "_se")


## 旧版居民图集仍按四向选择，未声明动作时沿用通用姿态。
func _advance_studio_loop(delta: float) -> void:
	if portrait == null or _studio_frame.is_empty():
		return
	var actions: Dictionary = _studio_frame.get("actions", {})
	var decl: Variant = actions.get(String(_pose), {})
	portrait.flip_h = false
	if _studio_eight_way:
		var action := _studio_directional_action()
		_directional_action = action
		decl = actions.get(action, decl)
	elif strolling or _last_map_perspective or _studio_run_directional:
		var camera := _active_camera()
		var running := not strolling and not _last_map_perspective
		var facing := Vector2(_facing_world.x, _facing_world.z)
		if camera != null:
			facing = _map_direction(camera, _facing_world) if running or _last_map_perspective else CharacterSheet.facing_screen_delta(camera, global_position, _facing_world)
		var side := absf(facing.x) > absf(facing.y)
		var direction := "left" if side else ("up" if facing.y < 0 else "down")
		var gait := "idle" if _pose == CharacterSheet.POSE_IDLE else ("run" if running else "walk")
		var action := gait + "_" + direction
		portrait.flip_h = side and facing.x > 0 and actions.has(action)
		decl = actions.get(action, decl)
	if not (decl is Dictionary):
		return
	var frames: Variant = (decl as Dictionary).get("frames", PackedInt32Array())
	if not (frames is PackedInt32Array) or (frames as PackedInt32Array).is_empty():
		return
	_studio_loop_elapsed += delta
	var fps := maxf(0.1, float((decl as Dictionary).get("fps", 8.0)))
	var idx := int(_studio_loop_elapsed * fps) % (frames as PackedInt32Array).size()
	_apply_studio_frame_index((frames as PackedInt32Array)[idx])
