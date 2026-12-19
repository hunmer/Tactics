# 角色八方向 Turnaround + 单图单动作 + General Image 3 形象迁移流程

> 日期：2026-12-19  
> 验证角色：`best_friend`（`C:\Users\Administrator\Downloads\best_friend_20_frames_5cols.png`）  
> 验证工具：`libtv-cli`（`General Image 3` / `modelKey: nebula-3`）+ Python（Pillow / NumPy）  
> 关联文档：[2026-12-17-mannequin-export-batches-01-07.md](file:///E:/Tactics/handoff/2026-12-17-mannequin-export-batches-01-07.md)

## 一、核心结论与实测依据

本轮对模型、参考图、排版拆分与分辨率做了对照实验，确定标准工作流为：

**正面单帧 → 生成 8 方向环形 turnaround 参考图 → 拆分素体引导图为「单图单动作、每行 ≤ 8 帧」→ `General Image 3`（`ratio=auto`, `thinking=HIGH`, `outputType=png`）生成透明 RGBA 精灵图 → 自动切帧转 GIF / 合并图集。**

### 实测对比结论

1. **模型对比（`General Image 3` vs `Lib Image 2.6 Pro`）**
   - `batch_01_walk_run`：`General Image 3` 侧面朝左完全忠实引导图，头身比与像素颗粒最接近原图；`Lib Image 2.6 Pro` 侧面翻转为朝右。
   - `batch_02_diag_combat`：`General Image 3` 精准 `8/8/6/6/6/5 = 39` 帧、空位留白干净、正面/背面朝向准确；`Lib Image 2.6 Pro` 第 4 行斜右下正面受击错画成了背面。
   - 结论：**序列帧形象迁移统一只用 `General Image 3`**。

2. **参考图对比（原 20 帧精灵表 vs 新 8 方向 turnaround）**
   - 用 8 方向 turnaround 重跑 `batch_07`（16×5 = 80 帧，4K）后：
     - **非对称结构 100% 稳定**：左肩蓝色斜披风、右肩银色护肩、腰间棕色剑鞘在正面/侧面/弓步/高跳/投掷全角度一致（旧版剑鞘几乎丢失）。
     - **语义色点残留明显减少**，耗时从 `76s` 降至 `55s`。

3. **排版与分辨率对比（`batch_07` `02_staff_cast` / `03_hammer_slam`）**

   | 方案 | 整图分辨率 | `02` 中位单帧 | `03` 中位单帧 | 耗时 | 备注 |
   | --- | --- | --- | --- | --- | --- |
   | 双动作 `8×4` (`2K`) | `2336×1788` | `117×183 px` | `137×204 px` | `77s`（共享1次） | 零色点，但单帧像素偏小 |
   | 单动作 `8×2` (`2K`) | `3347×1216` | `168×262 px` | `192×294 px` | `119s + 54s` | 细节锐利，神态张力强 |
   | 双动作 `8×4` (`4K`) | `4672×3576` | **`227×364 px`** | **`264×404 px`** | **`70s`**（共享1次） | 面积约 `2K` 双动作的 `3.85×`，零色点 |

   - **默认单图单动作（每行 ≤ 8 帧，超出自动分行）**：如 16 帧排成 `8×2`（`2048×744`），结构最简单、可控性最高、无跨动作串行风险。
   - **批量省成本备选**：同一角色若要一次跑 2 个动作（`8×4`），**必须把 `resolution` 拉到 `4K`**，避免 `2K` 总像素预算下人物缩水。

---

## 二、标准四步流程

### 步骤 1：生成角色八方向 Turnaround 参考图

1. 从角色原精灵表提取纯净**正视图单帧**（如 `best_friend_20_frames_5cols.png` 的 `(1,1)` 格），用 `NEAREST` 整数倍放大置于纯白底 `512×512` 居中（不模糊像素边缘）。
2. 新建 LibTV 分组并上传正面参考图：
   ```powershell
   libtv group create "<char>_8dir_turnaround"
   libtv upload "<char>_front_ref" -f "<front_ref.png>" -g "<groupKey>" --x 40 --y 60
   ```
3. 调用 `General Image 3`：`ratio=1:1`, `resolution=4K`, `thinking=HIGH`, `outputType=png`。
4. **标准英文提示词**（将 `<refNodeKey>` 替换为上传后的节点 ID）：
   ```text
   Generate an 8-direction turnaround of the character in the uploaded image {{Node <refNodeKey>}}. Use the uploaded character as the true front reference. Keep a neutral idle pose with the same arm positions, legs, props and facial expression in all views. Only rotate the character around its vertical axis.

   Create exactly these eight views, each one a separate full-body sprite:

   Bottom center: true front view, facing directly toward the viewer, both eyes visible.
   Bottom right: front-right 3/4 view (about 45 degrees).
   Right: exact right side view (90 degrees).
   Top right: back-right 3/4 view (about 135 degrees).
   Top center: true back view, facing directly away from the viewer.
   Top left: back-left 3/4 view (about 225 degrees).
   Left: exact left side view (270 degrees).
   Bottom left: front-left 3/4 view (about 315 degrees).

   Keep the character’s proportions, colors, costume details, equipment and silhouette perfectly consistent across all eight views. Do not change the pose, gesture, or weapon position between views; only the viewing angle should change. Arrange the eight sprites evenly in a circular layout on a plain flat background.
   ```
5. 验收：检查 8 个角度顺序、背面/斜后无脸、左右不对称装备（披风、护肩、剑鞘等）旋转自洽。建议同时留存一份 `1536×1536` 轻量版用于快速上传。

---

### 步骤 2：拆分素体引导图（单图单动作，每行 ≤ 8 帧）

针对 `gen/mannequin/export_batches/<batch>/` 下的 `*_sheet_guided.png`：

1. 按水平纯红参考线（`r>180, g<60, b<60` 且贯穿长行）分割出各动作行带。
2. 行带内按垂直红线剔除后做列投影，精准裁出该动作的所有帧（无损 `RGB`，`NEAREST` 搬运）。
3. 按**每行最多 8 帧，多出来的分行**重新排布：
   - 例如 16 帧动作 → **`8列 × 2行`**（推荐画布 `2048×744`：`CELL_W=240, CELL_H=260, MARGIN_X=64, MARGIN_Y=72, ROW_GAP=80`）。
   - 每行上下画贯穿红线（2px），每帧外画紧贴红框（2px），**脚底统一对齐行底线**（`ry1 - 6 - frame_h`）。
4. 同步生成对应 `*_prompt.txt`，明确：
   - 行列数与每行实际帧数/空位（**务必与引导图一致**，不要沿用“全满无空位”的模板文字）。
   - 若后续需要挂接武器，必须加上：
     `全程严禁绘制弓、箭、法杖、战锤、盾牌或任何武器/投掷物/魔法特效，只画角色徒手动作姿态。`
   - 强化色点清理：
     `成品须完全替换为目标角色真实配色，严禁残留模板色块与任何荧光绿/粉红小点。`
   - 输出要求：透明背景 RGBA PNG，无红框、无参考线、无白底或伪透明棋盘格、无投影文字。

---

### 步骤 3：使用 `libtv-cli` 的 `General Image 3` 生成

> **重要**：所有 `libtv` 命令均**严格串行**执行，并为 `upload` 包裹 3–4 次重试以规避本机代理偶发的 TLS `ECONNRESET`。

1. 上传两张图到**同一个分组 `<groupKey>`**（`--left` 不允许跨组引用）：
   - `guided`：拆分后的单动作引导图（如 `01_bow_shoot_8x2_guided.png`）
   - `ref_8dir`：步骤 1 生成的 8 方向 turnaround 参考图（可用 `1536×1536` 预览图保证上传稳定）

2. 节点创建与运行命令（推荐用 Python `subprocess.run(argv)` 避免 PowerShell 中文转义乱码）：
   ```python
   prompt = (
       f"图1 {{{{Node {guided_key}}}}} 是 8列×2行 动作姿态与红框引导素体精灵表；"
       f"图2 {{{{Node {ref_8dir_key}}}}} 是目标角色的八方向环形 turnaround 像素设定图"
       "（包含正、右前、右、右后、背、左后、左、左前 8 个角度，请补充角色发色/服装/非对称装备描述）。"
       "请严格按图1坐标、每格姿态、朝向、眼位与脚底基线，参照图2对应角度的真实结构与左右非对称细节，"
       "将所有素体完全替换为图2的角色形象与像素画风；"
       "【重要】全程严禁绘制弓、箭、法杖、战锤、盾牌或任何武器/投掷物/魔法特效；"
       "严禁残留任何荧光绿或粉红语义色点。\n"
       + action_prompt_txt
   )
   cmd = [
       "libtv", "node", "--x", "420", "--y", "60",
       "create", node_name,
       "-t", "image",
       "-g", group_key,
       "-s", "model=General Image 3",
       "-s", "modeType=image2image",
       "-s", "ratio=auto",
       "-s", "resolution=2K",     # 单图单动作 8x2 用 2K 即可；若合 8x4 双动作则务必改 4K
       "-s", "thinking=HIGH",
       "-s", "outputType=png",
       "--left", guided_key,
       "--left", ref_8dir_key,
       "--prompt", prompt,
       "--run",
   ]
   ```
   - `libtv node ... --run` 为同步阻塞命令，直接等待终态 JSON 返回即可，不要另包轮询。
   - 终态 JSON 的 `data.url[0]` 为无水印原图 CDN URL，可直接用 `urllib.request.urlretrieve` 下载到本地（比再次调 `libtv download` 更稳、不易触发 TLS 断连）。

---

### 步骤 4：切帧、导出 GIF、HTML 检查与图集合并

1. **校验与切帧**：
   - 检查输出为 `RGBA`，统计 `alpha == 0` 占比（通常 `84%–89%`）。
   - 对 `alpha > 32` 做行列投影，断言行数/列数与引导图完全一致。
   - 清理极微噪点（`alpha < 24` 置零）。
2. **导出透明循环 GIF**：
   - 同一动作所有帧统一画布尺寸，水平居中、**脚底基线对齐**（`ch - pad - crop.height`）。
   - 建议帧间隔：步行 `140ms/帧`、奔跑 `100ms/帧`、攻击/施法 `90ms/帧`。
   - `RGBA → P`（`ADAPTIVE`, `255` 色 + index `255` 透明，`disposal=2, loop=0`）。
3. **离线 HTML 检查页**：
   - 支持棋盘格 / 深色 / 浅色 / 绿幕背景切换、`image-rendering: pixelated` 渲染、高度滑块及并排对照（参考图 / 引导 GIF / 成品 GIF）。
4. **合并回原角色精灵表**：
   - 先实测原角色图与生成图的中位角色高度（如 `best_friend` 为 `159px`，`batch_01 General 3` 为 `190.5px`）。
   - 按 `scale = ref_median_h / gen_median_h` 等比缩放后放入统一单元格（`256×256`），脚底统一对齐 `y=252`、水平居中，并同步导出 JSON 清单记录每行动作名、来源、帧数与坐标。

---

## 三、本轮参考产出（`best_friend`）

- 8 方向 turnaround 参考图：
  - [best_friend_front_ref.png](file:///E:/Tactics/gen/mannequin/export_batches/best_friend_turnaround/best_friend_front_ref.png)（正面单帧，`i-FUEiGRSyRA`）
  - [best_friend_8dir_turnaround_4k.png](file:///E:/Tactics/gen/mannequin/export_batches/best_friend_turnaround/best_friend_8dir_turnaround_4k.png)（`4096×4096`，`i-q70jVck5DQ`）
  - [best_friend_8dir_turnaround_preview.png](file:///E:/Tactics/gen/mannequin/export_batches/best_friend_turnaround/best_friend_8dir_turnaround_preview.png)（`1536×1536`，`i-GB4zFiO6zK`）
- `batch_01`（步行+奔跑）与图集合并：
  - [b01_out_general3.png](file:///E:/Tactics/gen/mannequin/export_batches/batch_01_walk_run/b01_out_general3.png)
  - [merged_best_friend_general3_6x10.png](file:///E:/Tactics/gen/mannequin/export_batches/batch_01_walk_run/merged_best_friend_general3_6x10.png) / [json](file:///E:/Tactics/gen/mannequin/export_batches/batch_01_walk_run/merged_best_friend_general3_6x10.json)
  - [preview/index.html](file:///E:/Tactics/gen/mannequin/export_batches/batch_01_walk_run/preview/index.html)
- `batch_02`（斜向奔跑+徒手连招+受击+站姿）：
  - [b02_out_general3.png](file:///E:/Tactics/gen/mannequin/export_batches/batch_02_diag_combat/b02_out_general3.png)（`2336×1752`，`8/8/6/6/6/5 = 39` 帧）
- `batch_07`（拆分、单/双动作与 8 方向对比）：
  - 拆分目录：[split_8cols/](file:///E:/Tactics/gen/mannequin/export_batches/batch_07_attack_ranged_spec/split_8cols)
  - 8 方向整批成品：[b07_out_general3_8dir.png](file:///E:/Tactics/gen/mannequin/export_batches/batch_07_attack_ranged_spec/b07_out_general3_8dir.png)（`7168×2240`）
  - 5 列总览对比页：[split_8cols/preview/index.html](file:///E:/Tactics/gen/mannequin/export_batches/batch_07_attack_ranged_spec/split_8cols/preview/index.html)

---

## 四、已知坑与规避

| 问题 | 原因 | 规避方案 |
| --- | --- | --- |
| `libtv` 报 `ECONNRESET` / `fetch failed` | 并发请求或本机代理瞬时 TLS 断连 | 严格串行提交；`upload` 加 3–4 次重试；出图后优先用返回的 CDN URL 下载 |
| `--left` 报错「不在当前 `--group` 子节点范围内」 | `libtv node -g` 限定上游节点必须在同组 | 在新分组内重新上传一份参考图，或直接复用同一分组 |
| 原 prompt 首行帧数与图片空位冲突（如 `batch_02` 写 48 帧无空位实际 39 帧） | 模板文案未同步实际帧数 | 生成前核对引导图实际每行帧数，显式写明留空列 |
| `2K` 下双动作 `8×4` 角色变小 | `2K` 按总像素预算分配 | 推荐单图单动作 `8×2`；若合双动作 `8×4`，必须改为 `resolution=4K` |
| 8 方向 turnaround 输出为白底 RGB | 提示词写了 `plain flat background` | 作参考图直接使用无影响；如需独立精灵需抠白底或加透明背景要求 |
| 引导图去红线时误删背面红描边 | 背面角色本身是亮红描边 | 仅删除水平贯穿长线和占行高 ≥70% 的垂直线，不要全局删红色 |
