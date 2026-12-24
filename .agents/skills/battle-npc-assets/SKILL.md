---
name: battle-npc-assets
description: 为 Tactics 普通 NPC 制作或更新战斗资产。适用于 Midjourney 选稿、LibTV Seedream 5.5 三视图与半身封面、头像和对话表情、Seed Audio 1.5 无词攻击受击死亡声、试听换稿、素材库及地图快照同步、Godot 契约验收。剧情角色日语台词使用 battle-voice-ja。
---

# 战棋 NPC 资产制作

在仓库根用 PowerShell 7 工作。先读项目 AGENTS.md，检查暂存区和工作区。保持其他任务的改动。按需求从对应环节开始，选稿只写候选目录，已指定文件或编号则直接使用。已有选稿时不重复提交生成任务。明确要求入库时把文件和实际消费路径一起验收。

## 识别范围

- 从 `gen/audio/character_samples/manifest.json` 读 project。素材库在 `game-archive/game_data/assets/<project>/library.json` 的 assets，档案根在 `game-archive/game_data/projects/<project>/`。LibTV 画布 UUID 与游戏项目 ID 分开。
- 以 kind 为 character 的资产 ID 关联。战斗单位是 `unit_*`，所有普通 NPC 还包括 `npc_*`。用当前资产库盘点，别把早期交接单数量写死。剧情角色 `char_*` 保留独立身份、语音和图集。
- 原画与选稿见 `outputs/battle_npc_portraits/index.html`。飞龙骑兵 `unit_wyvern_rider` 是完整范例。攻击试听见 `outputs/npc_attack_takes/index.html`。本轮约定男女攻击和暴击都用 F4，受击、死亡按各自声线，后续以最新选稿为准。

## 按任务选流程

1. [选稿、角色设定、切图及视觉验收](references/portraits.md) 包含 ego-browser、Midjourney、LibTV CLI 提示词和资产尺寸。
2. [无词语音制作、试听、换稿及播放](references/voices.md) 包含 Seed Audio 1.5 参数和换声脚本。只换指定槽，避免给每个角色复制音频。
3. 共用的入库步骤见下。LibTV 操作读 libtv-cli skill，全程用官方 CLI。提交前检查当前画布及同名节点，失败先查节点状态和参数，已有成功结果直接下载。不要为验证文档消耗生成额度。

## 同步与验收

- 文件放档案根的 content 下。Godot 逻辑身份 `res://assets/<key>` 对应 `content/<key>`。复用已有资源 ID，新增文件按 `content/resources.index.json` 的 nextId 分配未占用的 res_N，图片登记实际 width、height。以磁盘最新内容增量更新，保留无关项及本地未提交修改。
- 素材库角色 profile 与所有已有 `maps/*/info.json` 的 `document.user_assets[id].profile` 同步同一槽。只更新包含该角色的快照。用最终文件计算小写 SHA-256、bytes、相对档案根的 source_file，图像加 width、height，音频加 mime。保留 sample、对话、其他槽和主图。用 `game-archive/server/assets.mjs` 的 validateProfile(asset) 检查，成功返回 null。检查每个引用的文件、尺寸或时长与哈希。
- 按改动分别运行 `python3 tools/run_contracts.py --test battle_voice`、`--test wyvern_portrait`、`--test studio_dialogue_portrait`，每次仅传一个 --test。Windows 按环境指定 --godot，使用 Godot 4.7。新角色需要覆盖自身 ID 和地图，不能只跑飞龙测试。需要实机视觉验收先读 godot-debug。
- 确认退出码和日志断言，检查 git diff --check，仅提交本任务文件。报告选稿、试听或预览、入库范围、测试和仍需确认处。
