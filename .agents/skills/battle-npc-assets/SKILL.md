---
name: battle-npc-assets
description: 为 Tactics 普通 NPC 制作或更新战斗资产。适用于 Midjourney 选稿、LibTV Seedream 5.5 三视图与半身封面、头像和对话表情、Seed Audio 1.5 无词攻击受击死亡声、试听换稿、素材库及地图快照同步、Godot 契约验收。剧情角色日语台词使用 battle-voice-ja。
---

# 战棋 NPC 资产制作

从 gen/audio/character_samples/manifest.json 读 project，在 game-archive/game_data 的 assets/<项目>/library.json 找 kind 为 character 的 unit_* 和 npc_*。剧情角色 char_* 保持独立，日语台词走 [battle-voice-ja](../battle-voice-ja/SKILL.md)。画布 ID 与项目 ID 分开。

- [选稿、设定、切图及验收](references/portraits.md) 可参考 unit_wyvern_rider。只选稿时只写候选目录，指定稿件直接复用。
- [无词语音、试听与换稿](references/voices.md) 使用共享声库。按最近选稿替换指定槽。用 [replace_voice.py](scripts/replace_voice.py) 的 `--help` 查参数，先预览影响范围，仅获准替换时加 `--apply`。
- LibTV 操作走 libtv-cli，先核对画布、账号、同名节点。失败先查原节点状态，避免重复提交。

## 接入与验收

要求入库时按实际消费路径核对。档案项目的 content/<key> 对应游戏 res://assets/<key>。保留已有资源 ID，新文件按 resources.index.json 的 nextId 分配。核对来源、最终字节数、SHA-256、图像尺寸或音频格式。

仅同步引用该角色的素材库 profile 和地图 assets-character.json 中 user_assets（旧地图为 info.json 中的 document.user_assets） 的同一槽，保留其余字段。用 [validateProfile](../../../game-archive/server/assets.mjs) 核对。相关契约按需选择：

```powershell
python3 tools/run_contracts.py --test battle_voice wyvern_portrait studio_dialogue_portrait
```

新增角色需覆盖自身 ID 和地图。实际画面另按 godot-debug 验证。报告选稿、试听、入库范围和未核验项。
