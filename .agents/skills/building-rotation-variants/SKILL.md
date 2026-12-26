---
name: building-rotation-variants
description: 用 LibTV 为建筑多方向图集换风格或材质，保留等距镜头、逐帧旋转、建筑几何和原图排版。
---

# 建筑换材质

先按每帧的前左、前右认清墙面，逐帧记录门和烟囱等不对称部件位置。样板门面依次在前左、隐藏、隐藏、前右。房型不同时换 [提示词](templates/rotation_prompt.txt)，明确只换材质、保留几何、不镜像、不调帧序。

从已绑定的项目根运行，每种风格用新节点名。命令参数见 [generate.ps1](scripts/generate.ps1)。

```powershell
$S = ".agents/skills/building-rotation-variants/scripts"
& "$S/generate.ps1" -Ref $sheet -Name house_brick -OutDir .tmp/raw -Style "red brick, terracotta roof, white quoins"
# 核对每帧朝向、机位、比例后打包
python3 "$S/pack.py" .tmp/raw/house_brick.png .tmp/brick.png --ref $sheet
python3 "$S/overview.py" .tmp/compare.png $sheet .tmp/brick.png
```

错位时用 `-ExtraRules` 写明具体帧和跨帧不变的条件，例如烟囱始终在无门后山墙上方。分离对象数量错误时重新生成。对照 compare.png 检查基线和旋向。[风格样例](references/styles.md)
