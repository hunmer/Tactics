---
name: building-normal-map
description: 在 Tactics 中用 LibTV General Image 3 给四向等距战棋建筑生成、校验和配置法线贴图。适用于为新建筑接入昼夜与局部灯光、替换旧法线图，或排查光向反转、方向错帧和贴图拉伸。
---

# 建筑四向法线贴图

从仓库根目录执行命令。Godot 工程在 `game/`，`res://` 从该目录解析。战棋使用 **Godot 4.7 GL Compatibility、45° 方位 / 30° 俯角的正交 2:1 投影**：建筑原图已经画成等距视角，应保持四向 billboard、占地和 pivot 规则；不要把原图当固定世界朝向的竖直 Quad 再斜看，也不要另起 `CanvasTexture` / `Light2D` 渲染链。

## 1. 以实际色图为参考，用提示词生图

先确认战场使用的资产 ID、色图来源和内容哈希。四向色图必须是横排四张等大的正方形，顺序 `dir_0` → `dir_3`。内置瞭望塔参考为 `game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/content/buildings/medieval_watchtower/sheet.webp`（按实际原图读取尺寸）。不要从截图、缩略图或已上光的场景生成。

加载 `libtv-cli` 技能；所有 LibTV 画布／节点／上传操作使用官方 CLI。先用 `libtv account info` 和 `libtv model search "general image 3"` 检查账号与模型。用已有或按 CLI 帮助新建的画布 UUID，下列示例用显式 `-p`，不改变当前仓库的 LibTV 绑定。`-s model=` 填模型名 `General Image 3`（非 `nebula-3`）。

```bash
libtv upload "建筑原图" -p "$CANVAS" -f "$SOURCE_SHEET"
libtv node create "建筑四向法线" -p "$CANVAS" -t image \
  --left "建筑原图" -s "model=General Image 3" -s modeType=image2image \
  --prompt "$PROMPT" --run
```

`PROMPT` 可直接用下面这段，尺寸按实际素材替换；模型若不能输出准确像素数，优先保住 4:1 比例与四格坐标。`--run` 等待终态 JSON，取成功结果 URL 保存原始产物；不要拿任务 ID 当成完成，也不要重复提交或自行轮询。优先生成一张，先验收再批量做。

```text
Convert the connected four-view orthographic building sprite sheet into a tangent-space OpenGL normal map. Keep the 4:1 horizontal layout, exactly four equal square slots, same left-to-right view order, and preserve each view's silhouette, transparent padding, pivot, footprint and pixel alignment with the reference. Output 2048×512 if supported. Encode normals as linear RGB data: +X red to the right, +Y green up, +Z blue toward the viewer; flat surfaces use RGB (128,128,255). Encode roof slopes, walls and restrained relief on stone and trim; do not reproduce albedo, highlights, cast shadows, ambient occlusion, text, labels, or background. Do not redesign, move, mirror, crop or rotate any view.
```

## 2. 后处理和资源检查

- 原始生成图和最终 `normal.png` 分开存放。瞭望塔曾得到 4096×1024：先逐帧确认几何和 padding 对得上，再把各帧按原图尺寸缩放并按原顺序拼回。不要靠拉伸或重贴 alpha 掩盖错位；明显错位应重做。若缩放／混合大幅改变向量，用支持法线的工具重归一化。
- 用原始色图的 alpha 通道替换生成图 alpha。用 Pillow 等工具检查尺寸相同、每方向轮廓与 alpha 一致、透明像素真实存在；以叠图检查屋脊、檐线、墙角和地基是否逐帧对准。法线的偏色是向量编码，不是最终画面；蓝紫色外观也不证明光向正确。
- 保留原图、模型、任务 ID、提示词与处理记录。历史瞭望塔画布为 `8210131c9b0b4fa5b1928771509de35d`，任务 `20261212110203658412737`。不要为通用批处理重跑会改写火把的旧工具。

## 入库与验收

- 在 `game-archive/` 用 `node cli/index.mjs describe assets.normal-map.upload` 查参数。核实档案和资产 ID 后依授权上传 PNG 或无损 WebP，保留主图身份和占地。由[服务端](../../../game-archive/server/assets.mjs)校验 normal_map 描述符。上传下载回归用 `node --test test/cli-content.test.mjs`。
- [视觉适配器](../../../game/scripts/assets/user_asset_visual_adapter.gd) 按相同区域切分颜色与法线。保留旧无贴图路径。仓库根执行 `python3 tools/run_contracts.py --test building_visual` 检查方向与材质绑定。
- [画面验收](../godot-debug/SKILL.md) 用 [building_demo](../../../game/tests/fixtures/battlefields/building_demo.json) 或实际目标图。固定位置与镜头，对照四象限、白天、夜晚和暖色侧光，检查方向、锚点和透明边缘。需要降低浮雕感先调 normal_scale。headless 不证明实际光照正确。
