# best_friend 动作更新与 Gemini 单动作拆层交接 · 2026-12-20

## 当前结论

本轮按动作 ID 去重，**重生成 16 个角色动作，共 196 帧**。其中 **5 个动作、80 帧已替换正式资源**，即第 07 批。另有 4 个三头身素体更新了动作库默认版本，均包含在上述 16 个 ID 中。重复试作和拆层不另计动作数。

**后续按一个动作一张图、一个独立 Gemini 会话处理，最多同时开 3 个标签页。** 第 07 批后来按此方式重新拆过，结果在 `single_parts/`，尚未写回正式资源。当前正式版仍来自较早的整批原图本地拆层。不要把两套结果混用。

## 1. 动作清单

| 批次 | 动作 | 动作 ID | 帧数 | 本轮状态 |
|---|---|---|---:|---|
| 01 | 正面步行 | `walk_down` | 6 | 新角色图待选 |
| 01 | 朝左步行 | `walk_left` | 6 | 新角色图待选 |
| 01 | 背面步行 | `walk_up` | 6 | 新角色图待选 |
| 01 | 正面奔跑 | `run_down` | 6 | 新角色图待选 |
| 01 | 朝左奔跑 | `run_left` | 6 | 新角色图待选 |
| 01 | 背面奔跑 | `run_up` | 6 | 新角色图待选 |
| 06 | 单手剑横斩 | `sword_slash` | 16 | 角色图生成后又更新了默认素体，尚未用新素体重跑 |
| 06 | 双手大剑重劈 | `greatsword_cleave` | 16 | 默认素体已修正，角色图已单独重跑到 V3，未发布 |
| 06 | 长枪突刺 | `lance_thrust` | 16 | 新角色图待选 |
| 06 | 战斧蓄力横扫 | `axe_sweep` | 16 | 角色图生成后又更新了默认素体，尚未用新素体重跑 |
| 06 | 匕首快速连刺 | `dagger_stab` | 16 | 新角色图待选 |
| 07 | 弓箭拉弦射击 | `bow_shoot` | 16 | 已替换，单动作拆层新版待验收 |
| 07 | 法杖举起施法 | `staff_cast` | 16 | 同上 |
| 07 | 战锤砸地重击 | `hammer_slam` | 16 | 同上 |
| 07 | 举盾格挡前推 | `shield_bash` | 16 | 同上 |
| 07 | 投掷攻击 | `throw` | 16 | 已用默认 V03 快速短投生成并替换，单动作拆层新版待验收 |

此前已有的待机、受击、倒地等不计入本轮。第 01 批部分正背面帧有披风或护肩换边、背跑披风消失。第 06 批整表仍是初版，查看大剑请直接打开 V3。

## 2. 源文件与角色生成

以下路径相对 Tactics 仓库根目录。**`gen/` 被 Git 忽略**，换机器需要另行同步生成原图、脚本、备份和候选包。工坊和动作库在仓库外。

- 工坊为 `/Users/Zhuanz/Documents/sprite-action-studio`。默认素体在 `/Users/Zhuanz/Documents/sprite-action-library/64px_3h/<动作ID>/<动作ID>-45.png`。大剑已修正挥动时体型膨胀、头部双重描边。单手剑、战斧、投掷三项的入库对照在 [defaults/preview.gif](../gen/mannequin/three_attacks/defaults/preview.gif)。选中投掷来自 [单图三行的 V03](../gen/mannequin/three_attacks/throw_candidates/three_rows/v03/throw.png)。
- [01 步行与奔跑](../gen/mannequin/export_batches/batch_01_walk_run/index.html) 共 36 帧，每动作 6×1，General Image 3 使用 2K、HIGH。
- [06 近战](../gen/mannequin/export_batches/batch_06_attack_melee/index.html) 共 80 帧，另见 [大剑 V3 对照](../gen/mannequin/export_batches/batch_06_attack_melee/greatsword_v3/compare.gif)。
- [07 远程与特殊攻击](../gen/mannequin/export_batches/batch_07_attack_ranged_spec/index.html) 共 80 帧。下文用 `B07` 表示 `gen/mannequin/export_batches/batch_07_attack_ranged_spec`。
- 第 06、07 批均用 LibTV CLI 的 General Image 3，`ratio=auto`、`resolution=1K`、`thinking=MINIMAL`、PNG。每个动作独立一次请求，按 8 列 × 2 行排 16 帧，武器与特效后挂。参考图为本地待机和步行素材拼成的 [八方向图](../gen/mannequin/export_batches/batch_07_attack_ranged_spec/ref_8dir.png)，缺少的反向视角用镜像补齐。
- 工坊 `new-action --repeat 3` 生成三张候选图，`--rows 3` 在一张图内排三行候选。这里的 Gemini 拆层只对已确定的一套动作进行，**8×2 的两行分别是同一动作第 1–8 和 9–16 帧**。

## 3. 网页版 Gemini 实际调用

按 [outfit-atlas-transfer](../.agents/skills/outfit-atlas-transfer/SKILL.md) 选择网页渠道，按 [cast-outfit-pipeline](../.agents/skills/cast-outfit-pipeline/SKILL.md) 约定拆分头发、脸和整套装备。使用 `ego-browser` 操作已登录的 [Gemini 网页](https://gemini.google.com/app)，没有调用 Gemini API。

1. 先执行 `ego-browser skill`。用 `ego-browser nodejs` 创建一个任务空间，使用自带的 `p1`，再用 `task.newPage()` 增开两页。后续轮次用同名 `useTaskSpace`，每次先读 `page.snapshot()`，不要复用过期的元素编号。
2. 第一轮三个标签页分别处理射箭、施法、战锤。完成并保存后，在第二、第三页点 **New chat**，分别处理盾推和投掷。五次独立会话，不把上一动作作为下一动作的上下文。
3. 每页点 **Upload & tools → Create image**，确认已进入 **Images** 模式。上传 `B07/<动作ID>.png`，原图是 **1673×608 RGBA**。不要上传合并图、素体引导图、GIF 或缩略图。通过 `page.setInputFiles('input[accept="image/*"]', [绝对路径])` 附加单张图片，在输入框粘贴下列提示词。实际选择器以当前页面为准。
4. 确认附件、动作 ID 和发送按钮，发送一次。等待该会话图片生成结束并加载完成。遇到 `1060` 地区限制时先检查当前网络可用性。本轮用户切换网络后恢复。普通聊天要求直接返回三层 ZIP 没有成功，成功渠道是图片编辑模式。
5. 优先通过图片菜单 **More options → Download** 获取透明原图。下载超时先回原会话取结果，不重复生成。本次五张单图使用页面中已解码的生成图像，读取 `img[alt*="AI generated"]` 的 `naturalWidth/naturalHeight`，按自然尺寸在 canvas 上 `drawImage` 后用 `toDataURL("image/png")` 导出。每张均为 1673×608、有真实 Alpha。它们是网页图像导出件，未确认与服务端下载原文件逐字节相同。不要用截图、白底或假棋盘图替代。
6. 保存到 `B07/single_parts/<动作ID>/gemini.png`，同时记录会话 URL 至 `session.txt`。本轮已关闭任务空间，原会话链接见下表，需相应账户权限。

### 实际提示词

将 `<动作ID>` 替换为表内英文 ID。每次只提交一张对应动作的完整角色原图。

```text
请直接编辑这一张游戏像素动作图集（<动作ID>），提取装备层，原位隐藏金发、脸与五官，背景用真实透明Alpha。必须保持原图宽高比和8列×2行的16个完整独立动作帧。原位保留银色铠甲、蓝色披风围巾和领口、腰带、靴子及全部手套和护臂，遮挡脸或举过头顶的手臂也完整保留。逐格精确保持原始手势、尺寸、像素轮廓和位置，重复站姿也要保留。不得加任何装备、武器、发丝、肤色、人物脸、阴影、棋盘格、网格或文字。输出透明背景 PNG。
```

| 动作 | Gemini 会话 | 独立拆层对照 |
|---|---|---|
| 弓箭 | [bow_shoot](https://gemini.google.com/app/52693d9cad9879a2) | [GIF](../gen/mannequin/export_batches/batch_07_attack_ranged_spec/single_parts/bow_shoot/compare.gif) |
| 法杖 | [staff_cast](https://gemini.google.com/app/b2917315432e7abf) | [GIF](../gen/mannequin/export_batches/batch_07_attack_ranged_spec/single_parts/staff_cast/compare.gif) |
| 战锤 | [hammer_slam](https://gemini.google.com/app/7390746a9a6fa5b5) | [GIF](../gen/mannequin/export_batches/batch_07_attack_ranged_spec/single_parts/hammer_slam/compare.gif) |
| 盾推 | [shield_bash](https://gemini.google.com/app/6cb6f764ab491e78) | [GIF](../gen/mannequin/export_batches/batch_07_attack_ranged_spec/single_parts/shield_bash/compare.gif) |
| 投掷 | [throw](https://gemini.google.com/app/13c9298701334072) | [GIF](../gen/mannequin/export_batches/batch_07_attack_ranged_spec/single_parts/throw/compare.gif) |

## 4. 本地校正与验收

Gemini 只提取装备层，可能产生细微重绘。为保留原图像素，`single_parts/split.py` 逐动作读取上级目录的原始 PNG 和对应的 `gemini.png`。按透明度投影识别两行、每行八帧，通过暖色连通区定位金发，用肤色与五官位置分离脸，用 Gemini 装备轮廓保护遮脸的手套和护臂。输出的三个图层均取自角色原图像素。法杖侧脸和战锤第 7 帧有针对性处理，换素材后需要复核。

工作目录已经包含输出，以下命令用于有意重跑，执行前保留手工修订。

```bash
cd "gen/mannequin/export_batches/batch_07_attack_ranged_spec/single_parts"
for action in bow_shoot staff_cast hammer_slam shield_bash throw; do
  uv run --with pillow --with numpy --with scipy python "split.py" "$action" || exit 1
done
uv run --with pillow python "preview.py"
uv run --with pillow python "inspect_layers.py"
```

- [独立拆分包](../gen/mannequin/export_batches/batch_07_attack_ranged_spec/single_parts/best_friend_single_parts.zip) 按动作分目录。对照 GIF 从左到右依次是 `original.png`、`hair.png`、`face.png`、`outfit.png`、`gemini.png`。帧裁切坐标在 `frames.json`。脚本位于本机工作目录，未打入素材包。
- 五组共 80 帧通过检查。三个校正图层可见像素无重叠，合成后还原原图，比较时忽略全透明像素隐藏的 RGB。仍需目检拉弓手、施法侧脸、战锤过顶、盾推和投掷的遮挡边缘。可逆性本身无法证明部件归属完全正确。

## 5. 正式资源与下一步

- **当前已写入**的是第 07 批较早的 4096×1280 整表拆层版本，每格 256×256。首次 Gemini 整表输出为 1740×544，轮廓有偏差，正式资源采用本地校正层。[正式预览](../gen/mannequin/export_batches/batch_07_attack_ranged_spec/publish/check.png) 上半为原装，下半为剑士。[替换前备份](../gen/mannequin/export_batches/batch_07_attack_ranged_spec/publish/backup/)。
- 正式插件路径为 `game-archive/game_data/plugins/.projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/outfit-preview/batch_07_attack_ranged_spec/`。共享基准角色位于插件批次根目录。保留共用的 `head.png` 和 `torso.png`，校正服装、脸、头发和 `layers.json` 中的偏移与领口接点。`cast.cjs` 保护 `best_friend`，不要直接对共享基准执行安装。
- 游戏读取同项目 `content/characters/outfits/` 下的 `best_friend_{head,outfit,front}.webp`、`job_swordsman_{outfit,front}.webp`，以及 [outfit_frames.json](../game/data/outfit_frames.json) 和项目 `content/media_manifest.json`。本轮替换零基索引 204–283，其他帧像素未变。已通过 29 项遮罩预设测试，未完成 Godot 实机画面验收。
- **单动作新版未发布。** 如需发布，在各动作独立拆分验收后，按原图的同一套裁切、缩放和脚底定位参数同步处理三层，再按动作顺序组装插件图集。不要分别按图层外框居中。重新计算领口、检查手臂遮罩和借头帧，更新剑士共用动作、游戏图集及清单。旧 `publish/apply.py` 绑定上次的暂存区和备份，不要直接重跑。
- 游戏当前每格为 64×64，角色可见高度约 39px。逐动作拆分可避免整批输入导致的细节损失，游戏端仍保留原有缩小步骤。对清晰度有疑问时先看 [同帧尺寸对比](../gen/mannequin/export_batches/batch_07_attack_ranged_spec/publish/scale_compare.png)。

相关记录见 [八方向角色迁移](2026-12-19-8dir-turnaround-sprite-transfer.md) 和 [01–07 批次映射](2026-12-17-mannequin-export-batches-01-07.md)。
