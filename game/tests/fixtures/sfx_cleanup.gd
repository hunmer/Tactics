## 契约退出时停止全局音效，等待混音线程释放播放实例。
extends RefCounted


static func release(tree: SceneTree) -> bool:
	var sfx := tree.root.get_node("Sfx")
	var pending: Array[WeakRef] = []
	for player in sfx.get_children() + sfx.ambience.get_children():
		if player is AudioStreamPlayer:
			if player.playing:
				pending.append(weakref(player.get_stream_playback()))
			player.stop()
			player.stream = null
	sfx.ambience.stop_all()
	sfx._streams.clear()
	# 场景里的独立语音播放器可能已经随节点销毁，也要留出混音时间。
	var deadline := Time.get_ticks_msec() + 1000
	for frame in 6:
		await tree.process_frame
	for playback in pending:
		while playback.get_ref() != null:
			if Time.get_ticks_msec() >= deadline:
				return false
			await tree.process_frame
	return true
