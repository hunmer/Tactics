---
name: sprite-style-transfer
description: 将人物设定图迁入 NPC 精灵画风。用 Google Flow 批量画透明像素角色，或用 LibTV 做 Q 版转换、指定姿势与 Spine/Live2D 拆件。
---

# 角色画风迁移

物品图标填空见 [item-icon-sheet](../item-icon-sheet/SKILL.md)。

## Tactics NPC 默认流程

按用户指定的平台、尺寸与人数优先。默认每批 1–5 人，新目录保存原图和结果。用同画风、体型不同的透明原生正面待机帧作参照，与目标共九格。脚本需 Pillow 和 NumPy。

```powershell
$S = '.agents/skills/sprite-style-transfer/scripts'
$B = 'gen/npc_transfer/batch01'
python3 "$S/npc_batch.py" prepare --out $B --refs elder.png painter.png hostess.png orphan.png `
  --characters '磨坊主，米帽、面粉袋' '猎户，绿兜帽、木弓' '樵夫，红帽、铁斧' '马夫，蓝衫、缰绳' '难民，紫头巾、布包'
```

查看 guide.png 和 prompt.txt 的格位、图号、道具。按 [ego-imagegen](../ego-imagegen/SKILL.md) 用 Google Flow、Nano Banana 3、1∶1、2K、每批一次一张，先附引导图，再顺序附人物设定。将原始透明 PNG 下载为 `$B/generated.png`。错位、漏画或道具串用时只重做失败角色，参照格保留原素材。

```powershell
python3 "$S/npc_batch.py" extract --input "$B/generated.png" --out $B
```

按 targets.json 提取末尾对应格。旧批次不足五人时传 `--count N`。混合年龄可逐人指定 `--heights 39 32`。对照 slot*.png、preview.png 及原图检查脸、细道具、轮廓与孤立像素。缺损从原图调整采样，避免反复缩放。多批按名单顺序合并，预览任务不改游戏。

## 其他画风、姿势与拆件

[实测](references/benchmark.md)和[示例图](README.md)供选择路线。LibTV 分支先检查 `libtv account info` 和画布绑定。若未安装或未认证，告知用户并询问替代渠道，保留本地脚本、参考图与模板，按所选渠道替换节点引用。

- 高头身原图先用 Seedream 5.5 压成 Mini 再填槽。已有 Mini 直接用 `-Stage slot`。普通填空选 box，锁定剪影、武器和翅膀选 guide，单阶段高头身用 guide 加 General image V2.1。避免用 Seedream 做低清填空，容易直接粘贴。极简画风可加 `-Passes 2` 让同一张多样本表继续简化。
- [make_slot_ref.py](scripts/make_slot_ref.py) 生成带红框的表和 .meta.json。`--mode guide` 可用 `--template-slot`、配色和 `--extras` 指定轮廓。红框与相邻角色留 8–12 px。按原表比例设 `-Ratio`，用 `Get-Help "$S/generate.ps1" -Examples` 查生成命令。
- 纯色底用 [extract_slot.py](scripts/extract_slot.py) 的 `--input --meta --out --native-auto --preview` 作边缘去底和并排验收。白甲漏抠时调低 `--tol`。透明九宫格用上方提取。
- 需要 Spine / Live2D 拆件或原格过小时，用 [make_parts_4col.py](scripts/make_parts_4col.py) 依次执行 `prep-top3 → parts-step1 → box-col4 → parts-step2 → extract-col4 --slice-parts`，其中 parts-step1/2 是 generate.ps1 的 Stage，均用 Lib Image 2.6 Pro、16∶9、2K、high。核对前三列未串色、第四列合体图和独立件齐全。
