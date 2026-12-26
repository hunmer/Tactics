## game-archive/test/content_interfaces.test.mjs 向实际解析器传入工作台数据。
extends SceneTree

const Archive := preload("res://scripts/studio/archive_paths.gd")
const Loader := preload("res://scripts/core/battlefield_loader.gd")
const Terrain := preload("res://scripts/core/terrain.gd")
const Blocks := preload("res://scripts/core/block_layout.gd")
const Doors := preload("res://scripts/core/scene_portals.gd")
const Cues := preload("res://scripts/story/cutscene_script.gd")
const Captions := preload("res://scripts/story/story_captions.gd")


func _initialize() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var errors := []
	var chapters := {}
	for id: String in data.chapters:
		var chapter := Captions.parse_document(data.chapters[id])
		if chapter.ok:
			chapters[id] = chapter.captions
		else:
			errors.append([id, chapter.error])
	for map: Dictionary in data.maps:
		var doors := Doors.parse(map.portals, map.width, map.height)
		var cues := Cues.parse(map.cutscenes)
		if not doors.ok or doors.warnings or doors.portals.size() != map.portals.size():
			errors.append([map.id, doors.error, doors.warnings])
		if not cues.ok or cues.warnings or cues.cutscenes.size() != map.cutscenes.size():
			errors.append([map.id, cues.error, cues.warnings])
			continue
		for i in cues.cutscenes.size():
			var cue: Dictionary = cues.cutscenes[i]
			var captions: Dictionary = chapters.get(cue.captions.get("chapter", ""), {})
			if cue.steps.size() != map.cutscenes[i].steps.size():
				errors.append([map.id, cue.id, "steps"])
			for step: Dictionary in cue.steps:
				if step.op == "say" and Cues.expand_say(cue, step, captions).is_empty():
					errors.append([map.id, cue.id, step])
	var terrain := Terrain.TERRAIN.keys()
	terrain.sort_custom(func(a, b): return String(a) < String(b))
	print("CONTENT_INTERFACES ", JSON.stringify({
		"project": Archive.BUILTIN_PROJECT_ID, "legend": Loader.DEFAULT_LEGEND, "terrain": terrain,
		"standable": terrain.filter(Loader._is_standable), "height": [Blocks.MIN_Z, Blocks.MAX_Z],
		"doors": [Doors.MAX_PORTALS, Doors.MAX_ID, Doors.MAX_LABEL, Doors.KEYS, Doors.TARGET_KEYS],
		"cues": [Cues.OPS, Cues.TRIGGERS, Cues.WEATHERS, Cues.STYLES, Cues.LEADER_REF, Cues.NARRATOR],
		"limits": [Cues.MAX_CUTSCENES, Cues.MAX_STEPS, Cues.MAX_REF, Cues.MAX_TEXT, Cues.MAX_SECONDS],
		"errors": errors,
	}))
	quit()
