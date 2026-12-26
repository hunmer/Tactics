---
name: iso-tactical-map
description: 用 LibTV 和等距网格底图生成完整、无植被的 2K–8K 像素战棋地图，制作矩形棋盘、连续地表或按原图重绘。
---

# 等距战棋原图

从已绑定的 LibTV 项目运行。使用完整菱形底图约束逻辑格数、斜率和四周留白，用无植物材质表控制色彩。裁切截图会复制 HUD 或缺角，带花草的地块会污染整图。

```powershell
$S = '.agents/skills/iso-tactical-map'
Get-ChildItem "$S/assets" -Name
python3 "$S/scripts/generate_map.py" --name snow_fortress_56 --grid "$S/assets/grid_56x56.png" `
  --tiles "$S/assets/tactical_tiles_3x6.png" --grid-size 56x56 --resolution 4K --scene "双层阶梯雪堡、冰湖与两座石桥隘口"
```

自定义底图运行 [make_grid_base.py](scripts/make_grid_base.py) 的 `--cols --rows --width --height -o`，单格宽尽量达 30 px。成图约 60–80 px/格便于显示战棋线，40 px/格适合大范围连续地表。2K 起步约 28×28，4K 约 56×56，8K 约 112×112。密度翻倍时优先由引擎叠加格线。重绘沿用画布与 `--group`，传 `--layout-node` 保构图，用新名字保留前版。批量时串行创建同组节点，避免分组竞争。

[生成脚本](scripts/generate_map.py) 内置连续顶面与完整外框提示词，明确要格线时加 `--hard-grid`。查看原图 100% 的四角、底座、台阶和挡墙。各选主要地表同高无遮挡区域，沿等距双轴检查相邻 2×2 的十字缝、棋盘明暗和重复斑点。独立纹理另用同一张无光照正方形顶面原向复制四份无缝排放，不能靠翻转、模糊掩盖接缝。

只在 tactical_maps/ 工作，保持游戏内置数据不变。可玩地图转 [battlefield-from-image](../battlefield-from-image/SKILL.md)。仅按要求导入或发布。获准入 Git 的定稿精确到文件。
