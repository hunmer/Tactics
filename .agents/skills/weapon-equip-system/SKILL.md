---
name: weapon-equip-system
description: 制作像素武器和空手攻击序列帧，校准武器轨迹、握点及逐帧遮罩。支持默认素体离线导出、自定义角色引导填空、LibTV HappyWan 持械与擦除两轮动作及 HTML 编辑器。
---

# 持械动作与遮罩

## 角色来源

生成前检查附件和用户指定路径。来源未明确时先问是否提供精灵图或选择默认素体，等答复。已选择不重复问。自定义素材缺失或无效时说明原因，请用户补充，不能转用默认。仅修轨迹、武器或遮罩时跳过角色生成。

## 已有空手动作

仓库根执行，依赖见 [generate_attack.py](scripts/generate_attack.py)，可用 `uv run --script`。按需选择一条。

```powershell
$S = '.agents/skills/weapon-equip-system/scripts'
python3 "$S/generate_attack.py" --help
# 默认素体导出已有空手动作（离线）
python3 "$S/generate_attack.py" --action sword_slash
# 自定义角色仅排版（离线）
python3 "$S/generate_attack.py" --sheet hero.png --rows '14,15,-2,-16' --action sword_slash --prepare-only
```

自定义角色按 [sprite-style-transfer](../sprite-style-transfer/SKILL.md) 的轮廓引导法选同朝向参考行。负数表示镜像。保留原画风，动作引导只用空手帧。自备动作传 `--pose-dir`。检查 rows.png、guide.png 和 layout.json 帧序后，按需去掉 `--prepare-only` 调用已绑定的 LibTV General Image 3。若不可用，告知用户并询问替代方案。离线重切用同样参数加 `--result 完整生成网格.png`。

保留原图。核对 strip.png 和 preview.gif 的方向、重心、换手、残留武器、漏帧与串格。角色样片独立保存。分层预览按当前角色校准挂点和遮挡，另导出持械 GIF。战斧和战锤起势应向右下自然下垂。

## 新武器或缺动作

1. 参照现有描边和光照，用 Seedream 5.5 图生图生成 1∶1、2K、透明九宫格武器。尖端朝上、握柄在下，弓弦在左，无文字、格线或阴影。用 `python3 "$S/slice_weapons.py" sheet.png --out-dir tools/weapon_equip/assets/weapons` 切分。先检查输出目录并保留已有成果。
2. 用 [素体网格](resources/mannequin_grid_3x3_1080.png) 配合武器做首帧，锁定白底和格位。第零帧就要持对应武器，否则挥击时武器会突然出现。九格动作顺序见 [video_to_sprites.py](scripts/video_to_sprites.py) 的 ACTIONS。
3. LibTV HappyWan 第一轮用 mixed2video、1∶1、480P、5 秒、无声，传持械首帧。强调自然受力、纯白底，无斩击特效和阴影。运行 `python3 "$S/split_grid_video.py" r1.mp4 --out-dir .tmp/r1 --samples 12`。检查 timeline_3x3.png 和 index.html，要求 loopDiff ≤ 1、无特效、衣发幻觉或跨格。**停下等待人工审核。**
4. 第一轮批准后，第二轮以第一轮节点为直接参考，HappyWan videoEdit2video、adaptive、480P、duration=0、无声。移除所有武器，补全手臂和白底，逐帧保持握姿、动作、位置和节奏。分切到 .tmp/r2，复查无残留。

## 轨迹和遮罩

只对逐帧对齐的两轮素体执行差分拟合。脚本会写入正式资产和轨迹，先核对范围，保留手调版本。示例只拟合单个动作。

```powershell
$A = 'tools/weapon_equip/assets'
python3 "$S/video_to_sprites.py" --cells-dir .tmp/r1/cells --out-dir "$A/sprites_r1" --fps 10 --white-thresh 228
python3 "$S/video_to_sprites.py" --cells-dir .tmp/r2/cells --out-dir "$A/sprites" --fps 10 --white-thresh 228
python3 "$S/compare_and_export.py" --auto-fit sword_slash --action sword_slash
python3 "$S/build_editor_bundle.py"
```

在 [编辑器](../../../tools/weapon_equip/editor.html) 选武器与联动动作，开 R1 参考，逐帧对照握点、角度、缩放、翻转和前后层。用 B 画笔和 X 橡皮标出需要遮挡武器的手臂或躯干，透明背景不遮挡。导出 weapon_attach_data.json 或融合帧条。手调后仅传 `--action` 重出三行对比并重建编辑器包。
