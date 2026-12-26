---
name: outfit-atlas-transfer
description: Tactics 换装方案 A。把已定稿的像素装备三视图直接迁移到已有无头服装动作层，制作两张带领口锚点的横版图集、统一 16 色，并用指定角色的头部验证领口过渡和手臂遮罩。适用于批量换装、重做动作和试穿对照。
---

# 双图换装

本流程将定稿的无头装备迁入已有动作。只定款时停在三视图。需要完整人物、发型或插件拆层走 [角色动作换装](../cast-outfit-pipeline/SKILL.md)。两种图集不通用。

## 定款和准备

用透明底正面、朝左侧面、背面横排。若只有人设，用 [画风迁移](../sprite-style-transfer/SKILL.md) 先做小人比例。单格 64×64，保留大色块和暗轮廓，核对披风长度、腰带方向、靴色。色板每行一个 RRGGBB，共 16 个不同的可见色。示例是已定稿的蓝披风，换装备时替换参考、色板和描述。

```powershell
$S = '.agents/skills/outfit-atlas-transfer'
$work = "gen/mannequin/scout09_$(Get-Date -Format yyyyMMdd_HHmmss)"
python3 "$S/scripts/atlas.py" prepare $work --base hero --reference "$S/assets/scout09.png" `
  --palette "$S/assets/scout09.hex" --description '藏蓝围巾和短披风、深色轻甲、棕斜带、银方扣、棕手套与靴子'
```

[atlas.py](scripts/atlas.py) 依赖 Pillow、NumPy。多项目时两步传相同 `--plugin`。以 [游戏帧号和锚点](../../../game/data/outfit_frames.json) 为准，保留两页 guide JSON，确认粉十字位于领口，不按包围盒重排。

## 生成与试穿

仅按授权用指定渠道生成。Gemini 走 [ego-imagegen](../ego-imagegen/SKILL.md)。每页独立会话，依次传 guideN.png、同一 equipment_ref.png 和 promptN.txt。取回原生透明 original1.png、original2.png。超时回原会话查旧结果，额度或登录阻塞时保留成功页，报告缺页。

已有原图与配套引导时直接执行 `python3 "$S/scripts/atlas.py" render $work --head hero`。查看 qa.json 的零基格号。仅逐帧确认重心或底边偏差源自剪影后可加 `--reviewed`。检查粉十字残留、漏帧、空格和领口，异常先修原图。

在 64/ 和 170/ 的 compare.html 中检查正背面、侧走、跑步、倒地、举臂、近侧手臂和两页胸甲。领口过渡只用于试穿，不写回装备层。换头前备份输出目录，复跑会覆盖同名文件。保留原图和映射，不自动改动插件。
