# NPC 八向走路

从项目素材库读取角色。每个角色独立目录、独立 Gemini 对话、单张三动作图。沿用已有合格的正面、背面走路帧。缺少正背面时另组生成缺失方向，不能用斜向帧冒充。下面的脚本适用于已有 64px 正、背、侧基础素材的角色。

## 1. 准备

从仓库根运行。示例中的项目、角色、版本目录按本次任务替换。依赖 Python、Pillow 9.1+、NumPy 和 SciPy，可用 uv 隔离运行。

```bash
cli=".agents/skills/cast-outfit-pipeline/scripts/solo_walk.py"
project="2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a"
actor="npc_aman"
work="gen/npc_walk/$project/v1/$actor"
uv run --with pillow --with numpy --with scipy python "$cli" prepare "$project" "$actor" "$work"
```

- 从 `game-archive/game_data/assets/<project>/library.json` 查角色 ID 和动作帧序。批量任务逐个调用，按 ID 记录会话、下载和验收结果。准备时使用新目录，续跑直接复用已有输入。
- `guide.png` 只给姿势。前两行默认取 `unit_theocracy_lancer` 的右下、右上步行，可用 `--template` 指定同项目的合格角色。八帧模板取零基 0、1、3、4、5、7。第三行取目标角色左侧步行。检查三排方向固定，原侧走不合格时先替换该行。
- `reference.png` 只给造型，取目标角色正面、背面和左侧。核对 `prompt.txt` 的角色描述与参考图一致，尤其是背包、帽子和手持物。

## 2. Gemini 生图

按 [ego-imagegen](../../ego-imagegen/SKILL.md) 操作，依次上传 `guide.png`、`reference.png`，粘贴 `prompt.txt`。每张横版 2:1，6 列 × 3 行，18 个独立全身像。固定头部角度、造型、比例和足底线，禁止转身。第 1、4 帧左右脚相反，四肢交替，首尾可循环。

下载当前回复的原生透明 RGBA PNG 为 `original.png`。页面复用时核对角色、会话和本次下载，防止取到上一张图。不同角色原图哈希相同时暂停对应项核查。超时先从原会话取回，不重复生成。拒收绿幕、白底和假棋盘格。

## 3. 切帧与防抖

```bash
uv run --with pillow --with numpy --with scipy python "$cli" stabilize "$work"
```

生成 `walk.png`（384×192，每格 64×64）与 `offsets.json`（逐帧水平微调量）。失败时停止该角色接入，检查粘连、漏帧、独立道具和裁边，不使用旧输出。

1. 按 Alpha 提取主体，按行、列排序，每行必须恰好六个。分离的配饰可能被遗漏，需与原图对照。
2. 等比缩放主体至 39px 高，二值化透明边缘。以顶部 12px 轮廓的中线居中，脚底包围盒下界统一为 63（不含），留一行透明像素。
3. 每个方向独立计算。取格内 y=24–36 的预乘 Alpha 头部区域，以六帧逐像素中位数为基准，在水平 ±2px 内选绝对差总和最小的位置。整帧平移，保留四肢相对动作。
4. 对照原版等周期慢放，检查第 6 帧接第 1 帧、脸部转向、头饰、衣色、手持物、脚底滑动和换向。可比较头部窗口相邻帧含首尾的平均绝对差。该数值只辅助定位，静止重复帧不能通过。偏色时仅修正对应角色。误转身、动作缺失或造型变化大时重生成该角色。

## 4. 接入与验收

只要求试作时交付透明图和预览。要求接入时先备份对应 WebP、`library.json` 和 `content/resources.index.json`。脚本只准备和防抖，不写项目。

- 依次映射 `walk_se`、`walk_ne`、`walk_left` 各六帧，沿用正面走路帧率。原样保留 `walk_down`、`walk_up`。引擎镜像得到左下、左上和右侧。确认存在 `idle_se`、`idle_ne` 以启用八向模式，缺失时用相应方向双脚靠拢的单帧补齐。
- 写入前检查旧槽位是否也用于待机或奔跑，有共享时追加新格并只改步行动作索引。使用无损 WebP，更新尺寸、字节数、SHA-256 和资源索引，逐像素核对未改动作。
- 解码回读。五组源方向各六帧，30 个索引互不重叠、无越界、无空帧。按八方向预览新旧版本并报告未验收项。
