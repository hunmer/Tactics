# 四方向建筑素材

`buildings` 层每栋建筑保存一个实例。逻辑占地与图像高度分开计算。普通房屋阻挡室外移动，室内使用独立场景地图，通过[出入口](scene_portals.md)连接。桥面与城门等通道的判定见 [BuildingInterior.is_passage](../game/scripts/core/building_interior.gd)。

## 可选的三维模型

将内嵌纹理的模型放到内置档案的 `content/buildings/<asset_id>/model.glb`，重新加载战场即可。所有地图按素材查找模型，工作室带指纹后缀的素材也会查找原始目录。双钟河市仅在透视视角默认启用模型。

普通模型根据包围盒居中、贴地并按占地等比缩放，建议使用 +Y 向上、+Z 朝前。已有建筑保留尺寸标定和桥面规则。共用模型的建筑优先使用自身目录的文件。模型缺失时回退四向图。发布时重新生成 `seed_content.pck`，构建脚本自动收录新增的 `model.glb`。

共用的浮雕图 `building_relief.png` 和法线图 `cottage_normals.png` 位于档案的 `content/buildings/`，随边车包发布。房屋配方 `spacious_house/recipe.json` 仅供制作和测试使用。切图命令为 `python3 tools/pack_building_sheet.py "输入.png" "输出.png"`。

## 四向图输入格式

建筑只接受 **4:1 横排精灵图**，由四个等大正方形帧组成，从左到右为方向 0、1、2、3。描述符必须声明 `render.direction_mode="four_directions"`，并使用 `mode="full"`、`crop=null`。单图、正背两张图片、单张方向图和裁切成单帧的输入均不符合建筑契约。旧石墙正背图不再自动注册成内置建筑，也不会复制帧冒充四向。

工程内置“中世纪瞭望塔”的 sheet 实体由战棋工作室内置档案持有（`game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/content/buildings/medieval_watchtower/sheet.webp`，见 `docs/asset_entity_migration.md`），尺寸2048×512，每帧512×512。它由 `parametric-topdown-pixel-architecture` CLI 基于原配方重新导出，yaw=45°、pitch=30°、正交、四方向；材质、参数、种子与抗锯齿设置保持原配方。旧45°版本的用户库记录保留，但内置建筑分组隐藏它，使用新的30°版本。

前三章的 16 张建筑原稿保存在内置档案 `content/buildings/<建筑目录>/sheet.png`。工作室和战场沿用同目录的 `sheet.webp`，避免原稿改变已有地图的素材指纹。

## 导入与内置列表

工作台的[建筑编辑器](../game-archive/src/features/assets/editor/BuildingAssetEditor.tsx)与[占地编辑](../game-archive/src/features/assets/editor/BuildingFootprint.tsx)负责素材配置。Godot 的[内置瞭望塔注册](../game/scripts/assets/builtin_building_assets.gd)按内容寻址，保留已标定的名称、底座宽度、锚点、缩放及占地。重复注册且内容符合要求时返回 `changed=false`。

既有旧单图／正背建筑不满足新格式，库加载时隔离到旧建筑记录，不自动合成四个方向。要继续使用对应建筑，应先准备真实四向 sheet，再重新导入。

## 单帧标定与方向

```json
{
  "mode": "full",
  "crop": null,
  "direction_mode": "four_directions",
  "pivot": {"x": 0.5068258805742822, "y": 0.8142657649984744},
  "pivot_space": "frame",
  "scale": 1.0,
  "footprint": {"w": 2, "h": 2},
  "ground_width_px": 232.44195804706033
}
```

标定来自CLI预制体导出的地基投影：原点 `(259.49485,416.90407)`，台基投影宽232.44196px，菱形宽高比2:1。锚点以完整单帧画布归一化，四方向共用，避免轮廓包围盒漂移。省略 `pivot_space` 或使用 `content` 时仍相对于单帧非透明内容包围盒。不能以整张2048px sheet计算。
- `footprint.w/h`：地面矩形占地，边长 1..8。实例旋转为奇数时交换宽高。
- `ground_width_px`：单帧底座宽度；0 表示自动使用单帧内容包围盒宽度。挑檐和阳台可能超过底座，因此内置值采用232.44196px。
- `scale`：标定后的额外等比缩放，不改变逻辑占地。

底座目标投影宽度为 `16 * (w+h)` 像素；原始单帧纹理完整保留，显示几何按 `目标宽度 / ground_width_px * scale` 等比缩放，采用最近邻采样；不再提前把512px帧压缩到约141px，镜头放大时可直接采样原图细节。遮挡淡化代理沿用同一显示比例。图片平面朝向相机，不将整张 sheet 拉伸为一栋建筑。

相机只支持四个正交象限，实例 `rotation` 也为 0..3。选择帧的公式是：

```gdscript
var relative_direction := posmod(camera_quadrant - rotation, 4)
```

例如实例旋转 1 时，相机象限 0、1、2、3 分别显示帧 3、0、1、2。转实例和转相机必须用相对方向，不能直接用相机象限取帧。

## 地图与生成示例

地图 `buildings` 保存 `{instance_id, asset_id, x, y, rotation}`，`user_assets` 保存该 sheet 的完整描述符快照。`x/y` 是旋转后占地矩形的左上格，渲染锚点落在该矩形中心。放置必须全范围界内、底面等高，并且不与其他建筑重叠；建筑阻挡格不能与单位重叠。

在仓库根目录执行：

```bash
godot --headless --path game --script res://tools/prepare_building_demo.gd
```

工具直接构造快照，并校验、重写专用生成文件 `data/battlefields/building_demo.json`，不创建素材服务，不读取或修改用户素材库，不回退写入用户战场目录。默认使用工程内置 sheet，示例名称为“建筑视觉验收：中世纪瞭望塔”。`--sheet` 仅接受 `res://assets/buildings/` 内随项目分发的资源，或内置档案中以 `res://game-archive/server/seed/content/buildings/` 标识的内置 sheet（素材实体迁移后默认取后者，旧 `res://tactics-studio/…` 前缀保留兼容，见 `docs/asset_entity_migration.md`）；快照保留该来源路径并核对内容哈希，保证没有用户素材 blob 时仍能离线显示。外部绝对路径、用户目录和通过 `../` 离开建筑目录的路径均会明确拒绝。

工具仅接受一个可选格式：

```bash
godot --headless --path game --script res://tools/prepare_building_demo.gd -- --sheet=res://game-archive/server/seed/content/buildings/medieval_watchtower/sheet.webp
```

旧 `--single`、`--back` 和其他参数会明确报错并退出。单帧或双帧图片即使扩展名为 sheet，也会被尺寸校验拒绝。

## 操作与验收

放置时分别检查越界、建筑重叠、阻挡格压单位和底面高度。在[地图工作区](../game-archive/src/features/maps/MapWorkspace.tsx)保存后，用相同地图核对游戏端的占地和朝向。

建筑 billboard 的底座中心以下仍有可见像素。渲染时按不透明内容下缘计算沿正交视线的深度偏移，避免这部分穿入地面被裁掉；屏幕投影、逻辑占地与锚点不变，并保持深度测试开启。此偏移只应用于建筑，植物沿用原路径，遮挡淡化代理继承修正后的中心。

Godot 战场通过建筑遮挡控制器检测已放置的可见角色：按实际显示比例、绘制平面深度及相交区域的纹理alpha判断。建筑挡住任何角色时缓动到20%不透明度，所有角色离开后恢复；透明留白不触发，地图重建后重放目标，战斗特写锁定优先。`tests/building_occlusion_contract.gd` 覆盖四视角、实际renderer帧驱动、多角色、恢复、透明角、重建与锁定。

纯 headless 契约 `tests/builtin_building_assets_contract.gd` 覆盖首次单条注册、重复调用零写入、磁盘往返后的用户标定与改名保留、真实单帧导入拒绝、严格四向元数据和保存失败回滚。测试使用唯一临时素材库目录，不接触用户库。

人工核对四个视角下实例的四种旋转，检查底座贴地、背景透明、保存后方向和占地保持一致。进入战场检查寻路和遮挡。


## 房屋与出入口

普通房屋占地阻挡移动，缩放仅改变相机视野。桥面与城门仍保留通行格。室内使用单独编辑的场景地图，按[场景出入口](scene_portals.md)配置门口格和目标落点。
