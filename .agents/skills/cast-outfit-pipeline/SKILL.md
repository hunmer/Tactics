---
name: cast-outfit-pipeline
description: Tactics 64px 角色动画与换装。NPC 八方向走路默认单人三动作生图、脚底对齐和头部防抖。用于直接接收人物设定图，用 Flow 或 Gemini 批量生成五向待机和 01–07 动作、补披风或续跑缺批、拆头发与整套服装、校验并接入 outfit-preview。可单独执行任一阶段。
---

# 角色动作换装

## 默认生图方式

新生成角色动作时默认**一张图只画一个角色、三个动作，每行一个动作**。批量任务按角色和动作组分开，尾组不足三个时只画所需动作。禁止把多名角色拼到一张图。优先 Gemini 原生透明 PNG。

- 补齐、重做 NPC 八方向走路时，直接走 [单人三动作与防抖](references/solo-walk.md)。每人一张 6 列 × 3 行图，依次右下、右上、左侧走，各 6 帧。保留已有正背面，用镜像补全另外三向。使用 `scripts/solo_walk.py`，跳过下方换装批次。接入前默认逐向检查躯干居中、腰腿衔接和完整头部（含后脑、发际线、颈部）。有偏移时按[局部防抖](references/solo-walk.md#局部防抖)用 `scripts/refine_walk.py` 修正，检查镜像和首尾循环。
- 其他动作沿用各自的帧数和动作约束。涉及下方固定模板时，生图按动作拆组，再按原帧号回填原模板后进入归一化。攻击、倒地、跳跃等需要保留位移，不套用步行的固定高度和脚底线。复用已验收成图时无需重画。

## 完整角色与换装批次

需要完整角色、发型或拆层时用本流程。只给现有动作换装备并试穿，见 [双图换装](../outfit-atlas-transfer/SKILL.md)。

先确定角色 ID、批次、已有输入及用户要停在哪一步。只做五向待机用 `idle`，只做动作用 `01,02,03,04,05,06,07`，两者全做用 `all`。只生成时交付归一化图，不自动拆层或发布。只拆层时优先复用已确认的原图。内置 `best_friend` 是共享基准，脚本拒绝写入该角色。

## 准备

在仓库根用 PowerShell 7。查 `game/assets/character_art_registry.json` 的 characters 和目标插件的 cast.json 核对角色，先列出缺失组合。多项目时每步传 `--project=<目录名>`。在 gen 下隔离依赖和每次试作，不把缓存提交到仓库。

```powershell
$cli = '.agents/skills/cast-outfit-pipeline/scripts/cast.cjs'
$deps = 'gen/mannequin/cast_tools'
# 首次或依赖缺失时执行
npm install --prefix $deps --no-save --no-package-lock pngjs@7.0.0 '@napi-rs/canvas@1.2.1'
$env:NODE_PATH = (Resolve-Path "$deps/node_modules").Path
$id = 'hero'  # 替换为目标角色
$batch = 'idle'
$run = '--work=gen/mannequin/outfit_runs/v1'
$reference = 'gen/hero_design.png'  # 替换为人物设定图路径
node $cli prepare $id $batch $run "--reference=$reference"
```

模板缺失先按 [模板和生成操作](references/generation.md) 恢复。工作目录默认 `gen/mannequin/outfit_runs/<id>`，指定 --work 后为 `<work>/<id>`。同一轮保持参数一致，换参考图或新版本改用新目录。重复 prepare 会刷新设定图副本、引导图、提示词和 jobs.json，保留下载及成品。多角色逐个执行，检查每次退出码，失败时记录角色和批次，继续其他独立任务。

## 生成和续跑

Gemini Nano Banana 3 已实测支持原生透明 PNG。所有角色动作批次默认固定输出透明背景，按 [网页生图技能](../ego-imagegen/SKILL.md) 提交并验收。续跑旧任务时也要补齐透明要求，不使用绿幕抠图。

1. 直接提供单张人物设定图（PNG、JPEG 或 WebP），优先选发型和全套服装清晰的全身图，也可用多视图设定稿。无需旧精灵图或预制三视图。检查 `<id>_views.png` 是否完整保留原图构图，确认未展示的背部细节如何处理。兼容旧参数 `--views`，与 `--reference` 二选一。
2. 按 [生成操作](references/generation.md) 处理 jobs.json。每项以 guide、views 顺序和 prompt 文件正文提交，下载到 raw 指定路径。已有合格原图直接复用。已有对齐的每格 256px 透明 PNG 可直接放到 original 路径，跳过 normalize。
3. 逐批执行以下命令，每步退出码非零时先排查，禁止用旧输出继续发布。复跑只传需要修复的批次。检查 quality.json 的 bad 缺帧、extra 多帧、edge 触边及 sizes 尺寸。触边提示用原图对照查看。核对脚底、朝向、空格、跨帧一致性和披风，再进入拆层。

```powershell
node $cli normalize $id $batch $run
# 仅在任务包括拆层时执行
node $cli split $id $batch $run
node $cli verify $id $batch $run
```

## 拆层和验收

- 只暴露 hair 和 outfit。披风、手套、鞋等随整套服装。face 是独立内部层，underlap 是混搭时补领口的 64px 辅助层，不参与原图还原。插件共享 head、torso 保持不动。
- 算法以素体头色定位，再按轮廓、肤色、颈宽和发色估算。新角色默认短发，按需要给 split 传 `--hair=gold|silver|white|purple|short` 中的一个值。长发、同色衣领、遮脸、横卧和举手过头逐帧复核。查看 layer_check.json，对偏移帧在同目录写 corrections.json，例如 `{"21":{"center":[85,220],"flat":true}}`。键为整表零基格号，中心为该格内 0–255 坐标，flat 表示横卧。按实际画面取值，重新 split 和 verify。
- verify 检查动作表、偏移、尺寸、空格、可见像素无重叠且合成逐像素一致。语义分错仍可能通过，必须分别查看头发、脸、衣服及深浅底混搭。手修图层后重跑 verify，避免再 split 覆盖。报告已验证项和未目检项。

## 接入插件

仅当需求包含接入时执行。目标在 `game-archive/game_data/plugins/.projects/<项目>/outfit-preview`。新增角色要求八组齐全，注册名取 name_cn 或传 `--name=中文名`。现有角色可只更新指定批次。预检已有目标、备份手工调整，明确需要替换时才加 `--replace`。遇到 poses 等额外字段先核实并迁移至工作目录 layers.json，复验后安装。

```powershell
node $cli install $id $batch $run
```

安装会先校验全部选中批次，再复制到 cast/<id>/<批次目录>，最后追加新角色到 cast.json。检查每组原图、hair.png、face.png、outfit.png、underlap.png、layers.json 六件齐全，idle 和 01 分别映射 idle 和 walk_run。检查插件原皮、隐藏单层、跨角色换发和换装，重点检查背面无脸、衣领不穿帮和攻击动作。按项目规则仅提交目标变更。汇报角色、批次、有效帧数、输出路径和需复核帧。

### 服装头部锚点

安装新服装后，对目标角色和批次执行标定。脚本依赖 pngjs，只读 PNG，不重新拆层。省略批次将重算该角色全部批次，省略角色将重算全部角色。重算会覆盖该批手调锚点，先备份并对照恢复。

```powershell
node .agents/skills/cast-outfit-pipeline/scripts/anchors.cjs $plugin hero idle
```

`$plugin` 是 outfit-preview 目录。每个 layers.json 的 anchors 按图集帧号索引，单帧左上角为原点，坐标范围 0–255。head 是脸和头发的共同接点，outfit 是整套衣服的颈根，best_friend 另有素体接点 body。固定同一头部，切换服装，勾选「显示头部锚点」检查正背面、举臂和横卧。某套衣服需要压低头部时增加该帧 outfit 的 y 值。若同一头部穿所有衣服都偏低，增加 head 的 y 值。核对倒地姿势映射和长发底边。

### 手臂遮罩

在插件的「手臂遮罩」展开面板，勾选标色检查近侧手臂。按服装逐帧画前景或后景，撤销或还原后再播放确认。离开前导出 masks.json，备份并替换插件同名文件。不要把遮罩烘焙到服装图。

masks.json 的 frames 按批次目录和图集帧号保存预设。front 是多个多边形，每个多边形按 x、y 交替排列，坐标相对服装锚点，shape 引用 shapes 复用轮廓。可选 head 从同批次借用完整头部帧。overrides 用「服装 ID/批次目录/图集帧号」替换整条预设，edits 按相同键叠加画笔，后画的笔迹优先。回归测试依赖 @napi-rs/canvas，运行 node .agents/skills/cast-outfit-pipeline/scripts/test_masks.cjs $plugin。
