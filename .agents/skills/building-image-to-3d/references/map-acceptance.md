# 第三章松风村 · 从北屋试投到实机走动

## 1. 导入模型，逐项匹配原图

1. 将目标 GLB 放入 `game/assets/buildings/<asset_id>/`。用 Godot 4.7 的项目导入流程导入，检查 [杉木屋导入配置](../../../../game/assets/buildings/ch03_cedar_cottage/cedar.glb.import)。参考值为 `meshes/generate_lods=false`、`meshes/force_disable_compression=true`、`gltf/embedded_image_handling=3`、`gltf/texture_map_mode=0`。确认可作为 PackedScene 加载、网格表面非空、贴图未丢失。新资产保留自己的 UID 和路径。
2. 读 [松风村 info.json](../../../../game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/maps/206f0f10-98e8-48dd-abdf-ebf6a63e54b4/info.json) 的 `document`，在内存合并同目录 `blocks.json`，按 `buildings` 查实例，按 `user_assets[asset_id]` 查原图。地图逻辑 ID 为 `ch03_pine_wind_village`，目录 UUID 只用于定位文件。
3. 在 [building_models.gd](../../../../game/scripts/iso/building_models.gd) 的 `PILOTS[地图逻辑 ID][实例 ID]` 注册模型描述。新地图还要核对战场启动时已选中该映射。不要直接替换原图或改写地图。杉木屋的北屋和南屋使用同一描述。

| 数据 | 来源与用途 |
| --- | --- |
| `config.calibration.sourceSha256` | 对 `game/assets/buildings/ch03_cedar_cottage/sheet.png` 原始字节求 SHA-256。用于网页叠图、离线标定。 |
| `sha256` | 对 [内置内容根目录](../../../../game-archive/game-paths.mjs) 下 `buildings/ch03_cedar_cottage/sheet.webp` 求 SHA-256，核对地图 `user_assets[asset_id].sha256` 和运行时 `visual.source_sha256`。不要填 PNG 或 GLB 的散列。 |
| `asset_id` 与 `path` | `ch03_cedar_cottage`，`res://assets/buildings/ch03_cedar_cottage/cedar.glb` |
| `footprint` 与 `pixels_per_meter` | 模型局部 X/Z 尺寸 `Vector2(4.063, 6.0)`，原图密度 59.515 px/m。逻辑阻挡仍是 4×4 格。 |

## 2. 校准一栋，在同机位对照

用 [cedar_pilot_contract.gd](../../../../game/tests/cedar_pilot_contract.gd) 的隔离方式，仅在测试场景把映射限定为 `ch03_cedar_north`。正常松风村已经启用全部 12 个实例，保留正式映射。确认南屋 `ch03_cedar_south` (15,14) 和其余建筑仍显示原图作为对照。

- 北屋左上格 (6,3)，rotation 为 0，地表层 0。先用 `BuildingLayout.footprint_size` 取得旋转后格数。中心为 `origin + (size − 1) / 2`，即 (7.5,4.5)。用 `Iso.visual_to_world(center, level)` 落位，模型绕 Y 轴转 `−rotation × π/2`。相机转动时模型的世界变换必须不变。
- 有标尺时按 `ppm × visual.directions[0].display_scale × scale / Iso.TILE_PIXELS` 等比缩放，`scale = 实例倍率 × (格宽 + 格深) / (原占地宽 + 原占地深)`。北屋为 `59.515 × 128 × 0.96 / 425 / 32`。无标尺时将奇数次旋转的格宽深换回局部顺序，用两轴格数与模型尺寸之比的较小值乘 `Iso.GRID_STEP`。
- 北屋视觉台基约 3.09×4.56 格。不要为贴合外轮廓调整阻挡。固定 640×512、正交 45°、缩放 3.4、焦点在地基中心上方 0.91，检查最高顶点投影 y 与原图 15 相差 ≤ 3 px。该值只适用于此机位。

## 3. 跑相关契约

从仓库根目录执行。第一行检查导入和单栋，扩到实图后再执行第二行。

```bash
python3 "tools/run_contracts.py" --test building_models cedar_pilot
python3 "tools/run_contracts.py" --test village_walk building_occlusion building_interior_visual
```

- 对比模型开启和关闭时的占地集合、绕屋路径、入口方向。测试过期指纹、模型缺失、地面高低不一、普通建筑涉水或开启室内揭露时是否回退四向图。回退后清理模型，恢复原图和地基阴影。
- 开启模型时检查没有原图、地基代理或室内家具重叠。正交与透视下分别让角色在屋前、屋后、仅脚部受遮挡、完全走出轮廓。屋后淡化，屋前和离开后恢复。检查正午、夜窗和屋面积雪状态。
- 石桥单独检查 `bridge_rows` 为 `["#####","D...D","D...D","#####"]`。护栏下允许水面，中间两行同高可通行，角色过桥时桥面不淡出。其他房屋不用桥的例外。
- 新地图应替换巡检中的路径、出生点、目标、期望实例和断言。若改动了布局或相机，再选跑 `building_layout`、`building_visual`、`isometric_camera_lifecycle`、`isometric_column_projection`。以退出码和断言判定，记录具体失败。

## 4. 在实图边走边切视角

图形验证前先读 [godot-debug](../../../../.dsh/skills/godot-debug/SKILL.md)，按项目规则使用当次获准的 Godot MCP 工具。先确认运行的是新代码和松风村实图。无参 `Battle.tscn` 会进单挑示例。可从地图编辑器打开松风村，使用「调试 → 在 Godot 测试」。首次进入时核对地图、模型数与实例 ID。

**同机位观察**　在可操作阶段，B 原位切换整图模型与四向图，X 旋转，V 切换正交与透视，滚轮推拉。先固定相机切 B，看台基、门向及屋脊高度。再沿墙角走到屋后，经过桥面，旋转一圈并反复切投影。看地基有无滑动、屋顶破洞、叠影、阴影重复、角色消失或离开后建筑没有恢复。静态对照与运动观察都要覆盖。

**可复现巡检**　[巡检脚本](../../../../game/tests/village_walk_contract.gd) 合并真实地图，预建 `Battle.tscn`，保留 8 个单位。调用 `grid.find_path` 分段寻路，`UnitSprite3D.move_along_path` 逐格移动并校验脚点和阻挡。起点 (5,15)，经西桥、南屋、北屋、矮墙到囚车旁 (22,6)。仅在内存推进，不开回合、不写存档。

松风村参考结果为 6 类、12 个模型、8840 个三角面，58 步、512 帧、相机环绕 360°，第 88、252、366 帧切换投影。检查全程变换稳定、落点正确、发生遮挡淡化且桥面保持可见。headless 只覆盖状态与断言，实际渲染需查看游戏画面。

## 5. 按需录制 GIF 或视频

仅在本轮明确允许用命令行启动临时 Godot 图形窗口录制时，才可执行下面的图形命令。旧录制许可不沿用。工具不可见时按项目规则处理，不能自动改用图形命令。先保留需要的旧帧，录制会写入同名文件。参数放在 `--` 后，不能加 `--headless`。

```bash
godot --path "game" --script "res://tests/village_walk_contract.gd" -- --record-village
```

确认本次退出码为 0、实际帧数与日志一致。当前样板在 `.tmp/ch03/frames/` 写出 960×540 的 `0000.jpg` 至 `0511.jpg`。排除旧帧混入后再编码，帧数变化时同步调整。下列命令用 `-n` 保留已有输出，复录时换文件名。

```bash
ffmpeg -n -framerate 24 -start_number 0 -i ".tmp/ch03/frames/%04d.jpg" -frames:v 512 -c:v libx264 -pix_fmt yuv420p -movflags +faststart ".tmp/ch03/songfeng-walk.mp4"
ffmpeg -n -framerate 24 -start_number 0 -i ".tmp/ch03/frames/%04d.jpg" -vf "trim=end_frame=512,fps=12,scale=640:-2:flags=lanczos,split[a][b];[a]palettegen[p];[b][p]paletteuse" -loop 0 ".tmp/ch03/songfeng-walk.gif"
```

回看首尾、三次切换前后和遮挡最重处。检查没有丢帧、花屏或着色器报错。固定步进 24 fps 用于对比画面，实时性能需另测。若只完成契约或手动观察，按实际范围报告。
