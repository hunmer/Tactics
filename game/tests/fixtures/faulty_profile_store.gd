## 战役存档故障夹具。关闭 fail_saves 后恢复实际写入，用于验证回滚与重试。
extends "res://scripts/campaign/campaign_profile_store.gd"

var fail_saves := true

func save_profile(record: Dictionary) -> Dictionary:
	if fail_saves:
		return {"ok": false, "error": "注入故障：save 失败"}
	return super.save_profile(record)
