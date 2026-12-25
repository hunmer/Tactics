## 演示数据与编辑器预览快照同形，两个地图各自声明地形与出入口。
extends RefCounted

const House = preload("res://scripts/assets/builtin_house_assets.gd")
const OUTSIDE := "35d431da-7253-42e7-838c-798fe7075540"
const INSIDE := "70f1651d-3d77-406a-b151-8c51514bb5f1"


static func document() -> Dictionary:
	var asset := House.snapshot()
	var rows := []
	rows.resize(14)
	rows.fill("................")
	var room := {
		"name": "客栈内厅", "indoor": true, "mapType": "scene",
		"rows": ["#########", "#sssssss#", "#ss#s#ss#", "#sssssss#", "#sssssss#", "####s####"],
		"doors": [{"id": "南门", "x": 4, "y": 5, "arrivalX": 4, "arrivalY": 4,
			"targetMapId": OUTSIDE, "targetDoorId": "客栈正门"}],
	}
	return {
		"id": "house_interior_demo", "name": "客栈门外", "mapKey": OUTSIDE, "mapType": "scene",
		"rows": rows, "weather": "rain", "user_assets": {asset.id: asset},
		"buildings": [{"instance_id": "home", "asset_id": asset.id, "x": 5, "y": 3, "rotation": 0}],
		"playerUnits": [{"class": "swordsman", "x": 8, "y": 11}],
		"doors": [{"id": "客栈正门", "buildingId": "home", "x": 8, "y": 9, "arrivalX": 8, "arrivalY": 10,
			"targetMapId": INSIDE, "targetDoorId": "南门"}],
		"doorMaps": {INSIDE: room},
	}
