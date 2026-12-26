# 杉木屋标定与导出

## 取点

工作台参数化建筑编辑器 → 杉木屋反推。导入[样板配方](../../../../game-archive/game_data/plugins/parametric-topdown-pixel-architecture/samples/ch03_cedar_cottage/recipe.json)，点「叠加四向原图」选择 [sheet.png](../../../../game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/content/buildings/ch03_cedar_cottage/sheet.png)，重开配方后重选原图。

仅适用正交 45°、共用构图的矩形台基。帧内原点左上，顺序取左基角、近基角、右基角、近石基顶、近檐底、近脊顶、远脊顶。帧 0 和 3 加门窗中心。避开门槛和投影。长墙 6 m 是人为标尺。样板 Y 向上、门在 +X。方向 0 作主视图，方向 3 推算的门窗和画稿约差 10、18 px，保留一扇门窗并记录偏差。重拟合会覆盖手调尺寸和相机，先导出副本。

## 拟合与换型

用 [TB.Cedar.fit](../../../../game-archive/game_data/plugins/parametric-topdown-pixel-architecture/js/cedar.js) 复算尺寸与视角，原样板点位与期望值由 [契约](../../../../game-archive/test/parametric-buildings.test.mjs) 核对。

- 新建筑复制配方，替换 calibration.points、primary、sourceSha256，更新或删掉旧拆图和生成节点记录。同步 profile.params、config.params 及 config.view。若门窗换墙、点数或层数改变，应改模板与控件。
- 保留 partOverrides 中的内嵌纹理。先以纯色确认体块，补齐屋底、檐底和背面。取无遮挡平面，按左上、右上、右下、左下标点，用 [samplePlane](../../../../game-archive/scripts/fit-cedar.mjs) 映射纹理。需要生成部件时仅按授权上传。检查笔直木纹、裁切污染和门窗唯一性。
- 保存配方后重导入，试改窗位和坡度并核对门位置。网页「导出 3D 模型 · GLB」只下载模型。检查[导出器](../../../../game-archive/game_data/plugins/parametric-topdown-pixel-architecture/js/glb.js) 的 UV、绕序、材质及 footprint、entrance、up 等 extras。

## 只读验收与重建

仓库根目录运行 `node --test game-archive/test/parametric-buildings.test.mjs`。新资产和手调差异需补自己的断言。

仅重建样板时运行 `node game-archive/scripts/fit-cedar.mjs`，依赖 FFmpeg。无参读取现有配方并在误差达标后覆盖 [model.glb](../../../../game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/content/buildings/ch03_cedar_cottage/model.glb)。追加拆图路径会重写样板配方并丢失手调。新建筑改用副本，替换 ID、输入、裁框、标记和输出。检查 .tmp/cedar/comparison.png 的原图、四向及中间角度，拟合所用标记无法独立证明斜角接缝和背面正确。
