---
name: cast-outfit-pipeline
description: Tactics 64px 角色动画与换装。NPC 八方向走路默认单人三动作生图、脚底对齐和头部防抖。用于直接接收人物设定图，用 Flow 或 Gemini 批量生成五向待机和 01–07 动作、补披风或续跑缺批、拆头发与整套服装、校验并接入 outfit-preview。可单独执行任一阶段。
---

# 角色动作换装

先选目标角色、批次和终点。新图默认单人、每张三个动作，每行一个，尾组按需。不同角色分开。优先 Gemini 原生透明 PNG。只要生成时停在归一化原图。只拆层复用定稿，不擅自发布。

- NPC 八向步行走 [solo_walk / refine_walk](references/solo-walk.md)，保留原正背面，逐向复核完整头部、腰腿衔接、脚底与循环。攻击、倒地、跳跃保留位移。
- 只给已有动作换装备走[双图换装](../outfit-atlas-transfer/SKILL.md)。完整角色、发型或换装拆层走下方流程。

## 生成与续跑

在仓库根核对 character_art_registry.json 和插件 cast.json。内置 best_friend 是共享基准。多项目每步传 `--project=<目录名>`。待机选 idle，其他批次逗号分隔或用 all。不同参考图、新版本隔离到新目录。

```powershell
$S = '.agents/skills/cast-outfit-pipeline/scripts'
$deps = 'gen/mannequin/cast_tools'
# 首次缺少依赖时
npm install --prefix $deps --no-save --no-package-lock pngjs@7.0.0 '@napi-rs/canvas@1.2.1'
$env:NODE_PATH = (Resolve-Path "$deps/node_modules").Path
$job = @('hero', 'idle', '--work=gen/mannequin/outfit_runs/v1')
node "$S/cast.cjs" prepare @job --reference=gen/hero_design.png
```

按 [模板与生成操作](references/generation.md) 处理 jobs.json。核对人设原图和背面细节。按 [网页生图](../ego-imagegen/SKILL.md) 先附 guide 再附 views，使用对应提示词，原图下载到 raw。分组生成后按原帧号回填模板。续跑只补缺批，重新 prepare 会刷新引导与提示词。已有逐格对齐、每格 256px 的透明 original 可跳过 normalize。

```powershell
node "$S/cast.cjs" normalize @job
# 仅任务包含拆层时
node "$S/cast.cjs" split @job
node "$S/cast.cjs" verify @job
```

逐步确认退出码，失败时禁止用旧输出发布。对照 quality.json 检查脚底、触边、朝向、空格、跨帧一致性和披风。split 可传 `--hair=gold|silver|white|purple|short`。偏移帧查 layer_check.json，按整表零基格号在 corrections.json 标注，例如 `{"21":{"center":[85,220],"flat":true}}`，坐标相对格内，flat 表横卧。修后重跑 split、verify，手修图层则只跑 verify。

## 验收和接入

[校验器](scripts/cast.cjs) 检查尺寸、空格、偏移、重叠和逐像素还原。语义分错仍可通过。分别看 hair、face、outfit 和混搭，检查长发、同色衣领、背面、横卧及举手遮脸。披风、手套、鞋随服装。face 为内部层，underlap 仅补混搭领口。共享 head、torso 保持不动。

仅获准接入时执行 `node "$S/cast.cjs" install @job`。新角色需完整八组与中文名。先备份手调项，核对自定义字段，明确替换时才加 `--replace`。以实际 outfit-preview 目录设置 $plugin，按角色和批次限定范围，省略会扩大覆盖：

```powershell
node "$S/anchors.cjs" $plugin hero idle
node "$S/test_masks.cjs" $plugin
```

固定同一头部换装，勾选「显示头部锚点」。仅某套需压低头部时增大 outfit.y，所有衣服均偏低时增大 head.y。近侧手臂用遮罩面板逐帧画，复查后导出 masks.json，备份再替换，不烘焙到服装图。报告批次、有效帧、输出和未复核项。
