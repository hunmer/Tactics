---
name: anime-cutscene-pipeline
description: >-
  暗黑奇幻日漫过场动画（Anime Cutscene / OP）端到端制作流水线。基于剧本 Markdown 与美术规范，
  通过 ego-browser 操作 Midjourney（niji 8 + 固定风格提示词 + --sref + 角色三视图 Attachments）
  批量生成 16:9 首尾关键帧，质检选优后通过 libtv CLI 调用 Kling 4.5 Preview 首尾帧模式（480P 样片
  → 可一键转 1080P 正片，无 BGM、日文对白、多镜头硬切分镜提示词）批量生成片段，并用 ffmpeg 自动合成完整预览成片。
  支持把分镜提示词、首尾帧和已生成视频的本地路径写入 JSON，导入 Flow Spaces 视频分镜 Miniapp。
  适用于游戏过场动画、片头 OP、多镜头首尾帧图生视频制作和分镜项目交接。
---

# 日漫过场动画首尾帧制作流水线（anime-cutscene-pipeline）

本 Skill 沉淀自《余烬与四卷》`CV00`–`CV03` 实战制作流程，完整覆盖「**剧本拆镜 → MJ 锁风格与三视图出首尾帧 → 选优导出 → Kling 4.5 首尾帧批跑 → ffmpeg 合成**」全链路。

---

## 一、前置依赖与目录约定

- **浏览器自动化**：`ego-browser`（已登录 Midjourney `https://www.midjourney.com/imagine`）
- **视频生成 CLI**：`libtv`（已登录，支持 `Kling 4.5 Preview`）
- **图像处理与合成**：`python3`（含 `Pillow`）、`ffmpeg` / `ffprobe`
- **推荐输出目录**（以单支视频 `cvXX` 为例）：
  - `outputs/cvXX_keyframes/`：`C01_01_start.png`、`C01_02_end.png` … `manifest.json`
  - `outputs/cvXX_videos/`：`C01_kling45_480p.mp4` … `CVXX_full_480p_preview.mp4`、`project_uuid.txt`

---

## 二、阶段 1：读取剧本与规划首尾帧分镜表

1. 阅读目标视频剧本（如 `story/videos/cvXX_*.md`）与美术规范（`story/13_art_style.md`、`story/videos/README.md`）。
2. 将原脚本拆分为 **N 组首尾帧 Clip**（每段 **6–8 秒**，共 `2N` 张关键帧）：
   - 每组明确：**对应原镜头、时长（整数秒，3–45s）、出场角色（决定挂载哪几张三视图）、日文对白/旁白、首帧画面、尾帧画面**。
   - **重要**：提前标注每组属于「同场景连贯运镜」还是「不同机位/场景硬切」，用于阶段 5 编写多镜头硬切提示词。
3. **日文台词字数控制**：
   - 6 秒片段：日文台词控制在 **15–25 个假名/汉字**以内；
   - 7–8 秒片段：控制在 **25–38 个假名/汉字**以内，留出 0.8–1 秒余韵，避免最后一个音节卡边截断。

---

## 三、阶段 2：Midjourney 锁风格 + 角色三视图生成首尾帧

### 3.1 锁定风格提示词（方向 B · 剧场版清晰赛璐璐）

所有镜头统一使用 **`niji 8`** 模型、`16:9` 画幅、固定前缀与 `--sref` 风格参考母版：

```text
[STYLE_PREFIX]
High-budget Japanese dark fantasy anime movie cutscene still, Fire Emblem Three Houses and ufotable theatrical 2D cel-shading, crisp fine dark-slate lineart, clean flat cel colors with sharp 2-tone shadows and dramatic silver rim lighting, desaturated grim medieval palette, clear atmospheric depth.

[PARAMS_LOCK]
--ar 16:9 --sref https://cdn.midjourney.com/153343d8-9af7-4cd0-b842-ccb6dfbed87c/0_2.png --sw 150 --no photorealistic, 3D CGI, oil painting, chibi, moe, neon rainbow, text, watermark, gore, blood
```

> 若制作全新项目，先用最具代表性的 1 场戏不挂 `--sref` 试出 1–2 个风格方向给用户确认，选定最佳单图后取其 CDN URL 作为全片 `--sref`。

### 3.2 角色三视图参考库（Midjourney `Attachments`）

在 Midjourney `Create` 页面的 `Attachments` 面板中可预先上传角色三视图（Turnaround Sheet）。本项目已上传的 9 张三视图哈希前缀映射如下：

| 角色 | 标识键 | MJ 上传图片哈希前缀 |
|---|---|---|
| 帝国君主 | `emperor` | `2342762fe30d2962b5f895bc74c336c8347d918c15790634a48f12c23d855283` |
| 神权国圣座 | `hierarch` | `57c867c76f2e8eb0b63411a89e509a8109e64e0bcab700497a3947d922631692` |
| 主角 | `hero` | `eb2785cf95f13eafe359eca28410586f61ca1494dd4169ab82bf125bb7b9c257` |
| 精灵同伴 | `elf` | `ec867bcbd1d35de8aab1cced9ac2ef344c2d2bcb78925e6ff50bde4fbc9ca5c5` |
| 天马斥候 | `pegasus` | `41eb2543349818a28278097e54f933841bfe9a234d286e56d4bb30bb08a68f1e` |
| 烬民狂战士 | `berserker` | `27f47e813b36c77532b245af23653773751c5001c63efd4d3bbe7d2b614f596f` |
| 老将盾卫 | `veteran` | `4ce50f3d23514962c7e14418897958968a3b48c760257cc87a05bdb208051ba0` |
| 骑士团副官 | `officer` | `a661b2ba73c48b87b3c52a20e170fc187899472b86f6394c2e108864d4cbea01` |
| 主角挚友 | `friend` | `cf5fadb0d7c758235892c411b9842c77a49394bba6a0153cf502d78defcf3931` |

### 3.3 严防串戏与比例跑偏（必守铁律）

1. **每次切换出场角色组合前，必须点击 `Clear parameters`**：
   - 只点 Attachments 图标不会自动清空上一镜的附件；若残留上一镜男性/老人三视图，下一镜女性角色会被混成男相，纯场景图会莫名多出站桩人物。
2. **清空后必须重新切回 `niji 8`**（`Settings` → `Version` → `niji 8`）。
3. **挂载三视图后，Prompt 末尾必须显式写 `--ar 16:9` 与 `--sref ...`**：
   - Midjourney 挂载三视图附件时会默认继承附件比例（如 `7:3`），不写 `--ar 16:9` 会导致画幅不统一。
4. **单批建议 6–10 个 Job**：通过 `ego-browser nodejs` 串行提交并轮询 4 图加载完毕后下载 `_640_N.webp` 到临时目录。

---

## 四、阶段 3：人工/视觉质检与选优导出

1. 用 Python `Pillow` 将每个 Job 的 4 张变体拼成多行 4 列拼图（`review_*.png`），用视觉读图工具逐镜检查：
   - 剔除带乱码字幕/文字的变体；
   - 检查角色性别、服装、武器与三视图一致性；
   - 检查首帧与尾帧的构图衔接度与画面安全度（避免血腥、过密箭雨正对镜头、女性近景骑乘等易触发视频平台误审的构图）。
2. 将选中的最佳变体转为无损 PNG（约 `1141×640`，满足 Kling ≥ 300px 要求）保存为：
   - `outputs/cvXX_keyframes/C01_01_start.png`
   - `outputs/cvXX_keyframes/C01_02_end.png`

---

## 分镜交接：转成 JSON 并导入视频分镜 Miniapp

首尾帧选定、视频提示词写好后即可交接。只需交付 JSON 时，完成转换和校验即可。要求导入时再打开目标应用。导入本身不触发生成，已在 Miniapp 提交的镜头无需再运行下方 CLI 批次。

### 整理输入

1. 按剧本播放顺序把镜头归并成生成片段。每个片段分配唯一 ID，保留原编号和分支，例如 `C01`、`CA1`、`E1_C01`。同一条视频提示词内的硬切仍属于一个片段。
2. 提示词总档和 `cvXX_keyframes/` 放在同一目录。总档开头用独立行写 `[STYLE_PREFIX]`、`[PARAMS_LOCK]`，各自下一行写具体内容。按下例记录每段，三行提示词分别放进一对反引号。使用 5.3 节的格式标记日语对白。未标镜头时间且没有原片的片段要明确写时长。

```markdown
## CV10 · 风雪渡口（1 组 / 2 帧）

### C01
- 时长：7 秒
- **MJ 首帧（Start）**
  `A snow-covered wooden pier at dusk.`
- **MJ 尾帧（End）**
  `A lone lantern swinging above the frozen river.`
- **Kling 4.5 首尾帧视频提示词**
  `日式赛璐璐动画。【镜头1（0-3秒）】远景，雪落渡口。【硬切→镜头2（3-7秒）】特写，灯笼轻晃。无文字无字幕，无背景音乐。风声中传来日文男声「ここで待つ。」`
```

3. 每段只使用选定的 `<ID>_01_start.png` 和 `<ID>_02_end.png`。将已生成的分段视频放在同级 `cvXX_videos/<ID>_kling45_480p.mp4`。严格按片段 ID 匹配，跳过整片预览、额外试拍和其他版本。脚本核对显式时长、最后一个镜头结束秒数和样片视频流时长，容许不超过 0.1 秒的编码偏差。时长冲突、缺失或超出现有模型表单支持的 5–10 整数秒时，核对原分镜后再转换。

### 转换和检查

在 Tactics 仓库根目录执行 [转换脚本](scripts/storyboard.mjs)。需要 Node.js 22、`cwebp`，有原片时还需要 `ffprobe`。以下示例沿用《余烬与四卷》的目录。末尾可只传一个编号，重新生成时用 `--out` 指向新目录，避免覆盖原文件。

```bash
node ".agents/skills/anime-cutscene-pipeline/scripts/storyboard.mjs" \
  --prompts "../cv00_cv09_cutscenes/cv00_cv09_prompts.md" \
  --app "../flow-spaces-mini-apps/video_storyboard" \
  --out "../cv00_cv09_cutscenes/review" \
  CV00 CV01 CV02 CV03 CV04 CV05 CV06
```

- 省略 `--out` 时，`cvXX_storyboard.json` 写入总档所在目录。每份项目从 0 秒起顺排，`start` 累加前段 `duration`，工程与片段分辨率均为 `854x480`。首尾帧以 WebP 数据地址内嵌，视频保留原始 MP4 和音轨，不转码。
- `assets` 中每张图保留实际尺寸及完整图片提示词。每个匹配的 MP4 追加一条 `type: "video"`、`generated: true` 的素材，`url` 写文件绝对路径，`duration` 和 `resolution` 来自 ffprobe。片段 `sourceId` 指向视频 ID，缺视频时回退到首帧 ID。
- 片段画面与生成参考图分开保存。`videoPrompt.assetIds` 固定为首帧、尾帧，`videoPrompt.prompt` 原文保留。使用 `kling-v4-5`、`frames2video`、`16:9`、`480`、原声开启，时长为秒数字符串。首尾帧模式无需添加 Mixed 标记。
- `subtitle` 提取视频提示词内的「」台词，多句分行，无对白留空。核对引号中没有场景名或道具名。字幕轨开启，音乐轨关闭。原提示词若自带配乐要求，关闭音乐轨不会去掉模型生成的配乐。
- 脚本调用目标 Miniapp 的 `normalize`、`batchPlan` 和 `generation` 检查导入及生成参数，未上传素材。CV05 额外输出战前主段 `main` 和战后 `end_a`、`end_b`，CV09 额外输出 `e1` 到 `e4`。合集供检查，游戏分支分别导出，各自从 0 秒开始。

### 导入和恢复

1. 在能访问原片的电脑上打开 Flow Spaces 桌面端「视频分镜」（`video_storyboard` 1.15.3 或更新版本）。本地路径由宿主 `AgentSpaces.localFileUrl` 在读取时解析。不要把临时鉴权 URL 写进 JSON。移动文件或换机后，先更新视频路径或在新目录重新打包。点击项目标签旁的「＋」→「从 JSON 导入」→「选择文件」，选择生成的 JSON，点击「导入项目」。
2. 核对标题、底栏片段数和总时长。N 个片段、M 个匹配的 MP4 应有 2N 张图片及 M 个视频。筛选「视频」查看缩略图，点时间线首尾片段确认播放的是对应视频。选中片段，检查「片段信息」的参考素材顺序、日语字幕和视频生成参数。重开应用，通过「＋」→「打开历史项目」确认恢复。每次重新导入均分配独立 `boardId`，继续编辑时直接打开历史项目。
3. 已有视频可直接预览和导出。需要补齐时选「批量生成」→「仅生成视频」，默认仅勾选缺视频的片段。重做已有视频时手动勾选，核对范围后再入队。该步骤会调用 `video_generator` 工作流（`5130958f-a78e-4c36-8f03-1f2f733b87d7`），可能产生费用。项目标签「…」→「导出 JSON」可保存修改后的分镜，右上角「导出」用于生成成片。

---

## 五、阶段 4：Kling 4.5 Preview 首尾帧批量生成（`libtv`）

### 5.1 创建画布与抗抖动上传

`libtv upload` 偶发瞬时 `fetch failed` / `ECONNRESET`，**必须加 3–4 次重试封装**：

```bash
PROJ=$(libtv project create "CVXX · 视频标题 · 480p" | python3 -c "import sys,json; print(json.load(sys.stdin)['projectMeta']['uuid'])")
echo "$PROJ" > outputs/cvXX_videos/project_uuid.txt

upload_safe() {
  local file=$1 x=$2 y=$3 name=$4
  for i in 1 2 3 4; do
    if libtv upload -p "$PROJ" -f "$file" --x "$x" --y "$y" "$name" >/dev/null; then
      return 0
    fi
    sleep 2
  done
  return 1
}
```

### 5.2 Kling 4.5 首尾帧调用模板（先跑最低分辨率 480P 样片）

```bash
libtv node create -p "$PROJ" -t video \
  -s "model=Kling 4.5 Preview" \
  -s "modeType=frames2video" \
  -s "resolution=480p" \
  -s "duration=7" \
  --left C01_start --left C01_end \
  --prompt "<分镜提示词>" \
  -r C01_kling45_480p
```

- **并行提速**：每批并行跑 **3–5 条**（后台 `&` + `wait`），每批约 **2.5–3.5 分钟**全部出片。
- **单图模式注意**：若只传 1 张图，仍用 `modeType=frames2video`（`frames2video` 支持 1–2 张图且无需 `@` 引用）；`modeType=image2video` 会强制要求在提示词中写 `@节点名` 引用。

### 5.3 核心 Prompt 规范：多镜头硬切 + 无 BGM + 日文对白

> **黄金法则**：只要首帧与尾帧属于**不同机位、不同景别或不同场景**，必须在提示词中拆成**带时间戳的多镜头硬切描述**，否则模型会默认强行把两张图做「变形融合（morph）」！

**标准多镜头硬切模板**：
```text
日式暗黑奇幻剧场版2D赛璐璐动画，多镜头分镜硬切（不要画面变形融合）：
【镜头1（0-3秒）】<景别/运镜 + 首帧动作描述>。
【硬切→镜头2（3-7秒）】<景别/运镜 + 落到尾帧的动作描述>。
无文字无字幕。
音频要求：绝对不要任何背景音乐（no BGM, no music），仅保留<具体环境与动作音效>，以及<音色描述>的日文<男/女>声清晰说完：「<精炼日文台词>」
```

（若首尾帧为同一空间连续运动，如卷轴在木箱中展开、少女抬手拉起兜帽，则正常写单镜头连贯动作即可。）

### 5.4 安全审核误拦排查手册

若返回 `status=3` 且提示 `输入内容未通过安全审核`（积分 2 小时内自动退回）：
1. **先排文字**：避免中文高频误杀词（如 `骑乘`、`洞穿`、`死扛`、`血肉横飞`、`浴血`），可改用中性动作词或干净英文提示词。
2. **再排素材**：将首帧、尾帧拆成两条单图 `frames2video`（如 `4s + 3s`）并行测试，立刻定位哪张图触发了机审误判。
3. **重画替换**：在 Midjourney 用**远景/背影/剪影**构图重画被拦截的那一帧（例如近景女骑士骑马 → 远景背影天马编队掠过云海），再重新跑首尾帧即可一次通过。

---

## 六、阶段 5：无水印下载、合成预览与 1080P 转正片

### 6.1 无水印下载（带重试）

```bash
for clip in C01 C02 C03 C04 C05 C06 C07; do
  for i in 1 2 3; do
    libtv download -p "$PROJ" -n "${clip}_kling45_480p" --watermark false -o outputs/cvXX_videos && break
    sleep 2
  done
done
```

> 注意：`-o` 传**目录路径**（不要传带 `.mp4` 的文件名，否则 `libtv` 会把文件名建为同名目录）。

### 6.2 `ffmpeg` 合成完整预览视频

```bash
python3 - <<'PY'
import subprocess, os
clips = [f"outputs/cvXX_videos/C{i:02d}_kling45_480p.mp4" for i in range(1, 8)]
list_path = "outputs/cvXX_videos/concat_list.txt"
with open(list_path, "w") as f:
    for c in clips:
        f.write(f"file '{os.path.abspath(c)}'\n")
out = "outputs/cvXX_videos/CVXX_full_480p_preview.mp4"
subprocess.run([
    "ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", list_path,
    "-c:v", "libx264", "-crf", "20", "-pix_fmt", "yuv420p",
    "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2",
    out
], check=True)
PY
```

### 6.3 样片转 1080P 正片（审片通过后）

Kling 4.5 的 `480p` 样片支持在 **14 天内** 直接无损动作升级为 `1080p` 正片（通过 `libtv video` 样片转正片子命令或画布界面一键升级），无需重抽抽卡；全部 1080P 下载后再按同脚本拼接并混入游戏 BGM。
