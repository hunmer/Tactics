---
name: hd2d-battle-scene
description: 用 LibTV 生成 16∶9 侧视 HD-2D / JRPG 战斗空景，预留角色地面，或清除战斗截图中的角色与 HUD。
---

# HD-2D 战斗背景

从仓库根登录 LibTV 并核对当前画布，使用唯一节点名。空景参考控制风格和侧视镜头，色带图控制地面高度。只用前者会复制过高的前景。

```powershell
$S = ".agents/skills/hd2d-battle-scene"
& "$S/scripts/generate.ps1" -StyleRef "$S/assets/style_forest_plate.png" -LayoutRef "$S/assets/layout_default.png" `
  -Name bg_desert_v2 -OutDir tmp/hd2d_battle_bg -Scene "desert canyon at sunset, broken pillars far back, flat sand floor"
```

明确写平地，高物放远处或两端。定制色带用 [make_layout.py](scripts/make_layout.py)，同步传 `-Horizon -Ground -Fg`。空地应从画面中部延至近底，最下约 8% 内无石块、植被或火屑。用 `-ExtraRules` 排除侵入物。仅按要求将定稿移入游戏。

清理截图时只用原图作图生图参考，保留镜头、构图和光照，去掉角色、怪物、攻击效果、头像、状态栏、图标和文字。[实测](references/results.md)
