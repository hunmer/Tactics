---
name: outfit-atlas-transfer
description: Tactics 换装方案 A。把已定稿的像素装备三视图直接迁移到已有无头服装动作层，制作两张带领口锚点的横版图集、统一 16 色，并用指定角色的头部验证领口过渡和手臂遮罩。适用于批量换装、重做动作和试穿对照。
---

# 双图换装方案 A

从仓库根目录运行。只做用户要求的阶段。已拿到 AI 原图和配套 guide 文件时可直接执行 render。用户只要求定款时，先交付三视图，不生成整套动作。需要从穿衣人物拆层或正式接入插件时，另见同仓库 `cast-outfit-pipeline`。

## 1. 定款与色板

- 优先使用已确认的无头装备正面、朝左侧面、背面，同一排，透明背景。若只有人物设定图，用 `sprite-style-transfer` 先转风格。已是小人比例时直接用 slot 阶段。可将项目现有两套服装按三方向排成前两行，第三行留三个红框，一次生成同款三视图。
- 在 64×64 单格检查轮廓和材质。09 号示例的装备高约 28px。保留大色块、暗轮廓、少量材质明暗。核对披风长度、腰带方向和靴色。统一选择 16 个可见色，透明单独计，保存为每行一个 RRGGBB 的 UTF-8 文件。外部新装备应使用自己的定稿和色板。
- `assets/scout09.png` 与 `assets/scout09.hex` 是已确认的蓝披风轻甲案例。以下命令用它演示。依赖 Python 3.8+、Pillow 9.1+、NumPy。

## 2. 生成锚点底图

```powershell
$skill = '.agents/skills/outfit-atlas-transfer'
$cli = "$skill/scripts/atlas.py"
$work = "gen/mannequin/scout09_$(Get-Date -Format yyyyMMdd_HHmmss)"
python $cli prepare $work --base hero --reference "$skill/assets/scout09.png" --palette "$skill/assets/scout09.hex" --description '藏蓝围巾和蓝色短披风，深色轻甲、棕斜带、银方扣、棕手套和靴子。'
```

选择未使用过的工作目录。多项目时两步都传 `--plugin <outfit-preview目录>`。底图来自所选角色的整套服装，沿用 layers.json 的 outfit 接点。缺少接点时先按 `cast-outfit-pipeline` 标定，避免覆盖手调数据。

脚本按动作边界平分，当前 42 动作共 284 帧，两张 16×9 横图分别为 140、144 帧。检查每个粉十字落在领口，保留 guide1/2.json 中的帧号和 256 坐标系。不得按非透明包围盒重排。

## 3. AI 原位换装

仅在用户要求生成且有相应授权时上传。用用户指定的图片编辑渠道。使用 Gemini 网页时按 `ego-browser` 操作。每页独立会话，按顺序传 `guide1.png` 或 `guide2.png`、同一份 `equipment_ref.png`，用对应的 prompt1.txt 或 prompt2.txt。两页共享款式描述。提示词已要求删十字、保留重复帧、姿势和空格。

取回原生透明 PNG 到工作目录，分别命名 `original1.png` 和 `original2.png`。下载超时时先回原会话取原图，不重复扣费。遇到额度或登录阻塞，保留成功页并报告缺页。白底、棋盘底、预览截图不能作为原图。

## 4. 减色与试穿

```powershell
python $cli render $work --head best_friend
```

- render 检查 PNG 透明通道和网格，按 64px 尺度检查空格、漏帧、重心偏移超过 4px、底边偏移超过 3px、接点周围 3px 内无服装。qa.json 格号从 0 开始，按行排列。异常先核对原图与 guide，必要时仅重做问题页。粉色服装可能触发十字颜色筛查，先检查实际残留。
- 两页共用固定色板，按 RGB 加权距离就近映射，无抖色。校验每页颜色属于色板，允许部分颜色未用。脸和头发保持原色。头部按目标 outfit 减来源 head 平移，复用 masks.json 的通用遮罩和完整头部替代帧。新衣服不继承旧衣服的专属笔迹。
- 领口只在合成时处理。取中央多列间距中位数，有缝时向领口移动至多一个逻辑像素。下巴或后发与衣领相邻一行取两侧 RGB 中间值。横卧转为水平采样。近侧手臂最后覆盖，避免把手套混入头部。过渡色不写回装备层。
- `64/`、`170/` 分别按每格 64px 和 170px 输出。compare.html 可离线播放、暂停、逐帧切换原版领口。outfit1/2.png 是服装，worn1/2.png 是试穿，clothes/ 和 worn/ 按动作拆图。重跑会覆盖这两个输出目录中的同名文件，比较不同头部时先另存。
- 人工抽查正背面、侧走、跑步、倒地、举臂、跨页胸甲及动画抖动。报告结果、异常帧和预览路径。保留原生图与映射，不自动改动插件。
