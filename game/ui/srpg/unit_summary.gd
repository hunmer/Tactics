@tool
extends Control

signal switch_requested(direction: int)

const FACTION_SKINS := {
	&"player": preload("res://assets/ui/unit_summary_player.png"),
	&"ally": preload("res://assets/ui/unit_summary_ally.png"),
	&"enemy": preload("res://assets/ui/unit_summary_enemy.png"),
	&"other": preload("res://assets/ui/unit_summary_other.png"),
}
const CLASS_RINGS := {
	&"player": preload("res://assets/ui/class_ring_player.png"),
	&"ally": preload("res://assets/ui/class_ring_ally.png"),
	&"enemy": preload("res://assets/ui/class_ring_enemy.png"),
	&"other": preload("res://assets/ui/class_ring_other.png"),
}


@export var class_ring_filled := false:
	set(value):
		class_ring_filled = value
		if is_node_ready():
			$Accent/ClassRingFill.visible = value


func set_faction(faction: StringName) -> void:
	$Accent.texture = FACTION_SKINS.get(faction, preload("res://assets/ui/unit_summary.png"))
	$Accent/ClassRing.texture = CLASS_RINGS.get(faction, preload("res://assets/ui/class_ring_base.png"))


func _ready() -> void:
	$Accent/ClassRingFill.visible = class_ring_filled
	resized.connect(_fit)
	_fit()
	$Accent/Previous.pressed.connect(switch_requested.emit.bind(-1))
	$Accent/Next.pressed.connect(switch_requested.emit.bind(1))


func set_unit(unit_name: String, profession: String, level: int, hp: int, max_hp: int,
		portrait: Texture2D, class_icon: Texture2D, emblem: Texture2D) -> void:
	$Accent/UnitName.text = unit_name
	$Accent/Profession.text = profession
	$Accent/Level.text = str(level)
	$Accent/Health.text = "%d/%d" % [hp, max_hp]
	$Accent/Portrait.texture = portrait
	$Accent/ClassIcon.texture = class_icon
	$Accent/Emblem.texture = emblem


func _fit() -> void:
	var art := $Accent as TextureRect
	var ratio := minf(size.x / art.size.x, size.y / art.size.y)
	art.scale = Vector2.ONE * ratio
	art.position = (size - art.size * ratio) * 0.5
