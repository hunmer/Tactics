---
name: character-sprite-actions
description: 在 sprite-action-studio 中查询、生成、重绘、选稿或导出不同角色的三头身像素动作，维护工坊参考、透明角色帧条、GIF 和 HTML 对比页。用于 LibTV 单图三版选稿、Gemini 头发与服装两层拆分、换装插件发布、Godot 角色素材同步与逐帧排错。
---

# 多角色精灵动作

先确认角色 ID、外观图和目标动作。从该角色目录读取 atlas.json、spec.json 和帧条。新角色可参照 [示例动作清单](references/actions.md) 选择方向和帧数，按实际产物独立登记，避免沿用其他角色的生成节点、缓存及选稿。只查清单或导出已有素材时，直接读本地文件。收到“选 A”一类指令时，沿用用户看到的候选像素，无需再生成。

## 按任务决定终点

- 修动作库时改共享素体并检查参考 GIF。单角色重绘只改该角色。先看稿时停在对比页，未选中的组保持原状。
- “1B 2C”按用户看到的组号对应角色、动作 ID、候选目录和行号。每轮保留这张映射表，重试只重做指定组。选稿后刷新正式帧条、图集和预览，让该动作的旧分层失效。右前奔跑还要同步左前镜像。
- 仅拆层时交付分层包。接入插件或游戏、排查游戏仍显示旧图时，读 [分层与游戏发布](references/publish.md)。先定位哪一段过期，再执行相应同步。仅更新插件时注意全量导入脚本会连写 Godot。
- 只验收现有版本时，使用 [只读校验脚本](scripts/verify_workshop.gd) 和发布文档里的相关契约，无需重新生成或导入。

## 工作目录与来源

从 Tactics 根目录定位同级工程。下文的输出路径相对 `$B`。

```sh
S="$(cd "../sprite-action-studio" && pwd)"
B="$S/outputs/${CHARACTER_ID:?请指定角色 ID}"
python3 "$S/scripts/sprite_to_mannequin.py" search "站姿" --skeleton 64px_3h
```

- 常规角色在 `$B/<动作键>/` 读取 `guide_strip.png`、`strip64.png`、`guide.gif`、`result.gif`，对照 `$B/atlas.json` 与 `$B/<角色ID>_compare.html`。以下目录采用 best_friend 的示例布局，新角色优先使用其实际路径。完整对比页为 `combat_1k/best_friend_compare.html`。待机源在 `idle_5/soft_1k/`，移动源在 `movement_1k/`，统一尺寸版在 `uniform/`。
- 从工坊搜索返回的实际路径读取素体。来源可能是工作室内置资源或同级 `sprite-action-library/64px_3h/`。战斗与附加动作各有 `sources.tsv` 和 `spec.json`。避免引用 Tactics 中待替换的旧攻击动作。
- 优先用目标角色确认的方向图，示例外观基准为 `idle_8dir/comparison/general.png`。取对应朝向，复用同目录 `prompt.txt` 首行的画风，按本次任务重写布局。根据角色提取头发、体型、衣装和背面特征。仅示例骑士使用金发、宽大银肩甲、厚胸甲、蓝披风带完整金边，静止时下摆到小腿。
- 只生成空手角色层。武器、盾、箭、药品、投掷物和特效分层装配。用手的位置、握拳、松指和发力轨迹表达用途。挂点需要另行校准。

## 生成与选稿

1. 先播放素体原始 GIF，检查方向、接地、跳帧及四肢比例。区分“修工坊”和“重绘角色”。要求只重绘角色时保留工坊源文件。
2. 在新目录保存外观图、素体帧条、引导图和提示词。使用 libtv-cli 技能，在对应已绑定项目的目录调用 CLI。沿用 General Image 3、图生图、1K、HIGH、透明 PNG。历史脚本可能复用旧节点或覆盖正式目录，先核对输入、输出和已有缓存。
3. 新生成和重绘默认每个动作单独一张图，在同一张图上生成同一动作的 A、B、C 三个相近版本，供用户选稿。使用 `--rows 3`，每行完整一版，列数等于该动作帧数。使用工作室 `new-action` 时不叠加 `--grid`、`--split` 或 `--loop`，`--repeat` 只控制出图张数。着装角色复用 `row_actions` 布局，避免套用素体调色板。图一给角色外观，图二将同一条工坊 guide_strip.png 按原始帧序完整复制三行。逐行核验像素一致，不错帧、不镜像、不用现行着装图替换其中一行。三版严格逐列匹配同一动作的朝向、姿势、重心、步幅、手脚位置、时序与表情，仅允许像素描边、明暗等绘制细节有差异。镜像仅在生成后逐帧制作。要求微呼吸时写明胸肩、膝盖和衣摆的轻微联动。
4. 提供每组 A、B、C 同步 GIF、逐帧对比及生成原图，镜像动作按目标朝向展示。选稿前保留正式版本，不拆层。用户选定后复用对应行像素，只替换指定动作，留存旧版。拆层按用户指示执行。
5. 保留生成的原始 PNG，按格裁切，最近邻等比缩放，统一到 64×64 透明格。常态身高约 40 像素，脚底 y=62。代码用于切图、对齐、镜像与导出，动作由生成帧提供。
6. 发布时核对 [经验与发布步骤](references/review.md)，更新清单和对比页。交付参考 GIF、结果 GIF、透明帧条与可打开的 HTML。

## Gemini 两层拆分

读取 [分层与游戏发布](references/publish.md) 和同项目 `cast-outfit-pipeline` 的遮挡检查方法。生成时的三行是同一动作的三个候选，拆层时的一张图装最多三个已选定的动作。两者不要混用。保留用户指定的生成方式，交付时说明实际用了哪些方法。

## 动作选稿与八方向 HTML 模板

使用 [选稿模板](templates/page.html) 和 [八方向模板](templates/compass.html)。从本技能目录执行以下命令，默认在该批素材的 `review_site/` 生成预览，不覆盖现有选稿页。页面直接引用原文件，移动时需保留相对路径。

```sh
python3 "scripts/render_review.py" "/该批素材的根目录"
```

- 输入 `candidates.json` 数组，每项含唯一数字 `id`、角色目录 `unit`、动作相对路径 `key`（如 `idle/se`）。保留原编号和像素哈希。可用 `units.json` 映射角色 ID 到显示名。
- 每组在 `<unit>/<key>/` 放 `guide.gif`、`guide_strip.png`、`raw.png`、`comparison.gif`（参考、A、B、C 横排同步）、A/B/C 各自的 PNG 帧条和 GIF。补稿增加 `second.png`、`second.gif` 和 D/E/F 同名资源。
- 可选 `selected/manifest.json` 数组用 `id` 和 `choice` 标记定稿。打开 `index.html#pending` 只看未选稿，支持筛选、镜像、撤销、复制和逐帧查看。浏览器选择不会写回清单。
- 可选 `directions.json` 按角色 ID 存 `name` 与 `actions`。每个动作下提供 front、back、left、right、se、ne、sw、nw，各含相对目录 `source`、原编号 `group`、镜像 `flip` 和补稿标记 `second`。编号 0 读 `source.gif`，未选稿默认预览 A。只对可信工坊产物运行。
