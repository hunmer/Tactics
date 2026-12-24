## 职业图标、职业默认半身像及角色专属半身像。
class_name ProfessionVisual
extends RefCounted

const Sheet = preload("res://scripts/characters/free_character_sheet.gd")
const SeedResolver = preload("res://scripts/studio/seed_content_resolver.gd")
const Assets = preload("res://ui/srpg/srpg_assets.gd")
const CLASS_ICONS := {
	&"swordsman": "icon_swords.png",
	&"knight": "icon_helmet.png",
	&"archer": "icon_bow.png",
	&"mage": "icon_flame.png",
	&"berserker": "icon_axe.png",
	&"assassin": "icon_skull.png",
	&"lancer": "icon_lance.png",
	&"priest": "icon_heart.png",
	&"recruitKnight": "icon_shield.png",
	&"soldier": "icon_mail.png",
	&"pegasusKnight": "gen/levelup_wing_badge.png",
	&"bishop": "icon_scroll.png",
	&"swordmaster": "icon_trophy.png",
	&"paladin": "icon_crown.png",
	&"sniper": "icon_hourglass.png",
	&"archmage": "icon_vortex.png",
	&"warlord": "icon_skull_emblem.png",
	&"highPriest": "icon_crystal.png",
}

static var _icons: Dictionary = {}


static func profession_icon(class_id: StringName) -> Texture2D:
	var file: String = CLASS_ICONS.get(class_id, "icon_flags.png")
	if not _icons.has(file):
		_icons[file] = Assets.ui_texture(Assets.UI_DIR + file)
	return _icons[file]


## 只有职业静态图时使用，优先保留角色和工作室动画。
static func static_texture(class_id: StringName) -> Texture2D:
	var id := String(class_id)
	if not id.is_valid_ascii_identifier():
		return null
	return SeedResolver.load_texture("res://tiles/heroes/%s/static.png" % id)


static func portrait_path(class_id: StringName) -> String:
	return String(Sheet.character_entry(Sheet.character_for_class(class_id)).get("bust", ""))


static func portrait_exists(class_id: StringName) -> bool:
	return SeedResolver.exists(portrait_path(class_id))


static func unit_portrait_path(unit: Dictionary, allow_avatar := false) -> String:
	# 战斗 NPC 共用职业，但各自拥有立绘。不要用剧情角色替换其战场图集。
	var asset := String(unit.get("assetId", ""))
	if (asset.begins_with("unit_") or (allow_avatar and asset.begins_with("npc_"))) and asset.is_valid_ascii_identifier():
		var bust := "res://assets/characters/busts/%s.webp" % asset
		if SeedResolver.exists(bust):
			return bust
		if allow_avatar:
			var avatar := "res://assets/characters/%s/avatar.webp" % asset
			if SeedResolver.exists(avatar):
				return avatar
	var path := String(Sheet.character_entry(Sheet.character_for_unit(unit)).get("bust", ""))
	return path if SeedResolver.exists(path) else ""
