## prepare_house_demo.gd — 生成独立房屋室内验收地图，不读取或修改用户素材库。
## godot --headless --path . --script res://tools/prepare_house_demo.gd
extends SceneTree
const House = preload("res://scripts/assets/builtin_house_assets.gd")
const Loader = preload("res://scripts/core/battlefield_loader.gd")
const OUTPUT := "res://data/battlefields/house_interior_demo.json"

func _initialize() -> void:
	call_deferred("_prepare")

func _prepare() -> void:
	var document := preload("res://tools/house_demo.gd").document()
	var checked: Dictionary = Loader.load_battlefield_inline(document, "house_interior_demo")
	if not bool(checked.get("ok", false)):
		_fail("地图无效：%s" % checked.get("error", ""))
		return
	var output := FileAccess.open(OUTPUT, FileAccess.WRITE)
	if output == null:
		_fail("无法写入：%s" % OUTPUT)
		return
	output.store_string(JSON.stringify(document, "\t") + "\n")
	output.close()
	print("HOUSE_DEMO_PASS: ", OUTPUT, " sha256=", House.SHEET_SHA256)
	quit(0)

func _fail(message: String) -> void:
	push_error("[HouseDemo] " + message)
	quit(1)
