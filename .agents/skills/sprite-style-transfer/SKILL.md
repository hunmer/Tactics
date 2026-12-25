---
name: sprite-style-transfer
description: >-
  将角色设定图迁移到现有 NPC 精灵画风。Tactics 默认用 Google Flow 五红框批量生成，
  以四个已有 NPC 锁定风格，用覆盖率采样、深色轮廓和限色输出清晰的透明像素小人。
  支持单人重绘、libtv 两阶段 Q 版转换、指定姿势及 Spine/Live2D 拆件。
---

# Sprite Style Transfer

## Tactics NPC 默认流程

用户指定的模型、平台、数量或尺寸优先。常规 NPC 设定与静态精灵使用下面的流程，包括单人补画。脚本依赖 Python、Pillow 和 NumPy，从仓库根目录运行。原图和每批结果分目录保留，不覆盖已确认素材。

### 1. 准备五红框模板

每批最多 5 个目标，超过则按顺序分批。取项目中同画风的透明正面待机原生帧作为参照，优先选择不同体型和服装。按行排列，前 4 格固定参照，后 5 格依次为中间、中右、左下、下中、右下。尾批有 N 人时使用前 9−N 格作参照，最后 N 格画框。单人补画只框右下格。

```sh
S=".agents/skills/sprite-style-transfer/scripts"
B="gen/npc_transfer/batch01"
python3 "$S/npc_batch.py" prepare --out "$B" \
  --refs "elder.png" "painter.png" "hostess.png" "orphan.png" \
  --characters "磨坊主，米帽、面粉袋" "山村猎户，绿兜帽、木弓" "老樵夫，红帽、铁斧" "马夫，蓝衫、缰绳" "难民大娘，紫头巾、布包"
```

将示例文件和描述换成实际角色。检查 `guide.png` 的 3×3 透明模板和 `prompt.txt` 中的图号、格位、道具是否一一对应。参照按原生像素最近邻放大 8 倍，模板为 1344×1344。

### 2. 一批一次生成

默认通过项目的 [ego-imagegen](../ego-imagegen/SKILL.md) 和 ego-browser 操作 Google Flow，选择 Nano Banana 3、1:1、2K、每次 1 张。先附 `guide.png`，再按描述顺序附上每人的单独设定图，满批共 6 张输入图。使用生成的提示词。要求只重画红框，去掉红框，保留同行脚底线和像素颗粒，输出原生透明 RGBA PNG。

下载原始文件至批次目录的 `generated.png`，不要用网页缩略图。先核对透明通道、角色顺序、全身边界和标志道具。只提取目标格，参照格始终沿用项目原素材。错位、漏画、道具串用时只重做失败角色。

### 3. 清晰缩图与验收

```sh
python3 "$S/npc_batch.py" extract --input "$B/generated.png" --out "$B"
```

- 默认读最后 5 格。尾批显式传 `--count N`，与准备时的目标数相同。成人默认高 39 像素，儿童用 32，例如两人尾批传 `--count 2 --heights 39 32`。单人儿童传 `--count 1 --heights 32`。
- 直接从原始透明格裁切。每个目标像素采样 9×9 个点，Alpha ≥128 的覆盖率超过 32% 才保留。取四邻域外轮廓，边缘和内部按亮度分别取约第 17 和 48 百分位的原色。边缘压到深褐色，每人最多 28 色，无抖动，透明度仅 0 或 255。禁止将一次最近邻缩小作为最终交付。
- 满批输出 `slot5.png` 到 `slot9.png`，每人 64×64，脚下留 1 像素。用 `preview.png` 的 5 倍整数放大图和原图并排检查脸、细道具、轮廓断点及孤立像素。缩小导致的缺损先从原图调整采样，不反复缩放成品。
- 多批合并按原名单顺序放置，保留原分辨率设定图、透明原生帧和最近邻整数倍预览。仅看效果时不接入游戏。

## 其他画风和特殊需求的可选流程

以下 libtv 流程适用于高头身预转换、姿势约束、非标准表格和拆件。只有选择该流程时才需要 libtv。Tactics 透明 3×3 表仍优先用上面的清晰缩图脚本，纯色背景才用下方的去底提取流程。

Backed by a 12-condition empirical benchmark ([references/benchmark.md](./references/benchmark.md)):

| Scenario | Recommended Pipeline | Model(s) | Why |
| :--- | :--- | :--- | :--- |
| **Default (Tall 6–8H concept art → Chibi pixel NPC)** | **Two-Stage** (`-Stage two-stage -Mode box` or `guide`) | Stage 1: `Seedream 5.5` → Stage 2: `Lib Image 2.6 Pro` | Closing the 7H→2.5H proportion gap first eliminates sub-pixel/anime drift; `Lib Image 2.6 Pro` locks coarse pixel blocks 1:1 in both Mode A and Mode B. |
| **Already have a 2–3H Mini/chibi character** | **Stage 2 only** (`-Stage slot -Mode box` or `guide`) | `Lib Image 2.6 Pro` | Mode A (`box`) needs zero manual color-block prep; add Mode B (`guide`) if you want strict weapon/wing/silhouette placement. |
| **Single-stage direct 7H → Pixel (skip Stage 1)** | **Stage 2 + Mode B** (`-Stage slot -Mode guide`) | `General image V2.1` | Strictly obeys the extracted coarse pixel silhouette + 4px color blocks (best single-stage 1:1 pixel-grid lock, low drift on untouched NPCs). |
| **Avoid in Stage 2** | Do **not** use `Seedream 5.5` for Stage 2 low-res pixel fill | — | Strong copy-paste prior causes smooth vector/high-res paste-ins (especially when fed a Mini ref). Use `Seedream 5.5` **only** for Stage 1 chibi compression. |

Requires `libtv` logged in and `.libtv/project.json` in the cwd (`libtv project use <canvas-uuid>`).
Run from the project root with `$S = ".agents/skills/sprite-style-transfer/scripts"`.

### Fallback When `libtv` Is Unavailable (IMPORTANT)

Before running `generate.ps1`, check whether `libtv` is installed and authenticated (`Get-Command libtv -ErrorAction SilentlyContinue; libtv account info`).
- **If `libtv` is NOT installed or NOT logged in**: **Do NOT fabricate HTTP calls or silently abort.** Immediately inform the user that local `libtv` is unavailable and **ask the user to provide an alternative image-generation channel/backend** (for example: OpenAI GPT-Image API, Google Gemini / NanoBanana API, Volcengine Seedream API, local ComfyUI workflow, an installed image-generation MCP tool, or manual web UI upload).
- **Everything else remains 100% local & reusable**: Still run all Python scripts (`make_slot_ref.py`, `prep_next_pass.py`, `extract_slot.py`, `make_parts_4col.py`) locally and render the exact prompt from `templates/*.txt` (replacing `{{Node ...}}` placeholders with the backend's image reference syntax such as "Image 1 / Image 2"), then send the prepared reference image(s) + prompt through the user's chosen channel and continue post-processing (`prep_next_pass.py` / `extract_slot.py`) on the returned image.

---

## Optional libtv Procedure

### 1. Prepare the Target-Slot Reference Sheet (`make_slot_ref.py`)

Auto-detects the empty slot (or uses `--target-slot r,c`), draws a clean red guide box aligned to the row's foot baseline, and writes `<out>.meta.json` for automatic extraction later.

**Mode A (Red-boxed empty slot — fastest, recommended with Two-Stage + `Lib Image 2.6 Pro`):**

```powershell
python "$S/make_slot_ref.py" `
  --sheet path/to/npcs.png `
  --out gen/npc_transfer/ref_box.png `
  --mode box --rows 3 --cols 3 --target-slot auto --pixel-size 4
```

**Mode B (Red box + extracted existing NPC contour + flat color blocks — best for strict silhouette locking or single-stage `General image V2.1`):**

```powershell
python "$S/make_slot_ref.py" `
  --sheet path/to/npcs.png `
  --out gen/npc_transfer/ref_guide.png `
  --mode guide --rows 3 --cols 3 --target-slot auto --template-slot auto --pixel-size 4 `
  --hair "#F2E0A2" --skin "#E8B6A2" --eye "#4A90D9" `
  --top "#ECF0F7" --bottom "#708AAE" --accent "#CCA85C" --boots "#ECF0F7" `
  --extras "wings,spear-left,headgear"
```

- `--template-slot auto` picks the cleanest (narrowest) existing NPC on the sheet as the neutral body skeleton; pass `--template-slot 2,1` to pin a specific NPC's pose/proportions.
- Inspect the generated `ref_box.png` / `ref_guide.png` visually to verify the red box has clean margin and doesn't touch adjacent sprites.

### 2. Generate via `libtv` (`generate.ps1`)

**Option 1 — Recommended Two-Stage Pipeline (7H illustration → 2.5H Mini → Pixel NPC):**

```powershell
& "$S/generate.ps1" -Stage two-stage -Mode box `
  -Char path/to/char.png `
  -SheetRef gen/npc_transfer/ref_box.png `
  -Name valkyrie_slot9 `
  -CharDesc "金色麻花辫长发、蓝色眼睛、银白羽翼头饰、白蓝骑士铠甲、金色腰带、白色天使羽翼、右手垂直握持银蓝长枪" `
  -Ratio 3:4 -OutDir gen/npc_transfer
```

- Uses `Seedream 5.5` for Stage 1 (`valkyrie_slot9_mini.png`), automatically uploads it, then runs `Lib Image 2.6 Pro` for Stage 2 (`valkyrie_slot9.png`).
- Switch `-Mode guide` + `-SheetRef gen/npc_transfer/ref_guide.png` if you want exact pose/wing/weapon layout locking (yields the highest overall coarse-pixel + detail quality).
- Pass `-Count 4` to generate 4 Stage-2 candidates in one run for cherry-picking.

**Option 1B — Iterative Multi-Pass Sampling (`-Passes 2`, Recommended for Ultra-Simplified Doodle / Lineless Low-Res Pixel Styles):**

When Pass 1 still retains too much source armor detail, dark outlines, or smooth shading (common on extreme-deformed 1.5H doodles or lineless glowing FGO-style low-res pixels), enable `-Passes 2` so `generate.ps1` automatically extracts the Pass-1 character via `prep_next_pass.py`, erases + re-boxes the target slot on the **full multi-sample reference sheet**, and runs Pass 2 to complete the final 50% of style simplification **without losing character identity to a single neighbor**:

```powershell
& "$S/generate.ps1" -Stage slot -Mode box -Passes 2 `
  -Char gen/npc_transfer/valkyrie_mini.png `
  -SheetRef gen/npc_transfer/ref_box.png `
  -MetaFile gen/npc_transfer/ref_box.meta.json `
  -Name valkyrie_iter2 `
  -Model "Lib Image 2.6 Pro" -Ratio 1:1 -Resolution 2K -LibQuality high `
  -StyleDesc "纯黑底无黑线粗方格厚涂辉光像素艺术，零黑线描边，大块发光蓝眼与冰蓝金白像素星芒" `
  -CharDesc "金色麻花辫、蓝眼、银白羽翼头饰、白蓝铠甲金腰带、白色天使羽翼、银蓝长枪" `
  -OutDir gen/npc_transfer
```

You can also run `prep_next_pass.py` standalone on any Pass-1 generated sheet to prepare Pass-2 inputs manually:

```powershell
python "$S/prep_next_pass.py" `
  --input gen/npc_transfer/pass1_sheet.png `
  --box-rel "0.665,0.635,0.975,0.975" `
  --out-char gen/npc_transfer/pass1_char.png `
  --out-sheet gen/npc_transfer/pass2_boxed.png
```

**Option 2 — Single-Stage Mode B (`General image V2.1`, skips Stage 1):**

```powershell
& "$S/generate.ps1" -Stage slot -Mode guide -Model "General image V2.1" `
  -Char path/to/char.png `
  -SheetRef gen/npc_transfer/ref_guide.png `
  -Name valkyrie_b1 `
  -CharDesc "金色麻花辫长发、蓝色眼睛、银白羽翼头饰、白蓝骑士铠甲、金色腰带、白色天使羽翼、右手垂直握持银蓝长枪" `
  -Ratio 3:4 -OutDir gen/npc_transfer
```

### 3. Extract Clean Transparent Sprite & Verify (`extract_slot.py`)

Uses the `.meta.json` saved in Step 1 to crop the target slot at any output resolution (1K/2K/4K), removes the solid sheet background via 4-connected border flood-fill (preserving interior white armor/highlights), strips stray edge fragments, optionally downscales to native pixel-art height, and renders a side-by-side verification strip next to two reference NPCs:

```powershell
python "$S/extract_slot.py" `
  --input gen/npc_transfer/valkyrie_slot9.png `
  --meta gen/npc_transfer/ref_box.meta.json `
  --out gen/npc_transfer/valkyrie_sprite_rgba.png `
  --native-auto `
  --preview gen/npc_transfer/valkyrie_preview.png
```

- Omit `--native-auto` if you want the full 2K cropped transparent PNG first, or pass `--native-height 48 --canvas 64x64` to match a fixed game sprite tile size.
- Open `valkyrie_preview.png` to verify pixel block scale, outline thickness, and palette consistency right beside the original sheet's NPCs.

---

## Optional Fallback / Advanced Mode: 4-Column Exploded Parts + Merge

Use this optional mode instead of direct full-sheet slot filling when:
- The reference sheet has many tiny characters (e.g. 5×8) so a single slot lacks resolution for fine face/armor detail;
- Direct slot transfer feels slightly flat or stiff and you want the model to learn the target style's modular anatomy;
- You want **both** the assembled full-body character **and** separated transparent modular parts (head/hair, torso, wings/cape, arms/hands, boots/legs, weapons) ready for Spine 2D / Live2D / Unity 2D rigging.

> **Model rule**: Always use **`Lib Image 2.6 Pro`** (`-Ratio 16:9 -Resolution 2K -LibQuality high`) for both Step 1 and Step 2. In benchmarks ([references/benchmark.md](./references/benchmark.md)), `Seedream 5.5` dropped the top merged box completely, and `General image V2.1` bled the target character into Column 3 (`MAE 16.44` vs `Lib Image 2.6 Pro`'s zero-bleed `9.96`).

### 1. Arrange 3 Reference Characters into a 4-Column Top Layout (`make_parts_4col.py`)

Crop 3 style-reference characters from a row of an existing sheet (or pass `--chars a.png,b.png,c.png`):

```powershell
python "$S/make_parts_4col.py" --step prep-top3 `
  --sheet path/to/sheet_5x8.jfif --rows 5 --cols 8 --row 5 `
  --out gen/parts_4col/step1_top3.png
```

### 2. Generate 5-Row Parts Breakdowns for Columns 1–3 (Column 4 Empty)

```powershell
& "$S/generate.ps1" -Stage parts-step1 `
  -SheetRef gen/parts_4col/step1_top3.png `
  -Name parts4col_step1 `
  -Model "Lib Image 2.6 Pro" -Ratio 16:9 -Resolution 2K -LibQuality high `
  -StyleDesc "日系手游 2 头身粗实暖深褐描边手绘 Q 版赛璐璐风格、简洁竖椭圆大眼、无像素化马赛克" `
  -OutDir gen/parts_4col
```

### 3. Draw Red Boxes on Column 4 (Top Merged + Bottom Parts)

```powershell
python "$S/make_parts_4col.py" --step box-col4 `
  --step1-sheet gen/parts_4col/parts4col_step1.png `
  --out gen/parts_4col/step2_col4_boxed.png
```

### 4. Generate Column 4's Modular Parts + Merged Full-Body Character

Pass the boxed 4-column table + your target Mini character reference (reusing the same `step2_col4_boxed.png` for any number of future characters!):

```powershell
& "$S/generate.ps1" -Stage parts-step2 `
  -SheetRef gen/parts_4col/step2_col4_boxed.png `
  -Char gen/npc_transfer/valkyrie_mini.png `
  -Name valkyrie_parts4col `
  -Model "Lib Image 2.6 Pro" -Ratio 16:9 -Resolution 2K -LibQuality high `
  -CharDesc "金色麻花辫长发、银白羽翼头饰、白蓝骑士铠甲、金色腰带、左右白色天使羽翼、银蓝长枪" `
  -StyleDesc "日系手游 2 头身粗实暖深褐描边手绘 Q 版赛璐璐风格、简洁竖椭圆大眼、无像素化马赛克" `
  -OutDir gen/parts_4col
```

### 5. Extract Merged Transparent Character & Individual Part PNGs

```powershell
python "$S/make_parts_4col.py" --step extract-col4 `
  --step2-sheet gen/parts_4col/valkyrie_parts4col.png `
  --out-dir gen/parts_4col/extracted `
  --prefix valkyrie --slice-parts
```

Outputs:
- `valkyrie_merged_rgba.png`: clean transparent full-body character assembled from Column 4's parts
- `valkyrie_parts_panel.png` & `valkyrie_col4_full.png`: inspection crops
- `valkyrie_parts/part_01.png .. part_NN.png`: every separated modular part sliced into an individual transparent RGBA PNG in reading order.

---

## Gotchas & Hard-Won Rules

1. **Always match `-Ratio` to the NPC sheet aspect ratio**: A `512×720` sheet fits `3:4`; a square 3×3 sheet should use `1:1`. Mismatched ratios cause cropping or vertical stretching of the existing 8 NPCs.
2. **Keep breathing room inside the red box**: Leave at least `8–12px` between the red box border and adjacent NPCs (and between the Mode B silhouette and the red border) so neighboring feet/weapons never bleed into the target slot.
3. **Never feed a clean vector Mini reference to `Seedream 5.5` in Stage 2**: Because the Mini reference already matches the target slot's chibi proportion and beige background, `Seedream 5.5` will copy-paste it verbatim without pixelating.
4. **PowerShell 5.1 quoting**: `generate.ps1` replaces embedded `"` with `'` automatically and caches uploaded files by SHA1 in `.libtv/ref_cache.json`. Do not add a `$count` local variable inside `generate.ps1` (case-insensitive collision with `-Count`).
5. **Interior whites survive flood-fill**: `extract_slot.py` keys out only pixels reachable from the crop border; if a dark-outlined sprite has a tiny gap in its outline touching the background, lower `--tol` (e.g. `--tol 24`) to prevent interior leaks.
