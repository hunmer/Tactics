---
name: mount-sprite-actions
description: 制作、拆分、校准和接入 Tactics 三头身坐骑序列帧。用于战马、飞龙等坐骑的八方向待机、步行、奔跑、飞行循环（每向 12 帧）、骑乘动作、上下坐骑、扬蹄、振翅、倒地、骑战剑枪、骑手与坐骑透明分层，以及攻击缩小、脚底跳动、武器脱手等排错。纯徒步攻击或只画武器时用 weapon-equip-system。
---

# 坐骑序列帧

核对用户指定骑姿、动作 ID、方向、武器、参考和已验收版本。工坊通常在同级 sprite-action-studio。新一轮使用新目录，定稿直接复用。仅修握点或尺寸跳到[运行时](references/runtime.md)。新增骑战动作不自动改变兵种授权。

## 八向循环

每向 12 帧，按 [八向操作](references/gaits.md) 选择 [mount_gaits.py](scripts/mount_gaits.py) 的 guides、mounted 或 game。先看同步 GIF，再查逐方向帧条。裸马 idle 和游戏骑马待机不同，后者用 horse_walk 第一帧。避免用侧向工具覆盖。

## 侧向特殊动作

每组 16 帧，原画向左，右向整体镜像。按 [生成和拆层](references/generation.md) 先做完整持械合成动画。要求先审时停在审核点，获准后只处理定稿。以下步骤按需分别执行，需 Python 和 Pillow 9.1+。

```powershell
$tool = '.agents/skills/mount-sprite-actions/scripts/mount_sheet.py'
$work = '.tmp/ride-v01'
python3 $tool review "$work/approved.png" --out "$work/review" --fps 12
python3 $tool split "$work/panel.png" --out "$work/raw"
python3 $tool verify "$work/approved.png" --layers "$work/aligned" --out "$work/export"
```

先查触边、握拳、鞍座、落脚、翼尖、枪尖和起止帧，倒地等单程动作按截点验收。Gemini 拆层时排骑手、坐骑、武器，无武器用双联图且 split、verify 都加 `--unarmed`。保留 raw，校准后同格输出 mount.png、rider.png、weapon.png 到 aligned。

verify 非零时查 diff.png 和帧号。合成一致后仍要逐层检查残片、断杆、错手和遮挡补绘。交付透明 PNG，GIF 用于预览。仅按要求以动作 ID 接入 WebP 帧条，先跑项目契约。说明独立层、合成和游戏换装的覆盖范围。
