# 换机交接与开发计划 · 四向建筑图转可编辑三维建筑

2026-12-15 ｜ Tactics 与 game-asset-canvas ｜ 方案 A 已实现，三维导出及图片反推待开发

## 一、接下来先做什么

**保留方案 A。先用一份已有配方验证三维建筑能钉在地图上，再做图片反推。** 第一轮只交付一栋可转动观察的样板、一段同机位对比和测试结果。先把“模型能否正确落地”和“图片能否还原”分开验证。后续只替换通过验收的建筑。

用户想保留原来的像素美术、正交与透视两种视角、V 切换和战棋占地规则。角色与草木继续用精灵。建筑在世界中固定，移动或旋转相机时能看到连续变化的侧面、屋顶、前后遮挡。参考视频只用于观察视觉目标，开发与验收用项目自己的资产。

### 已经查明

- 当前 [建筑选择](../game/scripts/iso/battlefield_renderer.gd) 按相机象限和实例旋转，从四张完整的等距图选一张。[建筑着色器](../game/shaders/battle_roof.gdshaderinc) 用相机基向量转动整张平面。深度图只挪动轮廓内的纹理，法线参与照明，地面接触阴影按占地生成。逻辑格没有随镜头移动，画面上的柱脚和阴影却可能发生相对滑动。单独关闭视差或加深阴影只能缓解部分观感。
- 杉木屋每张图都带屋顶和两面墙。直接将四张图贴在盒子上会重复投影。用 [地基检查工具](../.agents/skills/building-shadow-check/SKILL.md) 对帧 0 人工取点，杉木屋 1/4、大帐 10/11 个采样点落在占地内。这里只是平地、静态、少量手选点的诊断，未测量运行时漂移量。不要据此扩大阻挡格。
- 工坊的 `src/vendor/parametric-topdown-pixel-architecture/js/geometry.js` 中 `TB.buildBuilding(profile)` 已返回各材质的顶点、UV、法线、颜色、地基尺寸和包围盒。`src/utils/pixel-building.js` 继续调用 `TB.renderFrame`，最终交付图片。现有 `js/godot.js` 导出的场景使用 StaticBody2D、Sprite2D 等二维节点。尚无经过本项目验证的三维导出路径。
- 旧 [住宅配方](../game/assets/buildings/spacious_house/recipe.json) 和 [瞭望塔配方](../game/assets/buildings/medieval_watchtower/recipe.json) 可直接生成网格。松风村 [杉木屋](../game/assets/buildings/ch03_cedar_cottage/sheet.png) 和 [石板屋](../game/assets/buildings/ch03_slate_cottage/sheet.png) 的 2048×512 PNG 只有图像块，归档 WebP 也未找到 `topdown:recipe`。后两栋只能拟合一份新的、可编辑的近似配方。生成图可能在不同方向画出矛盾的门窗。
- 旧配方引用 `castle_medieval`、`custom-atlas`、`geometry=gothic`。两个仓库里未找到对应的完整自定义风格包。原工坊如果仍能访问，在使用该风格的浏览器或工坊实例执行“导出全部风格”，保存含图集的 JSON，换机后再“导入风格包”。旧 CLI 使用的独立风格文件也值得保留。缺图集时可先用测试材质或现有源图，不能把网格通过当作原美术已还原。

### 回退决策

| 既有部分 | 当前处理 | 将来换成三维建筑时 |
| --- | --- | --- |
| V 切换、默认正交、透视拖拽、缩放、交互和相关测试 | 保留 | 两种投影看同一份模型。切换按键只操作相机 |
| 旧四向帧、法线、视差、夜间窗灯、遮挡淡化 | 保留作兼容与对照，暂缓扩大贴图烘焙 | 仅未迁移或加载失败的实例走旧路径。需要单独比对时可在实验中将 UV 偏移强度置零，保留照明与窗灯 |
| 地基接触阴影、太阳投影、角色遮挡 | 保留旧逻辑 | 按实例选择一套投影与遮挡，防止重影、亮度叠加或角色被误遮挡 |
| 手动校准过的占地、旋转、阻挡、室内数据、地图与存档 | 保持原值 | 网格适配地图。逻辑尺寸变更单独评估，不随视觉参数改动 |
| 临时 GIF 脚本、录制机位、隐藏敌人等 | 仅在临时目录使用，没改地图 | 正式验收恢复界面、角色、敌人及正常交互 |

`882454f` 将相机、材质和测试放在同一次提交中。整体撤销会同时丢失双相机，原有广告牌机制仍然存在。首选回退粒度是移除实验实例映射或关闭实验开关。新增导出、渲染接入、单栋资产各自提交，这样回退可只撤出错的部分。

## 二、换机恢复

### 代码与文件

| 位置 | 交接基线 |
| --- | --- |
| Tactics | 旧机 `E:/Tactics`。本地记录的上游基线 `79f8dc4652136503e520172406ff3ed98c6c7e83`，方案 A `882454f4708d4b2515de9ca0866e56927794cd06`，再加本文提交。没有自动推送 |
| game-asset-canvas | 旧机 `E:/game-asset-canvas`，检查版本 `faf50d06bd232aa6bb37c4df8462e3166b9fae65`。本地记录的 origin/main 为 `6c1cf53`，多一笔与建筑无关的特效提交。未修改此仓库 |
| 运行素材 | `game/assets/buildings/building_relief.png`、`cottage_normals.png` 和导入设置均已入库。运行无需重新生图。归档项目目录在 `game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/` |
| 仅重烘焙时需要 | [烘焙脚本](../tools/bake_building_relief.mjs) 读取 `.tmp/大帐-深度图.png`、`.tmp/ch03_cedar_cottage-法线.png`、`.tmp/ch03_slate_cottage-法线.png` 及归档源图。三张临时输入另存换机包，不必提交或重新付费生成 |

1. 复制两个完整工作目录（含隐藏的 `.git`），或从各自仓库重新克隆并补入 Tactics 本地提交。新机盘符可改。不要用只有远端基线的新目录覆盖旧机工作区。换机包是增量备份，不能代替两个仓库。若拿到了完整本地提交，跳过导入。
2. 从新机 Tactics 仓库根检查 `git status --short --branch`、`git log -3 --oneline` 与 `git cat-file -t 882454f`。若缺失，按包内 START-HERE.md 先验证 bundle，再把快照取到独立分支。仅在工作区干净且允许快进时合并，分叉时保留双方历史。
3. 建议沿用 Windows PowerShell 7、Node 24、Python 3、Godot 4.7.2 稳定版 GL Compatibility。工程根为 `game/`。在新机设置 `GODOT` 指向实际的控制台可执行文件。首次由 runner 预热资源，不要搬旧机的 `.godot` 缓存。FFmpeg 用于重烘焙和视频，Chrome 用于离线地基检查。
4. 在两个仓库分别检查暂存区。按 [项目规则](../AGENTS.md) 执行代码测试。画面调试前读 [godot-debug](../.dsh/skills/godot-debug/SKILL.md)，再按新会话的授权走桥接。旧机临时命令行录制许可只覆盖那次录制。

### 基线验证

在 Tactics 根执行。若新机的 Python 3 命令为 `py -3`，替换 `python3` 即可。

```powershell
git status --short --branch
git log -3 --oneline
$env:GODOT = 'D:/Godot/Godot_v4.7.2-stable_win64_console.exe'
python3 tools/run_contracts.py --test isometric_camera_lifecycle isometric_column_projection campaign_town_movement battle_environment battle_presentation_hooks building_occlusion building_layout building_visual
```

旧机在已有导入缓存上用 `--no-warmup` 复测这 8 项全部通过。它们覆盖存量相机、布局、遮挡与表现契约，三维接入还需要下文的新测试。旧机两段视频使用临时机位，雪村隐藏了敌人，退出时记录过 ObjectDB 残留警告，不能据此推断正式场景已无泄漏。

换机包中的 `verify-recipes.cjs` 可离线检查旧配方。用原始 `recipe.profile` 调用上述版本的生成器，住宅 768 个三角形、9 组材质、地基 8.24×8.24，瞭望塔 1850 个三角形、8 组材质、地基 4.24×4.24，最低 Y 都是 0。当前生成器在写每个顶点时增加一次 `mesh.triangles`，实际三角数应按各组 `pos.length / 9` 相加。这只是几何基线，仍需比对方向、风格和成图。

## 三、分阶段实施

### 第 1 步 · 用旧住宅打通三维导出

**产出**　独立的几何导出函数、一份住宅 GLB、校准说明和小型测试。先不开发识图界面。

- 在 game-asset-canvas 的 `src/utils/pixel-building.js` 附近增加独立适配层。复用既有 profile、网格和各角色材质，保持现有 PNG、四向图集、配方和 2D 预制体导出接口可用。核查现有依赖后选择 GLB 写入方式，先做离线导出测试。
- 按角色读取 `mesh.roles` 的 `pos / nrm / uv / tint`。确认三角形绕序、法线和 UV 方向，特别检查屋面背面、屋檐、门窗与山墙。先用有方向标志的测试纹理。保留像素最近邻、UV 重复和顶点色。若合并图集要处理 UV 跨界与边缘渗色。
- 导出坐标保留 Y 向上、地基中心为原点、入口方向有标记。以 `mesh.footprint` 做地基标尺。包围盒包含屋檐和台阶，不可直接当阻挡面积。用不对称门窗检查镜像与 90° 偏差。
- 保留一份可重建的配方、原始图或风格包、源文件指纹、生成器版本、地基尺寸、朝向、材质对应表。GLB 是交付给 Godot 的渲染产物。缺风格包时标明替代材质，避免静默改掉配方。

**通过条件**　两份旧配方都能生成有限数值且长度一致的顶点属性。样板在 Godot 中可从正背面及斜角观察，屋面没有缺面，门窗未镜像，地基中心和最低点明确。变更宽度或屋顶坡度后能再导出，旧版 PNG 输出不受影响。

### 第 2 步 · 在 Tactics 做固定地基样板

**产出**　单栋测试场景、可按实例切换的旧图与模型对照、V 键切换录像。先用旧住宅的室外外观，避免提前改动可进入房屋的室内逻辑。

- 用固定相机轨迹和同一场地，分别跑旧四向图与新模型。新建小型模型实例管理脚本，放在稳定的地图世界节点下。按实例 ID 管理创建、刷新、销毁。不要挂到 Camera3D，模型材质不使用广告牌矩阵。相机改变象限时不可重建或旋转已放置的模型。
- 在 [battlefield_renderer.gd](../game/scripts/iso/battlefield_renderer.gd) 的建筑登记与生成处按实例分流。第一轮通过独立的实验映射关联素材 ID、源图指纹、模型路径。只有模型加载、定位成功才跳过该实例原有的立绘及重复投影。禁用、缺文件、映射过期或加载失败时只显示旧图一次。地图 JSON 与战斗存档先保持不变。
- 复用 [占地规则](../game/scripts/core/building_layout.gd) 和 [坐标转换](../game/scripts/iso/iso_projection_3d.gd)。实例左上格加旋转后宽高减一的一半得到基准中心，取地表实际高度，沿用实例朝向。每格边长为 `GRID_STEP`。旧住宅的 6×6 格和 8.24×8.24 台基给出初始等比缩放 `6 × GRID_STEP / 8.24`。非正方形优先拟合长宽比，不能为了填满格子拉伸。斜坡及跨高度先检测并回退。
- 第二种投影与当前 V 输入保持一致。旧 [遮挡判断](../game/scripts/iso/building_occlusion_controller.gd) 依赖精灵透明像素，需为三维部分单独处理。先验证实际深度遮挡，再接入角色被挡时淡化及室内揭露。灯光、窗户自发光、积雪使用独立的墙、屋顶和窗材质，避免将旧四向贴图的 UV 偏移再套到模型上。

**通过条件**　从地基选四角标记，在同一地图焦点下平移、缩放、围绕建筑观察、切换 V 并返回。比较模型台基角与对应世界地面参考点各自投影后的距离。两者应一起移动，禁止用屏幕绝对坐标静止作验收。首轮建议 1280×800 下对齐后的标记漂移不超过 2 像素；这是试验目标，尚未实测。模型的世界变换、实例数、阻挡格、选格与行走路径保持稳定。切换回旧路径无残影。

### 第 3 步 · 杉木屋四向图半自动复原

**产出**　一份独立的可编辑配方、四向标注、拟合对照及纹理。先跑离线样本，通过后再接工坊 UI。

1. 输入 `ch03_cedar_cottage/sheet.png`，保留透明边界，按 512×512 拆帧。优先读 `topdown:recipe` 或同目录配方；只有图片时记录帧顺序、镜像、地基基准、共享缩放与各帧留白。地图的 4×4 是逻辑占地，不能直接当作真实墙体比例。
2. 用不对称的门窗判定正面和左右方向。四张图是斜向视角，每张通常见两面墙。标出台基可见角、墙角、屋檐端点、屋脊两端和门窗边框。初始相机用旧住宅的正交、俯角 30°、起始方位 45°、间隔 90°。这是初值，需要用平行边和角点验证。
3. 先选单层双坡屋顶模板。利用现有 `width / depth / floors / pitch / eave / roof / windows` 调整轮廓。现有 `buildHouse5` 的基座高度 0.36、层高 2.8 和窗列规则会限制拟合。只有残差证明确有必要时才增加独立层高、基座高、按墙定位的门窗参数，旧配方继续使用原默认值。
4. 用 `TB.prepareView` 与 `TB.renderFrame` 回渲染同一网格的四个视角。先调共享比例和主体，再调屋顶和细节。逐帧显示轮廓交并比、台基角点像素偏差、屋脊和门窗对照。只允许小幅校正裁剪偏移，避免每帧单独拉伸掩盖几何错误。存在冲突时标出具体的墙或窗口，保留人工选定的主视图约束。
5. 将可见墙面和屋面按角点反投影到各自平面，统一像素密度。相邻视角交叉补全，去除原图中方向性明暗和重复描边，把门窗独立为可定位的部件。缺失面可先用同材质平铺，确有必要再用图像模型补全。第一次拟合不依赖外部生成服务。
6. 在工坊增加“导入四向图 → 校准角点 → 原图叠加 → 调参 → 保存与导出”。保留手动修正、撤销和重开后的结果。存储原图哈希、关键点、主视图和人工覆盖值，避免反复重做。

**通过条件**　对 512 像素帧，建议初始目标为每帧主体轮廓交并比至少 0.90、可见地基角点平均误差不超过 4 像素。主体遮罩口径须一致，单列门窗冲突和最差帧。目标用于筛查，不能保证由 AI 绘制的四面严格一致。若无法满足，先调整模板或人工校准，留用原图。另验收非来源角度 22.5°、67.5° 等中间视角，无贴图翻转、破洞、重复门窗或明显接缝。重开配方调整屋顶坡度和窗位后，四向图与 GLB 同步更新。

### 第 4 步 · 实图试投与扩展

- 优先选择 [松风村](../game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/maps/206f0f10-98e8-48dd-abdf-ebf6a63e54b4/info.json) 的 `ch03_cedar_north`（6,3）做试点。同图 `ch03_cedar_south`（15,14）先保留旧图，随后验证同素材多实例。检查四个朝向、昼夜、雪天、近远景和镜头推拉。录制同机位旧图与模型的对照，附模型数、三角数、绘制调用、帧耗时与显存变化。
- 通过后再做石板屋，验证同一模板能复用。最后评估 [松溪行营](../game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/maps/39bc1e21-5e2b-48a1-b1db-ee66c86b96a7/info.json) 的 `pine_command_13_13`。帐布、撑杆、拉绳、木箱、桌椅要拆开决定建模或保留精灵，不能硬套民宅模板。
- 新增契约覆盖按实例回退、同材质多实例、模型与旧图不重复绘制、象限切换世界坐标稳定、地图刷新清理、室内外切换和路径一致。运行第二节的 8 项，再按需要追加 `building_interior`、`building_interior_visual`。新机测量性能基线后决定批量化范围。

## 四、可直接复制给新会话的任务

> 请先读 Tactics/AGENTS.md 和 handoff/2026-12-15-parametric-buildings.md，检查 Tactics 与 game-asset-canvas 当前版本、工作区和旧住宅配方。保留 882454f 的 V 切换和四向贴图回退。先完成第 1 步，用 spacious_house 的 recipe.json 复用 TB.buildBuilding 导出 GLB，并校验地基中心、朝向、UV、法线和材质。再做第 2 步的单栋独立场景和双相机验证。记录缺失的自定义材质及替代办法。不要直接改正式地图、批量替换建筑或先做生成模型调用。先交付三维样板、同机位对照和测试记录。

## 首轮实施记录

- [网页端插件](../game-archive/game_data/plugins/parametric-topdown-pixel-architecture/plugin.json) 来自本机 game-asset-canvas 的 `6c1cf53` 工作目录，保留原许可证和内嵌图集。适配代码在 Tactics 内。默认公共插件按目录发现，操作见[工作室说明](../game-archive/README.md#参数化建筑编辑器)。
- [旧住宅模型](../game/assets/buildings/spacious_house/sample.glb) 使用原始 `recipe.profile`。缺少 `castle_medieval` 自定义图集，样板用内置 `gothic` 图集。网页导入同 ID 的原始风格包可替换临时材质。离线脚本固定使用替代图集。GLB 的 `meshes[0].extras` 记录配方、源图、几何生成器和替代图集的 SHA-256。每个 primitive 对应同名角色材质和独立 PNG，最近邻重复采样，双面无光照，保留顶点色。导出时反转三角形绕序，UV 沿用左上原点。
- [独立样板](../game/scenes/BuildingSample.tscn) 仅在本场景的住宅快照关闭室内揭露。入口朝 +Z，Y 向上，台基底面中心为原点。6×6 格从 (5,5) 开始，中心 (7.5,7.5)，地表层 1，等比缩放为 `6 × GRID_STEP / 8.24`。保留原有地基阴影代理，模型不重复投影。未映射、图像指纹不符、模型不可用、跨高度、可进入建筑都沿用旧图。首轮未启用正式地图映射，后续北屋试投见末节。
- 在 Godot 中运行样板，空格自动环绕，左拖旋转、右拖平移、滚轮缩放，B 原位切换模型与旧图，V 切换投影。同机位视频使用网页 WebGL 加载原 WebP 与实际 GLB，展示两种投影下的台基对齐，不包含 Godot 光照、视差和角色遮挡。尚未录制 Godot 图形运行态。
- 2026-12-15 在 Node 22.14、Godot 4.7.1 验证。网页生产构建通过，19 项 Node 测试、10 项 Godot 契约通过。Chrome 沙箱内导入配方、修改宽度后重导出、PNG 回读、四向 ZIP、2D 预制体、风格增删通过。旧住宅 768 面、9 组材质，瞭望塔 1850 面、8 组材质。1280×800 下 48 个相机状态，实际网格四角相对地面参考点的最大投影误差为 0.000000 px。结果仅覆盖几何投影。退出时有两项 MP3 对象残留警告，原建筑契约也有相同数量的警告。

在仓库根目录复现。重建 GLB 需要 FFmpeg，网页插件自身无需 FFmpeg。

```bash
node "game-archive/scripts/export-house.mjs"
node --test "game-archive/test/parametric-buildings.test.mjs" "game-archive/server/editor-plugins.test.mjs" "game-archive/src/plugins/plugins.test.mjs"
python3 "tools/run_contracts.py" --test building_models isometric_camera_lifecycle isometric_column_projection campaign_town_movement battle_environment battle_presentation_hooks building_occlusion building_layout building_visual building_interior_visual
```

## 杉木屋反推记录

[四向原图](../game/assets/buildings/ch03_cedar_cottage/sheet.png) · [带纹理配方](../game-archive/game_data/plugins/parametric-topdown-pixel-architecture/samples/ch03_cedar_cottage/recipe.json) · [三维模型](../game/assets/buildings/ch03_cedar_cottage/cedar.glb) · [LibTV 拆图画布](https://www.liblib.tv/canvas?projectId=317a84da26544f4388ba0569444e0fb0)

在参数化建筑编辑器点「杉木屋反推」，加载单层双坡模板。点「叠加四向原图」选择上面的 PNG，会核对 SHA-256。切换方向查看原图和渲染重叠，选择标记后单击修正。选择方向 0 或 3 为门窗定位主视图，点击「按标记重新拟合尺寸与视角」覆盖尺寸和相机，再手调参数。支持撤销。导出配方 JSON 可保留纹理、标记、主视图及手动值。重开时叠图仍需选择原 PNG。这个版本只校准这栋杉木屋。

- 四向图按 512×512 横排读取，未镜像。按门窗可见性确定方位次序为 45°、−45°、−135°、135°，入口朝 +X。原图没有真实长度，以长墙 6 米定标，短墙约 4.063 米。正交俯角 29.416°，59.515 px/m，四帧共用构图，未单帧缩放。墙面、立柱、门窗、山墙、檐梁和屋脊来自 General Image 3 拆图。屋面从方向 0、石基从方向 1 反投影，保留部分原画明暗。材质没有逐像素还原。
- 用方向 0 的门窗中心约束同一栋房屋。方向 3 按原图标注的门中心 (142,324)、窗中心 (231,330)，投影约为 (134,330)、(218,317)，相差约 10 和 18 px。只放一扇门和一扇窗。模型有 398 个三角面、9 组内嵌材质。Godot 4.7.1 headless 已验证导入。反推阶段仅生成模型，4×4 阻挡和存档保持不变。
- 按透明度 ≥ 128 比较整栋轮廓，含台基、瓦口和门窗。地基误差为各帧三个可见基角的投影与人工标注之间的平均欧氏距离。标注同时参与拟合，误差只表示对已有画稿的拟合程度。另检查 22.5°、67.5°、112.5°、157.5°。

| 原帧 | 轮廓 IoU | 地基均差 (px) |
| --- | ---: | ---: |
| 0 | 0.978 | 0.414 |
| 1 | 0.981 | 0.253 |
| 2 | 0.982 | 0.414 |
| 3 | 0.978 | 0.253 |

用 `node "game-archive/scripts/fit-cedar.mjs"` 从内嵌纹理配方重建 GLB，输出对照至 `.tmp/cedar/`，需要 FFmpeg。追加原始 2048×2048 拆图文件路径会重新裁材质并覆盖样板配方。重建无需再次调用模型。原始拆图保存在上述 LibTV 画布的节点 `i-SJJZBkP4wY`。验证使用 `node --test "game-archive/test/parametric-buildings.test.mjs"` 与 `python3 "tools/run_contracts.py" --test building_models`。

## 松风村北屋单实例试投

- [试投映射](../game/scripts/iso/building_models.gd) 只对 `ch03_pine_wind_village` 的 `ch03_cedar_north`（6,3）生效，按资产 ID 和地图快照中 WebP 的 SHA-256 匹配。地基中心为 (7.5,4.5)，高度 0，入口朝 +X。首轮台基等比缩放后约 2.71×4 格（后续校准见末节），逻辑占地仍为 4×4。南屋（15,14）和其余 10 栋保留四向图。未写入地图或存档。
- 地图编辑器打开松风村，选择「调试 → 在 Godot 测试」。进入可操作阶段后，B 在原机位切换北屋模型和原图，X 旋转，V 切换投影，滚轮缩放。切换仅影响当前战场。移除 `PILOTS` 中的松风村条目即可停止试投。
- [模型材质](../game/shaders/battle_building_model.gdshader) 跟随战场光照、云影、窗灯和屋面积雪。首轮沿角色立绘中心至相机的视线检测网格三角面，命中时以屏幕像素网点淡化。仍用地基投影代理。首轮只挡住立绘边缘时不会触发淡化，现已改为多点检测。
- [北屋契约](../game/tests/cedar_pilot_contract.gd) 使用仓库地图的 info.json 和 blocks.json 预建 Battle.tscn。Godot 4.7.1 headless 加载 28×20 格、8 个单位、1 个模型和 11 个四向图实例。检查双投影各 8 个角度、远近缩放、昼夜积雪参数、遮挡淡化、原图切换和绕行。连同 8 项基线、building_models 和 building_interior_visual 共 11 项通过。退出仍有基线中的两个 ObjectDB 残留警告。未做 Godot 图形窗口录制、画面比对或 GPU 性能采样。

```bash
python3 "tools/run_contracts.py" --test cedar_pilot building_models building_visual building_occlusion battle_environment battle_presentation_hooks isometric_camera_lifecycle isometric_column_projection campaign_town_movement building_layout building_interior_visual
```

### 北屋实机 GIF 验证

本次经用户单次授权，在 Apple M1 Max、Godot 4.7.1 GL Compatibility 中预建松风村 Battle.tscn，固定晴天日光与环境动画，读取游戏视口。原图和模型分别录制 200 帧，按相同相机轨迹同步并排。左侧为原四向图，右侧为三维模型，前半正交、后半透视并拉远再推近，最后切回正交。本机文件保存在 [GIF](../.tmp/cedar/songfeng-cedar-godot.gif) 和 [MP4](../.tmp/cedar/songfeng-cedar-godot.mp4)，未纳入版本控制。

400 帧均通过实例与绘制路径断言。北屋模型的世界变换保持不变，南屋始终使用四向图。首帧模型屋脊比原图低约 40 像素（单侧原始视口 640×512）。约 6.45 秒处原图因单位遮挡淡化，模型仍可见。贴近北屋的矮墙在两组画面里都与山墙有明显重叠。录制完成后退出时记录了 12 个纹理 RID 和 2 个 ObjectDB 实例残留，来源尚未定位。本次固定步长录制不用于评估实时帧率。

### 北屋尺寸、材质和遮挡优化

[三图对照](../.tmp/cedar/songfeng-cedar-v2-still.png) · [实机 GIF](../.tmp/cedar/songfeng-cedar-v2.gif) · [实机 MP4](../.tmp/cedar/songfeng-cedar-v2.mp4)

- 北屋用反推标尺 59.515 px/m 乘四向图实际显示倍率。等比放大约 14%，地基中心不变，视觉台基约 3.09×4.56 格，逻辑占地和寻路仍为 4×4。单侧 640×512、正交 45°、缩放 3.4 时，最高顶点投影 y=14.29，原图屋脊约 y=15。此误差仅衡量该机位的屋脊高度。
- 保持 398 个三角面、9 组材质。屋面按 100×42 像素格采样，原画六排瓦的亮面重新分布到七排几何瓦。补强木板、门窗、石基与檐口的边线。
- 河岸倒影先复制图像再缩至 64×64，避免影响原图遮挡采样。模型先按包围盒筛选，每张立绘最多检测 25 个可见像素到镜头的线段，按动画帧缓存。第 120 帧两侧均不透明，第 129 帧两侧都因遮住角色脚部淡化。此时原图透明度参数为 0.203，模型为 0.397，轮廓和触发时机仍有差别。
- 本轮经用户授权复录，400 帧实例检查和上列 11 项契约通过。退出时解除自定义鼠标指针注册，12 项纹理 RID 残留不再出现。复录日志有一次 UTF-8 解码提示和两项既有 ObjectDB 残留警告，未发生丢帧或着色器报错。视频按固定步长输出，不能用来判断实时性能。

## 2026-12-16 · 第三章松风村整图验收

[实机视频](../.tmp/ch03/songfeng-walk.mp4) · [GIF](../.tmp/ch03/songfeng-walk.gif) · [六个机位](../.tmp/ch03/songfeng-views.png)（本机临时文件）

本节取代前面的北屋单实例开关范围。第三章松风村默认启用 6 类共 12 个模型，合计 8840 个三角面。B 同机位切换整图模型与四向图，X 旋转，V 切换正交与透视。仍按地图 ID、实例 ID、资产 ID 与原图指纹逐个校验。只修改显示逻辑，未改地图和战棋规则。

| 类型 | 数量 | 形体与通行 |
|---|---:|---|
| 杉木屋 | 2 | 沿用北屋模型，门窗在长墙 |
| 石板屋 | 2 | 复用双坡结构，门移到山墙，窗在长墙 |
| 石桥 | 1 | 中间两排是原有通道，护栏下允许有水，过桥不隐藏桥面，放大不生成室内家具 |
| 铁笼车 | 2 | 四轮、车辕、独立铁栏和顶板 |
| 粮堆 | 2 | 木箱错层堆放并配粮袋 |
| 矮墙 | 3 | 带拐角的错缝石墙，东北段按地图旋转 90° |

新增模型用简单配色或复用旧贴图，未精修材质。战场模型使用自身投影，不叠加原图的矩形地基阴影。普通建筑遮住角色时淡化，桥面保持可见。切回原图后恢复旧地基和室内揭露。北屋契约保留单栋隔离测试。

[巡检契约](../game/tests/village_walk_contract.gd) 读松风村 info.json 和 blocks.json，预建 Battle.tscn，保留 8 个单位。主角从 (5,15) 出发，经西桥、南屋、北屋、矮墙到囚车附近 (22,6)。用 GridSystem.find_path 分段寻路，调用 UnitSprite3D.move_along_path，逐格校验落点与阻挡。为连续观察不推进回合、不写存档。实拍固定 24 fps，共 512 帧、58 步、环绕 360°，在第 88、252、366 帧切换投影。该片用于画面验收，不是实时性能测量。退出时仍有两项既有 ObjectDB 警告。

重建新增五种模型和运行巡检可用下列命令。图形实拍使用同一契约的 `--record-village` 用户参数，须按当轮图形运行授权执行，输出至 `.tmp/ch03/frames`。

```bash
node "game-archive/scripts/export-village.mjs"
node --test "game-archive/test/parametric-buildings.test.mjs"
python3 "tools/run_contracts.py" --test village_walk cedar_pilot building_models building_interior_visual building_occlusion
```
