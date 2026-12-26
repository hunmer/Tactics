---
name: battlefield-from-image
description: 从等距战棋图提取地块、建筑四向图和占地，复原缺件、对照实渲、构建含 BattlefieldLoader JSON 的 game-archive 地图包。
---

# 从等距原图复原战场

工作区为 `tactical_maps/<地图ID>/`，不改游戏内置战场和资产。参照 [spec 样例](templates/map_spec_example.json) 和 [复原指南](references/restoration.md)。从原图独立记录分区数量、地块、落地锚点和关键通路到 map/restoration.json。修补旧包保留主 spec 和校准。若需保持战斗配置，修改前另存原战场 JSON。

首次按朝向 0 的实际地基标出外伸柜台、支柱、凹口和通道，排除屋檐、旗帜和投影。标定门洞与角色比例。职业 ID 从 `game/data/professions.json` 读取。

## 制作与校验

仓库根目录执行，下面的地图名与 16×10 仅为例子。已有合格素材时跳过相应生成。前两条 Python 命令使用 LibTV。

```powershell
$S = '.agents/skills/battlefield-from-image/scripts'
$id = 'ch01_silver_tear_ford'
$B = "tactical_maps/$id"
python3 "$S/extract_buildings.py" --spec "$B/spec.json" --out-dir "$B/buildings"
# 看 extracted_preview.png，检查窗洞、绳栏和栅栏缝的白底残留
python3 "$S/gen_building_rotations.py" --spec "$B/spec.json" --extracted-dir "$B/buildings/extracted" `
  --out-dir "$B/buildings/rotations" --archive-dir "$B/buildings/sheets_2048x512"
# 看 rotations_overview.png，原帧顺时针，打包默认逆时针。补做单栋传 --only 名称
python3 "$S/sample_grid.py" --image "$B/map/${id}_4k.png" --cols 16 --rows 10 --out "$B/map/grid_labeled_16x10.png"
python3 "$S/build_battlefield_json.py" --spec "$B/spec.json" --strict-scale
python3 "$S/check_restoration.py" --bundle $B --reference "$B/map/restoration.json"
```

检查 map/scale_report.json 的未标定项。自动比例用 `"scale":"auto"`。按报错坐标改 spec 后重建。自检时用 `--baseline` 核对原战场，交付压缩包加 `--zip` 指向实际成品。路线数为零表示没有验证通路。占地与比例脚本的离线测试用 `python3 -m unittest discover -s .agents/skills/battlefield-from-image/scripts`。

## 实渲

```powershell
npm --prefix game-archive run render:map -- $B
npm --prefix game-archive run render:map -- $B --quadrant 1 --out "$B/map/rendered_q1.png"
```

需要工作台依赖和 Chrome（可设 CHROME_BIN）。[语义对比](scripts/semantic_compare.py) 传 `--bundle`，复用已有 source_semantic.png 时加 `--skip-generate`，否则将生成新图。

- 检查厚度、水岸高差、拼缝、锚点、遮挡和漏件。即使 unplacedAssets 为空也可能遗漏未登记物件。修补任务交付局部双视角实渲。
- 核对实际阻挡，外伸柜台不能站人，凹口与门前可走。桥可仅用 plain 配 tile_overrides，或用启用 interior 的建筑，栏杆 `#`、桥面 `D...D`、占地同高，reveal_zoom 3.9、hide_zoom 3.8。
- 连续建筑默认 footprint，分散桌椅和营火可用 alpha 阴影。悬浮或错位走 [阴影检查](../building-shadow-check/SKILL.md)。只改投影不应改变通行。

仅按要求通过工作台「导入地图包」选择已验收目录，关联关卡并按需发布。Godot 通过 Studio 下载该版本。
