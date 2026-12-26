## Studio 调试总台只校验指定档案的实时战役，禁止回退到推荐发布。
extends SceneTree

const LocalSync := preload("res://scripts/studio/studio_local_sync.gd")
const ArchivePaths := preload("res://scripts/studio/archive_paths.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		quit(1)
		return
	var local := LocalSync.new(ArchivePaths.data_root())
	var result := local.load_project(args[0], LocalSync.LIVE_VERSION)
	if not result.ok:
		quit(2)
		return
	print("STUDIO_DEBUG_CHECK " + JSON.stringify({
		"projectId": result.project_id,
		"version": result.version,
		"levelCount": result.campaign_document.levels.size(),
	}))
	quit(0)
