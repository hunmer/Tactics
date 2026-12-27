# 松风村模型验收

按[内置档案根目录](../../../../game-archive/game-paths.mjs)的 `buildings/<asset_id>/model.glb` 存放内嵌纹理模型。[BuildingModels.discover](../../../../game/scripts/iso/building_models.gd) 按实例找素材，用 SeedPack 和 GLTFDocument 直接读取。普通模型使用包围盒，实测标尺、备用目录等见 CALIBRATION。

- 用 `readMapEnvelope` 读取 [松风村 info.json](../../../../game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/maps/206f0f10-98e8-48dd-abdf-ebf6a63e54b4/info.json) 的完整 document，按 buildings 实例连接 user_assets。校准 sourceSha256 指原始 sheet.png，运行时 visual.source_sha256 核对 sheet.webp 字节。模型调比例时不改逻辑占地。
- 按 [cedar_pilot](../../../../game/tests/cedar_pilot_contract.gd) 仅在测试场景隔离单栋，保留其他建筑作对照。检查落地、投影、夜窗、积雪、遮挡淡化、寻路和四向回退。扩到实图时用 [village_walk](../../../../game/tests/village_walk_contract.gd) 做巡检。换地图同步修改路径、目标、实例与断言。

```powershell
python3 tools/run_contracts.py --test building_models cedar_pilot
python3 tools/run_contracts.py --test village_walk building_occlusion building_interior_visual
```

实际画面另按 [godot-debug](../../../../.dsh/skills/godot-debug/SKILL.md) 验证，加载松风村而非默认单挑。固定相机切 B 比模型与原图，沿屋前、屋后、桥面移动时切 X 旋转、V 投影，核对台基滑动、门向、屋脊、破面、叠影、遮挡恢复。普通建筑不套用桥底涉水例外。

录制依[项目实录规则](../../../../rules/game-recording.md)。只有用户明确允许命令行图形录制时才用村庄契约的 `--record-village` 模式，先保留旧帧，按实际产出核对帧数再编码。回看首尾、切换和遮挡处。固定步进不能证明实时帧率。
