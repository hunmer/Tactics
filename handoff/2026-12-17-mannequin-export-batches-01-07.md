# Handoff: 64px 3H 素体动作 01–07 批次精灵图生成与复现手册

- **日期**：2026-12-17
- **关联提交**：`7ea2145`（新增 `throw`）、`8b71baa`（统一 `sword_slash` / `greatsword_cleave` / `lance_thrust`）、`6c56676`（重绘 `dagger_stab` / `axe_sweep` / `bow_shoot` / `shield_bash`）、`863a163`（`pack --flip` 水平镜像支持）、`75a2dee`（提示词指南）
- **输出根目录**：`gen/mannequin/export_batches/`（gitignored，可随时离线重生成）
- **素材源库**：`.agents/skills/sprite-to-mannequin/presets/64px_3h.json`（共 51 个入库动作，完整动态预览见 `.agents/skills/sprite-to-mannequin/preview.html`）

---

## 1. 背景与目标

将 64px 3 头身区块化语义色块素体（`64px_3h`）的 **37 个核心动作**（含步行、奔跑、受击、倒地、战斗姿态、剧情动作，以及画风 100% 统一的高清修长 10 套 16 帧攻击动作），按 **每批 ≤ 6 行、每行 1 个动作（`--sheet-layout rows`）** 的规范分别导出到 7 个独立目录 `batch_01`–`batch_07`，供后续角色换皮、红框迁移或分层试穿管线直接消费。

> 另注：5 向待机精灵图（`stand_front`、`stand_back`、`idle_breath`、`diag_se_idle`、`diag_ne_idle`）独立存放在 `gen/mannequin/idle_5dir/`，未混入 01–07 批次。

---

## 2. 01–07 批次映射总览

| 批次 | 输出目录 (`gen/mannequin/export_batches/<dir>`) | `--name` | 规格（像素 / 网格） | 包含动作（自上而下，每行 1 个） |
| --- | --- | --- | --- | --- |
| **01** | `batch_01_walk_run` | `batch01_walk_run` | `384×384` (6列×6行) | `walk_down`, `walk_left`, `walk_up`, `run_down`, `run_left`, `run_up` |
| **02** | `batch_02_diag_combat` | `batch02_diag_combat` | `512×384` (8列×6行) | `diag_se_run`, `diag_ne_run`, `attack_left`, `diag_se_hurt`, `diag_ne_hurt`, `pose_left` |
| **03** | `batch_03_downed_pose` | `batch03_downed_pose` | `448×384` (7列×6行) | `diag_se_downed`, `diag_ne_downed`, `hurt`, `downed`, `guard`, `ready` |
| **04** | `batch_04_combat_story` | `batch04_combat_story` | `192×384` (3列×6行) | `crouch`, `battle_jump`, `battle_dash`, `victory`, `sit`, `gesture` |
| **05** | `batch_05_story_rest` | `batch05_story_rest` | `64×192` (1列×3行) | `fall_sit`, `shrug`, `wave` |
| **06** | `batch_06_attack_melee` | `batch06_attack_melee` | `1024×320` (16列×5行) | `sword_slash`, `greatsword_cleave`, `lance_thrust`, `axe_sweep`, `dagger_stab` |
| **07** | `batch_07_attack_ranged_spec` | `batch07_attack_ranged_spec` | `1024×320` (16列×5行) | `bow_shoot`, `staff_cast`, `hammer_slam`, `shield_bash`, `throw` |

每个批次目录固定产出：
- `<name>_sheet.png`：1× 原生透明 RGBA 精灵图（单格 `64×64`）
- `<name>_sheet_guided.png` + `.meta.json`：带代码绘制实际包围盒红框与行级头/脚基准线的引导图
- `<name>_sheet.json`：动作名、起止行列、帧数、FPS 元数据
- `<name>_prompt.txt`：配套换皮/迁移提示词模板
- `<name>_qa_light.png` / `<name>_qa_dark.png`：浅/深背景质检总览图
- `strips/` 与 `gifs/`：拆分的单动作 PNG 序列条及预览 GIF

---

## 3. 一键复现步骤（全离线，0 次 LibTV 调用）

在仓库根目录 `e:\Tactics`（Windows PowerShell）依次执行以下 7 条命令即可完整重建 `batch_01`–`batch_07`：

```powershell
$script = ".agents/skills/sprite-to-mannequin/scripts/sprite_to_mannequin.py"
$root   = "gen/mannequin/export_batches"

# 01 步行 + 三向奔跑 (384x384, 6x6)
python $script pack --preset 64px_3h --actions "walk_down,walk_left,walk_up,run_down,run_left,run_up" --sheet-layout rows --gif --out "$root/batch_01_walk_run" --name batch01_walk_run

# 02 斜向奔跑/受击 + 朝左徒手攻击/斜站姿 (512x384, 8x6)
python $script pack --preset 64px_3h --actions "diag_se_run,diag_ne_run,attack_left,diag_se_hurt,diag_ne_hurt,pose_left" --sheet-layout rows --gif --out "$root/batch_02_diag_combat" --name batch02_diag_combat

# 03 斜向/普通倒地 + 受击 + 防御/蓄力 (448x384, 7x6)
python $script pack --preset 64px_3h --actions "diag_se_downed,diag_ne_downed,hurt,downed,guard,ready" --sheet-layout rows --gif --out "$root/batch_03_downed_pose" --name batch03_downed_pose

# 04 战斗姿态 + 剧情动作 (192x384, 3x6)
python $script pack --preset 64px_3h --actions "crouch,battle_jump,battle_dash,victory,sit,gesture" --sheet-layout rows --gif --out "$root/batch_04_combat_story" --name batch04_combat_story

# 05 剩余剧情动作 (64x192, 1x3)
python $script pack --preset 64px_3h --actions "fall_sit,shrug,wave" --sheet-layout rows --gif --out "$root/batch_05_story_rest" --name batch05_story_rest

# 06 近战武器攻击集合 (1024x320, 16x5)
python $script pack --preset 64px_3h --actions "sword_slash,greatsword_cleave,lance_thrust,axe_sweep,dagger_stab" --sheet-layout rows --gif --out "$root/batch_06_attack_melee" --name batch06_attack_melee

# 07 远程与特殊武器攻击集合 (1024x320, 16x5)
python $script pack --preset 64px_3h --actions "bow_shoot,staff_cast,hammer_slam,shield_bash,throw" --sheet-layout rows --gif --out "$root/batch_07_attack_ranged_spec" --name batch07_attack_ranged_spec
```

### 可选参数：水平镜像（反方向导出）
- 整张图镜像：追加 `--flip`
- 仅翻转单个动作：在 `--actions` 中加 `:flip` 后缀（例如 `"sword_slash:flip,bow_shoot"`），详见 `.agents/skills/sprite-to-mannequin/SKILL.md`。

---

## 4. 新增或重绘单个 16 帧攻击动作的标准流水线（如需扩展）

若后续需要新增/重绘单个 16 帧动作并重新打包对应批次，严格复用已验证的 4 步流水线（完整提示词技巧与避坑见 `.agents/skills/sprite-to-mannequin/references/general-image-3-action-prompt-guide.md`）：

1. **生成 `4×4` 整数 `8×` 锚点原图（`2048×2048`）**：
   - 参考脚本：`gen/mannequin/run_weapon4_regen.py` / `gen/mannequin/run_weapon3_regen.py` / `gen/mannequin/run_throw_gen.py`。
   - 白底 `256×256` 原生网格放大 8× → `2048×2048`，将标准 45° 锚点贴在 `r1c1`（F1）与 `r4c4`（F16），经 `libtv` CLI 调 `General Image 3`（`ratio=1:1`, `resolution=2K`, `thinking=HIGH`, `outputType=png`）。
   - **坑点**：下载节点成图时必须读 `data.url[0]`（列表），切勿误取 `data.params.imageList[0].url`。
2. **1× 还原、比例校准与防闪烁 GIF 预览**：
   - 原生 1× 采样：`python gen/mannequin/build_weapon_gif.py --action <name> [--snap-ground 5]`
   - 若中间帧出现整体缩放膨胀（如 `42–51px` vs 锚点 `38px`）：用 `gen/mannequin/calibrate_weapon4.py` 对 `2048×2048` 原图按统一比例重采样回 `38px`（保留低姿弓步自然下沉 `36–37px`）。
   - 若 `F15 == F16` 导致连帧静止：用 F16 锁死下肢 `y>=51`、上身下移 `1px` 构造 `37px` 呼气缓冲帧；清理 `y>=40` 镂空夹缝误量化出的杂黄像素为透明。
   - **Pillow 10.4 GIF 避坑**：必须先合成 `RGB`、映射到单一共享全局调色板、以 `disposal=1` 保存，并跑逐帧解码 `max_diff == 0` 校验（`build_weapon_gif.py` 已内置）。
3. **自动化顺序门禁 + 人工目视 QA**：
   - `python .agents/skills/sprite-to-mannequin/scripts/check_sequence_order.py <strip.png> --no-loop --max-foot-drift 1 --max-height-delta 5`（过顶举臂类如 `greatsword_cleave` / `staff_cast` / `hammer_slam` 可放宽 `--max-height-delta 10`）。
   - 必须通过读图检查 `<name>_qa_sheet.png` 的浅/深底逐帧轮廓、双眼与杂点，再请用户验收。
4. **验收通过后入库与重打包**：
   - 复制到 `.agents/skills/sprite-to-mannequin/resources/64px_3h/strips/attack/<name>-45.png`。
   - 新动作需注册到 `.agents/skills/sprite-to-mannequin/presets/64px_3h.json`（`groups.combat`、`groups.weapon_attacks`、`actions`、`aliases`）。
   - 运行 `python .agents/skills/sprite-to-mannequin/scripts/build_preview_html.py`，自动提交 Git，再重跑第 3 节对应的 `pack` 命令。

---

## 5. 环境与注意事项

- 本机默认 `python` 为 **Python 3.8**（新脚本顶部加 `from __future__ import annotations`），终端为 **Windows PowerShell 5.1**（命令分隔用 `;` 而非 `&&`）。
- 下游分层试穿已接入 02–07 批（见提交 `b54b21f`、`a86e30a`）；如修改 `batch_01`–`batch_07` 的动作顺序或列名，需同步核对下游试穿脚本。

---

## 6. Suggested Skills

后续会话继续处理素体打包、新增动作、换皮迁移或武器挂接时，建议加载以下 Skills：
- `sprite-to-mannequin`（`.agents/skills/sprite-to-mannequin/SKILL.md`）— 素体库打包、红框引导图、动作入库与顺序质检核心技能。
- `libtv-cli`（`C:\Users\Administrator\.gemini\config\skills\libtv-cli\SKILL.md`）— 需要新增或重绘素体动作时，通过 `libtv` CLI 调用 `General Image 3`。
- `sprite-style-transfer`（`.agents/skills/sprite-style-transfer/SKILL.md`）— 需要将具体角色外观迁移到 01–07 批次素体精灵图时使用。
- `weapon-equip-system`（`.agents/skills/weapon-equip-system/SKILL.md`）— 需要为 `batch_06` / `batch_07` 的空手攻击动作挂接像素武器与校准手部遮挡时使用。
