---
name: mount-sprite-actions
description: 制作、拆分、校准和接入 Tactics 三头身坐骑序列帧。用于战马、飞龙等坐骑的八方向待机、步行、奔跑、飞行循环（每向 12 帧）、骑乘动作、上下坐骑、扬蹄、振翅、倒地、骑战剑枪、骑手与坐骑透明分层，以及攻击缩小、脚底跳动、武器脱手等排错。纯徒步攻击或只画武器时用 weapon-equip-system。
---

# 坐骑序列帧

先确定用户要的是新动作、已审稿拆层、游戏接入还是修复。只处理需要的环节。已选定的帧表直接复用。只修尺寸或握点时先测现有资源，跳到[游戏接入和验收](references/runtime.md)。

## 固定输入与范围

- 从仓库根目录运行命令。先检查 Git 暂存区、已有素材和用户授权。按动作记录坐骑、方向、动作 ID、武器、参考路径、审核原图及版本。新一轮放独立输出目录，避免把旧分层套在新稿上。
- 优先用用户指定的骑姿。工坊常在 E:\sprite-action-studio。先看 outputs、resources/64px_3h/mounts、scripts/build_riding_mounts.py。历史样例见 outputs/mount-original-20261221 下的 source0.png、source4.png，分别为战马扬蹄和飞龙咆哮。先看图再选，路径缺失时按动作搜索。
- 区分两套格式。当前侧向特殊动作每组 16 帧，朝左原画、向右整体镜像。八向待机、奔跑、飞行每方向 12 帧，按 riding_frames.gd 的 compose 和工坊生成脚本处理，不能用下面的 16 帧工具直接覆盖。
- 当前骑战映射为 horse_sword、horse_lance、wyvern_lance。新增动作不自动改变兵种授权。用户指定武器规则时再查游戏装备、技能和背包逻辑。

## 八方向循环 · 每向 12 帧

读[八向制作、换皮与入库](references/gaits.md)。按任务选用 [mount_gaits.py](scripts/mount_gaits.py) 的 guides（隔离生成裸坐骑）、mounted（工坊骑姿与遮挡、导出换皮模板）、game（验证入库后的换装合成）。裸马独立 idle 与游戏骑马待机不同，后者固定 horse_walk 第 1 帧。先检查 8 向同步 GIF，再看每方向帧条。仅做八向时到此分支完成，不走下面的 4×4 流程。

## 侧向特殊动作 · 16 帧

按[生成和拆层模板](references/generation.md)调用 LibTV General Image 3。先交付合成动画，保留完整武器。用户要求先审时停在审核点，通过后只处理已批准的版本。无须重复审核已确认的素材。

以下 PowerShell 示例假定工作目录已有 approved.png 和 Gemini 返回的 panel.png。脚本使用 Python 3 和 Pillow 9.1+，每个输出目录必须是新目录。GIF 仅预览，交付透明 PNG。

~~~powershell
$tool = '.agents/skills/mount-sprite-actions/scripts/mount_sheet.py'
$work = '.tmp/ride-v01'
python $tool review "$work/approved.png" --out "$work/review" --fps 12
python $tool split "$work/panel.png" --out "$work/raw"
python $tool verify "$work/approved.png" --layers "$work/aligned" --out "$work/export"
~~~

1. 检查 review.gif 和原图。确认动作节奏、尾帧衔接、握拳、鞍座、落脚线、翼尖和枪尖。触边警告逐帧复核。实际倒地等单程动作按游戏截点看，不强求循环。
2. 用 ego-browser 打开 Gemini 拆层。split 按左骑手、中坐骑、右武器原位裁切。无武器动作使用双联图，split 和 verify 都加 --unarmed。若 Gemini 分别输出方图，直接按文件名整理。
3. 保留 raw。将校准后的 mount.png、rider.png、weapon.png 放在 aligned，同尺寸且与原图同格。若原始拆分已符合条件，直接传 --layers "$work/raw"。校准方法见生成模板。脚本不会推测遮挡区归属。
4. verify 按坐骑、骑手、武器顺序叠加。透明度或可见 RGB 不同会返回非零、报告帧号并生成 diff.png。核对各层单独使用时有无残片、断杆、错手和缺失的遮挡补绘。合成一致只证明叠加结果。
5. 通过后按动作 ID 重命名导出的 WebP 帧条。仅在任务包含入库时接入。先验证项目契约，再按用户要求录制实战。报告审核图、独立层、运行时换装的差别和未覆盖方向。
