---
name: iso-tactical-map
description: >-
  Generates complete, uncropped, plant-free isometric 2D voxel/pixel-art SRPG tactical battle
  maps via the libtv CLI using General Image 3 (2K/4K/8K). Feeds a precision isometric diamond
  grid base image (28x28, 56x56, 84x84, 112x112, 224x224, or custom NxM) together with a
  plant-free tile material sheet for seamless repeatable ground across adjacent 2×2 cells, generous dark
  margins with zero edge clipping, and no unwanted trees/foliage/UI. Use when the user asks
  for isometric tactical maps / 战棋地图 / 大尺寸方块地图 / 网格约束地图 / 无植物地形棋盘, or
  wants to generate custom grid base templates for libtv map generation.
---

# Isometric SRPG Tactical Map (`libtv`)

Generates full, uncropped floating isometric voxel battlefields with exact grid-scale control via
**General Image 3** (`nebula-3`, `modeType=image2image`, `ratio=16:9`, `thinking=HIGH`).

## Why Two References (Grid Base + Tile Sheet)

- **Grid base** (`assets/grid_<N>x<N>.png`): locks the exact tile count, 2:1 isometric projection,
  diamond silhouette, base slab thickness, and ~10% dark margin on all 4 edges. Text-only grid
  counts (e.g. "28x28") collapse into ~10x10 chunky blocks; feeding the base image forces ~1:1
  adherence.
- **Pure terrain tile sheet** (`assets/tactical_tiles_3x6.png`): supplies 18 plant-free isometric
  pixel blocks (grass/dirt/stone/brick/cobble/water, snow/snow-rock/blue-ice/dark-slate/basalt/lava,
  sand/dune/carved-sandstone/red-sandstone/terracotta/gravel) without leaking flowers, trees, or UI.

## 地表材质与四块拼接验收

默认生成可双向重复平铺的方块顶面。网格底图控制地块尺寸和位置，方块表提供材质与配色。保留地形高度和逻辑格数，避免把参考图的棋盘底色、单块外框和侧面阴影画到平地上。

1. 同高度、同材质的地面沿两个地面轴连续铺设。让左右边、上下边的纹理对应，统一方向、密度、亮度。石路用小石块跨格错缝，土路用连片细颗粒。避免单格边框、四边倒角、独立暗角和每格重复的醒目斑点。
2. 只在真实高差、台阶立面和地图外沿表现立体棱边。材质交界按道路、地貌自然过渡。建筑投影可以跨格，不能烘焙进每块重复贴图。
3. 原图按 100% 查看。每种主要地表选一片无遮挡的同高区域，沿两个等距轴检查相邻 **2×2 四块**，横纵接边和四角交点应融成整体。若出现贯穿的十字缝、棋盘明暗或每格独立收边，保留布局重绘地表。另查台阶和挡墙仍能读出高度。
4. 若交付独立地表贴图，再把**同一张无光照正方形顶面**原向复制四份，做 2×2 无间距平铺预览，检查中央接缝和四角。不要靠翻转、旋转或模糊接缝掩盖问题。地图原画的目视检查只能确认观感，不能证明导出的纹理可无缝循环。

脚本默认隐藏平地格线，兼容 `--no-hard-grid`。明确需要可见战棋格时加 `--hard-grid`，保持格线下方的材质连续。重绘已有地图时，用同一画布与分组，传入 `--layout-node` 指定旧图节点 ID，使用新 `--name` 保留上一版。示例见下方。

## Proven Resolution × Grid Count Sweet Spots

The visual style shifts sharply around **~40–60 px per tile width**:
- **≥ 60–80 px/tile** → enough detail for continuous paving or optional tactical lines with `--hard-grid`.
- **~40 px/tile** → stepped voxel cliffs/shores stay 1:1, while flat ground blends into **seamless micro-voxel terrain** (ideal for macro SLG / engine-overlaid translucent grids).

| Resolution | Output Size | Hard-Grid Sweet Spot | Hard-Grid Limit | Seamless Micro-Voxel |
| :--- | :--- | :--- | :--- | :--- |
| `2K` | `2720×1530` | `16×16` ~ `28×28` | `28×28` | `56×56` |
| `4K` | `5440×3060` | **`56×56`** (28×2, 3,136 tiles) | **`84×84`** (28×3, 7,056 tiles) | `112×112` (28×4) |
| `8K` | `10880×6120` | **`112×112`** (28×4, 12,544 tiles) | `168×168` (28×6) | **`224×224`** (28×8, 50,176 tiles) |

## Model Selection Guide

| Model | Best Use | Notes |
| :--- | :--- | :--- |
| **General Image 3** (`nebula-3`) | **Tactical battle maps (default)** | Best grid/layout adherence, crisp orthographic voxel edges, supports `2K` / `4K` / `8K`. |
| **Lib Image 2.6 Pro** | Scenic pixel-art biome dioramas & promo art | Rich flora, waterfalls, tilt-shift DOF; less strict on exact grid templates. |
| **Seedream 5.5** | HD-2D soft-lit miniature voxel concept art | Best lighting & volumetric depth; softer/rounder than hard pixel art. |

## Bundled Assets

Located in `.agents/skills/iso-tactical-map/assets/`:
- `grid_28x28.png` (`1920×1080`) — 28×1, 784 tiles
- `grid_56x56.png` (`3840×2160`) — 28×2, 3,136 tiles
- `grid_84x84.png` (`3840×2160`) — 28×3, 7,056 tiles
- `grid_112x112.png` (`3840×2160`) — 28×4, 12,544 tiles
- `grid_224x224.png` (`7680×4320`) — 28×8, 50,176 tiles
- `tactical_tiles_3x6.png` (`1648×928`) — 3×6 plant-free pure terrain/stone/ice/lava/desert tile sheet

## Usage

Requires a logged-in `libtv` and a local `.libtv/project.json` in the working directory. Run from the project root unless a map has its own canvas binding.
Keep generated maps and all derived files under `tactical_maps/`, including final battlefield JSON,
terrain textures, building sheets, and preview renders. For a playable map, follow
[`battlefield-from-image`](../battlefield-from-image/SKILL.md) to assemble the local bundle and
verify it in the game-archive frontend. Import the accepted bundle through game-archive and
publish a release there for Godot to download. Keep Godot's `game/assets/` and `game/data/battlefields/`
out of the generation and preview workflow. The local workspace is Git-ignored. If a final artifact
is approved for Git, add its exact path explicitly and leave the working files ignored.

### 1. Generate a map with a bundled grid base

```powershell
$S = ".agents/skills/iso-tactical-map"
python "$S/scripts/generate_map.py" `
  --name "snow_fortress_56" `
  --grid "$S/assets/grid_56x56.png" `
  --tiles "$S/assets/tactical_tiles_3x6.png" `
  --grid-size "56x56" `
  --resolution 4K `
  --scene "雪原冰堡战棋地图：使用方块表第二行的纯白雪块、积雪灰岩、霜面蓝冰、粗粒深板岩与灰玄武岩，建双层阶梯雪堡、冰封裂谷湖面与两座石桥隘口" `
  --out-dir tactical_maps
```

For `8K` (`112x112` with optional `--hard-grid` or `224x224` micro-voxel), pass `--resolution 8K` (automatically saves a 1080p `*_preview.png` alongside the ~100 MB 8K PNG):

```powershell
python "$S/scripts/generate_map.py" `
  --name "desert_citadel_112_8k" `
  --grid "$S/assets/grid_112x112.png" `
  --tiles "$S/assets/tactical_tiles_3x6.png" `
  --grid-size "112x112" `
  --resolution 8K `
  --scene "沙漠古国要塞：使用方块表第三行的浅橙细沙、波纹沙丘、雕纹砂岩、砾漠戈壁与第一行深潭碧水，建阶梯砂岩神殿王城、绿洲运河与五座砂岩石桥" `
  --out-dir tactical_maps
```

### 2. Create a custom grid base (any square or rectangular `cols x rows`)

```powershell
# 168x168 (28x6) for 8K hard-grid upper bound
python "$S/scripts/make_grid_base.py" --cols 168 --rows 168 --width 7680 --height 4320 -o tactical_maps/grid_168x168.png

# Rectangular 64x36 tactical corridor
python "$S/scripts/make_grid_base.py" --cols 64 --rows 36 --width 3840 --height 2160 -o tactical_maps/grid_64x36.png
```

Template resolution rule of thumb: keep each grid cell ≥ ~30 px wide in the template (`1920×1080` for ≤28, `3840×2160` for 56–112, `7680×4320` for 168–224).

### 3. 暖石阶镇重绘示例

在已有暖石阶镇画布绑定的目录运行。仅该画布可以使用下方 V2 的节点 ID。其他地图应改用自己的分组、参考节点、底图和格数。

```bash
cd "tactical_maps/amber_steps"
S="../../.agents/skills/iso-tactical-map"
python3 "$S/scripts/generate_map.py" \
  --name "amber_steps_paving" --group "暖石阶镇" --layout-node "i-ApxvDgfsMg" \
  --grid "grid_16x16.png" --tiles "$S/assets/tactical_tiles_3x6.png" \
  --grid-size "16x16" --resolution 2K --preview --out-dir "." \
  --scene "保留五栋建筑、三层台地、石梯和广场。只重绘水平地表，细小暖灰石块沿街道跨格错缝铺设，去掉方形土斑，四块地皮拼成完整路面。"
```

## Gotchas

- **Zero plants means zero plants in the reference too**: if any tile in the tile sheet has flowers, grass tufts, or lily pads, the model will scatter them across the map. Keep `tactical_tiles_3x6.png` strictly bare terrain/stone.
- **Do not feed cropped game screenshots** when generating full floating islands — General Image 3 closely copies reference framing and will clip the edges or reproduce HUD bars.
- **Parallel batching in LibTV**: when creating multiple nodes in the same group, create/upload sequentially first, then run `libtv node <nodeKey> -g <groupId> --run` in parallel. Concurrent `create` calls on the same group can race on group membership.
- **Reliable URL extraction**: `libtv node create ... --run` emits two JSON objects to stdout. Query `libtv node <nodeKey> -g <groupId>` after `--run` finishes to fetch the final CDN URL cleanly (`generate_map.py` handles this automatically).
- **8K file size**: `10880×6120` PNGs are ~95–110 MB; use the auto-generated `*_preview.png` for quick visual inspection and inspect 100% center crops to verify per-tile grid sharpness.
