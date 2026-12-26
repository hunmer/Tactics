---
name: character-sprite-actions
description: 在 sprite-action-studio 中查询、生成、重绘、选稿或导出不同角色的三头身像素动作，维护工坊参考、透明角色帧条、GIF 和 HTML 对比页。用于 LibTV 单图三版选稿、Gemini 头发与服装两层拆分、换装插件发布、Godot 角色素材同步与逐帧排错。
---

# 多角色精灵动作

先确认角色 ID、参考外观、动作和终点。只查清单或导出时读本地文件。修工坊改共享素体，重绘单人保留工坊源。收到选稿编号时直接复用对应像素，保持未选组不变。

## 素体和选稿

从同级 sprite-action-studio 的 `outputs/<角色ID>/` 读取 atlas.json、spec.json、sources.tsv 和帧条。示例拆分见[动作清单](references/actions.md)，实际以本角色为准。查素体：

```powershell
python3 ../sprite-action-studio/scripts/sprite_to_mannequin.py search 站姿 --skeleton 64px_3h
```

- 先播放素体 GIF 核对方向、接地、跳帧和四肢比例。新目录保存参考图、原帧、提示词和完整 PNG。按任务确认 libtv-cli 的画布，检查旧脚本的节点、缓存和写入路径。
- 默认单图单动作，A/B/C 三行，每列同一帧。先附角色外观，再附同一 guide_strip.png 逐像素复制的三行。General Image 3、图生图、1K、HIGH、透明 PNG。new-action 用 `--rows 3`，不叠加 --grid、--split 或 --loop。着装角色用 row_actions，保持同一动作的姿势、手脚和时序，只允许描边与明暗等细节差异。角色空手，武器、道具、特效分层装配。
- 逐格裁切，最近邻等比缩至透明 64×64，常态身高约 40、脚底 y=62。给用户看同步 GIF、逐帧和原图，镜像动作按目标朝向展示。保留组号到角色、动作、候选目录、行号及像素哈希的映射。选前不拆层，不覆盖正式版。选后只替换指定组，留存旧版，作废过期分层。同步右前奔跑的左前逐帧镜像。

## 预览与发布

在本技能目录对可信工坊输出运行 `python3 scripts/render_review.py <批次目录>`。输入 candidates.json 数组，每项有 id、unit、key。可选 units.json、selected/manifest.json（id 和 choice）、directions.json（角色的 name、actions、八向 source/group/flip/second）。[渲染器](scripts/render_review.py) 校验编号、选稿、资源和方向后输出 review_site。页面直接引用原文件，移动时保留相对路径。index.html#pending 只看未选稿，浏览器选择不写回清单。

发布参考 [重绘与选稿](references/review.md)，更新帧条、图集和预览。按需读 [分层与游戏发布](references/publish.md)。Gemini 拆层每张最多三个已选动作，与三行候选分开。全量插件导入会连写 Godot，只改插件时先隔离输出。只验收现有版本时用 [只读校验](scripts/verify_workshop.gd) 和发布文档相关契约。
