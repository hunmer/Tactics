## studio_release_assets.gd — 校验安装版本中的素材描述符与内容寻址原图。
extends RefCounted

const Manifest = preload("res://scripts/studio/studio_manifest.gd")
const Catalog = preload("res://scripts/assets/user_asset_catalog.gd")
const AssetService = preload("res://scripts/assets/user_asset_service.gd")
const LIBRARY_PATH := "assets/library.json"


## 整个战役共用一份素材库。原图只解码一次，每关仍须单独核对快照和引用。
static func read_library(manifest: Dictionary, read: Callable) -> Dictionary:
	var files := {}
	for file: Dictionary in manifest["files"]:
		files[file["path"]] = file
	if not files.has(LIBRARY_PATH):
		return {"ok": false, "error": "清单缺少 %s" % LIBRARY_PATH}
	var library_bytes: PackedByteArray = read.call(files[LIBRARY_PATH])
	var library: Variant = JSON.parse_string(library_bytes.get_string_from_utf8())
	if not library is Dictionary or library.get("version") != 1 or not library.get("assets") is Array:
		return {"ok": false, "error": "素材库格式无效"}
	var descriptors := {}
	for descriptor: Variant in library["assets"]:
		if not descriptor is Dictionary or not descriptor.get("id") is String:
			return {"ok": false, "error": "素材描述符缺少 ID"}
		var id: String = descriptor["id"]
		if descriptors.has(id):
			return {"ok": false, "error": "素材 ID 重复：%s" % id}
		descriptors[id] = descriptor
	return {"ok": true, "descriptors": descriptors, "files": files}


static func validate_assets(library: Dictionary, refs: Array, read: Callable, checkpoint: Callable) -> String:
	for i in refs.size():
		if checkpoint.is_valid() and not await checkpoint.call("校验素材", i, refs.size()):
			return "已取消。"
		var error := _validate_descriptor(library.descriptors[refs[i]], library.files, read)
		if not error.is_empty():
			return error
	return ""


## 同一素材可以附带法线、立绘、表情和语音。按哈希去重，只接受当前版本清单里的文件。
static func required_files(library: Dictionary, refs: Array) -> Dictionary:
	var hashes := {}
	for id: String in refs:
		if not library.descriptors.has(id):
			return {"ok": false, "error": "缺少素材：%s" % id}
		var asset: Dictionary = library.descriptors[id]
		if asset.get("kind") == "stage":
			var stage: Variant = asset.get("stage")
			if stage is not Dictionary or stage.get("textures", {}) is not Dictionary:
				return {"ok": false, "error": "场景 %s 纹理配置无效" % id}
			for sha in stage.get("textures", {}).values():
				hashes[str(sha)] = true
		else:
			hashes[str(asset.get("sha256", ""))] = true
			_collect_hashes(asset.get("normal_map"), hashes)
			_collect_hashes(asset.get("profile"), hashes)
	var files := []
	for sha: String in hashes:
		var file: Dictionary = library.files.get("blobs/%s/%s" % [sha.left(2), sha], {})
		if file.get("sha256") != sha:
			return {"ok": false, "error": "素材文件未登记：%s" % sha}
		files.append(file)
	return {"ok": true, "files": files}


static func _collect_hashes(value: Variant, hashes: Dictionary) -> void:
	if value is Dictionary:
		if value.has("sha256") and not str(value.sha256).is_empty():
			hashes[str(value.sha256)] = true
		for child in value.values():
			_collect_hashes(child, hashes)
	elif value is Array:
		for child in value:
			_collect_hashes(child, hashes)


static func validate_chapter(chapter: Dictionary, descriptors: Dictionary) -> String:
	if descriptors != chapter.get("user_assets", {}):
		return "战场素材快照与素材库不一致"
	var entries := {
		"building": chapter.get("buildings", []),
		"plant": chapter.get("props", []),
		"terrain": chapter.get("tile_overrides", {}).values(),
	}
	for kind: String in entries:
		for entry: Dictionary in entries[kind]:
			var id := str(entry.get("asset_id", ""))
			if not id.is_empty() and descriptors.get(id, {}).get("kind") != kind:
				return "缺少 %s 类型素材：%s" % [kind, id]
	return ""


static func _validate_descriptor(d: Dictionary, files: Dictionary, read: Callable) -> String:
	var id: String = d["id"]
	if d.get("kind") == "stage":
		if not d.get("stage") is Dictionary or not d.stage.get("preset") is String:
			return "场景 %s 的预设无效" % id
		var textures: Variant = d.stage.get("textures", {})
		if not textures is Dictionary:
			return "场景 %s 纹理配置无效" % id
		for hash_value in textures.values():
			if not hash_value is String or not Manifest.validate_sha256(hash_value).is_empty():
				return "场景 %s 纹理哈希无效" % id
			var texture_file: Dictionary = files.get("blobs/%s/%s" % [hash_value.left(2), hash_value], {})
			if texture_file.get("sha256") != hash_value:
				return "场景 %s 缺少纹理文件" % id
			var texture := Image.new()
			if AssetService.decode_image_bytes(read.call(texture_file), texture).is_empty():
				return "场景 %s 纹理无法解码" % id
		return ""
	var sha: Variant = d.get("sha256")
	if not sha is String or not Manifest.validate_sha256(sha).is_empty():
		return "素材 %s 的哈希无效" % id
	var file: Dictionary = files.get("blobs/%s/%s" % [sha.substr(0, 2), sha], {})
	if file.get("sha256") != sha or file.get("size") != d.get("bytes"):
		return "素材 %s 缺少对应原图" % id
	for field in ["width", "height"]:
		if not Manifest.is_json_int(d.get(field)) or d[field] < 1 or d[field] > Catalog.MAX_SIDE_PIXELS:
			return "素材 %s 的 %s 无效" % [id, field]
	# 角色帧格留给项目角色运行时。共用字段仍走同一描述符校验。
	var visual_descriptor := d.duplicate()
	if not d.has("tags"):
		visual_descriptor["tags"] = []
	if not d.has("render") or d["render"] is Dictionary:
		var render := Catalog.default_render()
		render.merge(d.get("render", {}), true)
		visual_descriptor["render"] = render
	if d.get("kind") in ["character", "weapon"]:
		visual_descriptor["kind"] = Catalog.KIND_PLANT
	var errors := Catalog.validate_descriptor(visual_descriptor, "assets")
	if not errors.is_empty():
		return errors[0]
	var image := Image.new()
	var bytes: PackedByteArray = read.call(file)
	if AssetService.decode_image_bytes(bytes, image).is_empty() or image.get_width() != int(d["width"]) or image.get_height() != int(d["height"]):
		return "素材 %s 的原图格式或尺寸不符" % id
	var normal_map: Variant = d.get("normal_map")
	if normal_map != null:
		if d.get("kind") not in ["character", "building"] or not normal_map is Dictionary:
			return "素材 %s 的法线贴图描述符无效" % id
		var normal_sha: Variant = normal_map.get("sha256")
		if not normal_sha is String or not Manifest.validate_sha256(normal_sha).is_empty():
			return "素材 %s 的法线贴图哈希无效" % id
		if normal_map.get("mime", "image/png") not in ["image/png", "image/webp"]:
			return "素材 %s 的法线贴图必须是 PNG" % id
		for field in ["bytes", "width", "height"]:
			if not Manifest.is_json_int(normal_map.get(field)) or normal_map[field] < 1:
				return "素材 %s 的法线贴图 %s 无效" % [id, field]
		if normal_map["bytes"] > 32 * 1024 * 1024 or normal_map["width"] != d["width"] or normal_map["height"] != d["height"]:
			return "素材 %s 的法线贴图尺寸或字节数无效" % id
		var normal_path := "blobs/%s/%s" % [normal_sha.substr(0, 2), normal_sha]
		var normal_file: Dictionary = files.get(normal_path, {})
		if normal_file.get("sha256") != normal_sha or normal_file.get("size") != normal_map["bytes"]:
			return "素材 %s 缺少对应法线贴图字节" % id
		var normal_bytes: PackedByteArray = read.call(normal_file)
		if normal_bytes.size() != normal_map["bytes"]:
			return "素材 %s 的法线贴图字节数不符" % id
		var normal_image := Image.new()
		if AssetService.decode_image_bytes(normal_bytes, normal_image).is_empty() or normal_image.get_width() != int(d["width"]) or normal_image.get_height() != int(d["height"]):
			return "素材 %s 的法线贴图格式或尺寸不符" % id
	return ""
