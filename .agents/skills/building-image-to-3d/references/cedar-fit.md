# 第三章杉木屋 · 四向图反推与 GLB 导出

## 1. 重开样板，核对坐标

使用 Node.js 22.12 以上。首次缺依赖时运行 `npm --prefix "game-archive" ci`，再运行 `npm --prefix "game-archive" run dev`。打开 [本地工作室](http://localhost:5173)，进入档案 → 插件 → 参数化建筑编辑器 → 杉木屋反推。若自动加载失败，手动导入 [样板配方](../../../../game-archive/game_data/plugins/parametric-topdown-pixel-architecture/samples/ch03_cedar_cottage/recipe.json)。

点「叠加四向原图」选择 [sheet.png](../../../../game/assets/buildings/ch03_cedar_cottage/sheet.png)。插件会核对 PNG 的 SHA-256。重开配方后需重选原图。杉木屋按钮固定加载此样板。不同资产需要自己的标记和配方。

原图横排 2048×512，四帧各 512×512。帧内原点在左上，向右为 x 正向，向下为 y 正向。整图坐标减去 `(帧号 × 512, 0)` 得局部坐标。这里没有镜像，正交相机基准偏航 45°，反向排列。模型 Y 向上，入口在 +X 长墙。

| 帧 | 偏航 | 左基角 L | 近基角 N | 右基角 R | 门、窗中心 |
| --- | ---: | --- | --- | --- | --- |
| 0 | 45° | (44,383) | (215,467) | (467,343) | (310,363)、(394,268) |
| 1 | −45° | (44,343) | (297,467) | (468,383) | 背墙，不标 |
| 2 | −135° | (44,383) | (215,467) | (467,343) | 背墙，不标 |
| 3 | 135° | (44,343) | (297,467) | (468,383) | (142,324)、(231,330) |

切换「预览方向」，拉动原图不透明度，选择标记后在预览单击修正。按顺序取左基角、近基角、右基角、近石基顶、近檐底、近脊顶、远脊顶。帧 0 和 3 再取门中心、窗中心。点数为 9、7、7、9。基角取台基外轮廓，避开内凹门槛和投影。帧 0 的第 4 至 7 点依次为 (215,408)、(220,321)、(122,158)、(372,32)。

## 2. 把标记变成参数

选择方向 0 作为「门窗定位主视图」，点「按标记重新拟合尺寸与视角」。这会覆盖尺寸和相机，需保留手调值时先导出 JSON。画稿中方向 3 的门窗与方向 0 推算值相差约 10、18 px。保留一扇门和一扇窗，在副视图记录偏差。可切到方向 3 重拟合后比较或撤销。

[cedar.js](../../../../game-archive/game_data/plugins/parametric-topdown-pixel-architecture/js/cedar.js) 的 `TB.Cedar.fit(points, primary)` 按以下关系解算。适用于此正交、45°、共用构图的矩形台基。长墙 6 m 是人为标尺，图片本身无法确定绝对米数。

1. 取两边的水平投影。偶数帧长边为 `Rx − Nx`，短边为 `Nx − Lx`，奇数帧互换。四帧分别求均值得 `Lpx = 252.5`、`Spx = 171`。
2. 设 `u = Lpx / 6`，则 `depth = Spx / u`，`ppm = √2 × u`。求 `s = mean(2Ny − Ly − Ry) / (Lpx + Spx)`，相机俯角为 `asin(s)`。每米竖向投影为 `v = ppm × √(1 − s²)`。若解超界，回查点序、透视、缩放和帧序。
3. 地面中心为 `(256, A)`，其中 `A = mean((Ly + Ry) / 2) = 363`。石基高为 `mean(Ny − 近石基顶y) / v`。近檐横向相对 N 的偏移按偶正奇负求均值，除以 u 后加端部外伸 0.15 m，得伸檐 e。
4. 令 `span = depth / 2 + e`，檐底高度 `top = (A + (3.15 + span) × u × s − mean(近檐底y)) / v`。墙高为 top 减石基高。脊顶高度 `ridge = (A − mean((近脊顶y + 远脊顶y) / 2)) / v`。屋面坡角为 `atan((ridge − top − 0.31) / span)`。角度最终转为度。3.15 是半长加端部外伸，0.31 是这套屋脊的构造修正。
5. 门窗中心反投影到同一立面。令 `f = depth / 2 + 0.055`，方向 0 取 `k = −1`，方向 3 取 `k = 1`。每个中心 (x,y) 对应沿墙偏移 `t = (x − 256) / u + k × f`，高度 `h = (A + (f + k × t) × s × u − y) / v`。门高为 `2 × (h门 − 0.09)`，窗台为 `h窗 − 0.52`。换模板时按实际门槛、窗高、面板厚度修正。

用下列命令在仓库根目录只读复算，不需要 FFmpeg。修改样板前可先核对结果。

```bash
node --input-type=module <<'JS'
import { readFile } from "node:fs/promises"
const root = "./game-archive/game_data/plugins/parametric-topdown-pixel-architecture"
for (const name of ["util", "cedar"]) await import(root + "/js/" + name + ".js")
const { config } = JSON.parse(await readFile(root + "/samples/ch03_cedar_cottage/recipe.json"))
const { points, primary } = config.calibration
console.log(globalThis.TB.Cedar.fit(points, primary))
JS
```

| 字段 | 杉木屋参考值 |
| --- | --- |
| `config.view` | 相机 pitch 29.416°，pixelsPerMeter 59.515，centerY 2.064，reverse 为 true |
| `config.params` | template 为 cedar-gable，width 6，depth 4.063，baseHeight 1.128，wallHeight 1.845 |
| 屋面 | eave 0.269，屋面 pitch 39.129° |
| 开口 | doorX −0.804，doorHeight 2.125，windowX 1.193，sill 1.669 |

**迁移到另一栋双坡屋**　若满足相同的取点与相机条件，先复制样板 JSON，用新图的帧内点替换 `config.calibration.points`，指定 `primary`，用新 PNG 的 SHA-256 更新 `sourceSha256`。删除或更新旧拆图的 `atlasSha256`、`model`、`project`、`node` 来源信息。将上面命令中的读取路径指向副本，复算后把返回的 `params` 同步到 `profile.params` 和 `config.params`，把 `view` 写入 `config.view`，再从网页「导入配方」打开副本并叠加新图。若门窗换墙、点数改变或多层错落，调整模板及 `js/app.js` 的标记校验与控件，别用假坐标凑齐点数。

## 3. 生成几何与部件材质

- 用 `TB.Cedar.build(config.params)` 构建地基、墙、山墙、柱梁、带厚度的双坡瓦片、屋脊和门窗。以台基底面中心为原点。模板内部绕 Y 旋转 90°，最终 `setFootprint(depth, width)` 给出 X/Z 尺寸 [4.063, 6]。门在 +X。换建筑时从局部构件生成并封住屋底、檐底和背面，避免将包含两面墙和屋顶的整帧贴到立面。
- 只做结构时复用已有材质或给每个角色提供纯色占位图。样板脚本会读取所有角色的内嵌 PNG，不能直接删掉 `partOverrides`。
- 需要拆图时，先用原图中无遮挡的平面。按左上、右上、右下、左下取点，用 [fit-cedar.mjs](../../../../game-archive/scripts/fit-cedar.mjs) 的 `samplePlane` 从正方形 UV 双线性映射到源四边形，检查透明背景和相邻构件污染。屋面取帧 0 的 (136,189)、(397,58)、(481,189)、(219,318)，石基取帧 1。透视图先校正。
- 可选用已获授权的 LibTV General Image 3 拆出其余部件。要求正视、无透视、去环境阴影、独立分区、保留木纹和像素比例。将干净区域分别裁为 `wall / wood / trim / roof_edge / accent / door / window`。新图集重测裁框，留意梁柱纹理方向和门窗唯一性。已有配方可直接复用九组贴图，无需上传或重新生成。

## 4. 保存、导出与验证

网页端导出配方 JSON，重导入试改窗位置和坡度，确认窗与屋面变化且门未移动。点「导出 3D 模型 · GLB」下载模型。下载不会写入档案或地图，也不会更新仓库里的样板。要离线复现手调值，确保目标脚本读取刚保存的配方，`profile.params` 与 `config.params` 一致，保留 `config.view`、`calibration` 和 `partOverrides`。

**写入范围**　仅在需要重建杉木屋时运行下列第一条命令。它使用 FFmpeg 解码，读取现有配方，生成对照图，通过门槛后覆盖 [cedar.glb](../../../../game/assets/buildings/ch03_cedar_cottage/cedar.glb)。无参运行不会重拟合。若追加 2048×2048 拆图路径，会先按内置标记和固定裁框重写样板配方，丢失手调值。新建筑应先改副本的 ID、输入、标记、裁框、配方与输出路径。

```bash
node "game-archive/scripts/fit-cedar.mjs"
node --test "game-archive/test/parametric-buildings.test.mjs"
```

- 看 `.tmp/cedar/comparison.png` 的原图、模型四向、斜角三排。另有 `four.png` 和 `angles.png`。每帧以 alpha ≥ 128 求轮廓交并比，计算三个可见基角投影到标记的平均欧氏距离。杉木屋逐帧要求 IoU ≥ 0.90 且均差 ≤ 4 px。历史四帧分别为 0.978、0.981、0.982、0.978，均差 0.414、0.253、0.414、0.253 px。标记参与了拟合，另看 22.5°、67.5°、112.5°、157.5° 的接缝与背面。
- [GLB 导出器](../../../../game-archive/game_data/plugins/parametric-topdown-pixel-architecture/js/glb.js) 负责三角形绕序和角色分组，保留 UV、顶点色、最近邻重复采样、双面无光照和内嵌 PNG。复用 `TB.exportGlb(mesh, tiles, encodePng, extras)`，检查顶点有限、索引有效、法线方向、`meshes[0].extras` 的 footprint、entrance、up 及来源。样板为 398 个三角面、9 组材质。
- Node 契约核对样板标记复算、原图指纹、门窗可见性和实际 GLB 几何。若有意保留手调差异，应明确记录覆盖值并分别验证拟合基线与最终模型。新资产需增加对应断言，现有样板测试不会自动覆盖它。
