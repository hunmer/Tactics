## 每个会话只有一个写入者。主线程管理队列和回调，后台只处理已冻结的快照。
extends RefCounted

var _thread: Thread
var _pending: Array[Dictionary] = []


func submit(write: Callable, completed: Callable) -> void:
	_pending.append({"write": write, "completed": completed})
	if _thread == null:
		_start_next()


## 读档、切换战场、结算和退出不能越过之前的自动存档。
func flush() -> void:
	while _thread != null:
		_finish(_thread)


func _start_next() -> void:
	var write: Callable = _pending[0].write
	_thread = Thread.new()
	if _thread.start(_run.bind(_thread, write)) != OK:
		# 平台不支持线程或创建失败时仍要保存。
		_complete(write.call())


func _run(thread: Thread, write: Callable) -> Dictionary:
	var result: Dictionary = write.call()
	_finish.call_deferred(thread)
	return result


func _finish(thread: Thread) -> void:
	# flush 可能已收走本次结果，延迟回调不能误收下一笔。
	if thread == _thread:
		_complete(thread.wait_to_finish())


func _complete(result: Dictionary) -> void:
	var completed: Callable = _pending.pop_front().completed
	_thread = null
	if completed.is_valid():
		completed.call(result)
	if _thread == null and not _pending.is_empty():
		_start_next()
