---
name: anime-cutscene-pipeline
description: >-
  制作日漫游戏过场动画、片头 OP，或续做、拆分、替换 Flow Spaces 视频分镜中的片段。
  支持参考图生成 MJ 首尾帧、通过 API 导入素材与绑定时间线、JSON 交接、Kling 图生视频和成片合成。
---

# 日漫过场动画首尾帧制作流水线（anime-cutscene-pipeline）

## 先确定交付范围

- **续做或修改现有分镜**：先按 [Flow Spaces API 工作流](references/flow-spaces.md) 读取项目与相邻片段，再按阶段 1–3 补缺失的关键帧，通过 API 导入、编辑、回读。保留用户已改过的字幕、素材与生成参数，除非本次修改涉及这些字段。
- **新项目或离线交接**：从阶段 1 开始，按「分镜交接」生成 JSON。已有项目不要为改一段重新导入整板。
- **生成视频**：按用户指定范围使用分镜应用或阶段 4 的 libtv，选一个入口。只要求改分镜、制作或绑定首尾帧时，到回读验收为止。需要合成时再用阶段 5。
- 交付时说明改动的片段、首尾帧路径、实际时长，以及视频是否已生成。区分参考图、时间线当前画面与新视频。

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
2. 将原脚本拆分为 **N 组首尾帧 Clip**（通常每段 6–8 秒，相邻片段可共用一帧）：
   - 每组明确：**对应原镜头、时长（按所选入口和模型支持值）、出场角色（决定挂载哪几张三视图）、日文对白/旁白、首帧画面、尾帧画面**。
   - **重要**：提前标注每组属于「同场景连贯运镜」还是「不同机位/场景硬切」，用于阶段 5 编写多镜头硬切提示词。
3. 续做时检查上一段实际尾帧与下一段首帧。动作连续就复用同一素材 ID。多个动作需要独立控制时可拆为 A→B、B→C，明确中间帧 B 的物体数量、方位和动作状态。共享帧改图时只替换目标引用，别覆盖其他镜头用的原图。同步维护对应剧本的时间轴、动作、台词和关键帧提示词。
4. **日文台词字数控制**：
   - 6 秒片段：日文台词控制在 **15–25 个假名/汉字**以内；
   - 7–8 秒片段：控制在 **25–38 个假名/汉字**以内，留出 0.8–1 秒余韵，避免最后一个音节卡边截断。

---

## 三、阶段 2：Midjourney 锁风格 + 角色三视图生成首尾帧

先运行 `ego-browser skill`，按当前指南在同一任务空间操作 MJ。需要用户登录或验证时按指南交接。用户指定 MJ 时以 MJ 产出为准，不用其他工具生成的替代图交付。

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

### 3.3 用参考图生成关键帧

1. 切换角色或场景时检查并清除无关附件和旧参数。按需把用户原图、已选关键帧或角色三视图放进 Attachments 的图像提示区。核对挂载结果，风格参考另用 `--sref`。
2. 先写本镜要改变的动作与状态，再写应保留的构图、人物朝向、服饰和场景。例如从石化后的全景推回上一瞬，保留高座和人群，明确神官有正常肤色、惊讶伸手、周围人仍在呼吸。排除石化、裂纹和碎石。
3. 使用 3.1 的风格与参数，显式指定 `--niji 8 --ar 16:9`，提交后按任务 ID 区分不同批次。遇到超时先查看生成记录，避免重复提交。

---

## 四、阶段 3：视觉选图与导出

1. 等候选图完成，按任务 ID 和变体序号对照查看四张图。检查手指、表情、物体数量、左右方向、衣物遮挡、文字和与相邻镜头的连续性。需要细看时检查原图。没有合格图就针对问题调整提示词。
2. 在 MJ 打开选中的变体，点击 `Download image` 前先监听下载事件，用 `download.saveAs()` 保存原图到绝对路径。缩略图只用于预览，不拼接 CDN 地址或放大缩略图交付。检查文件可读和实际尺寸，按浏览器指南结束任务。
3. 既有项目改图使用独立版本文件名，保留原件。离线打包时按下节脚本的固定文件名整理选图。在线编辑按 [API 工作流](references/flow-spaces.md) 导入并绑定。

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

> 连续运镜写清镜头路径、视线和动作落点。切换到另一人物的反应镜头时，标明硬切秒点和切前、切后状态，避免两人变形融合。例如 0–3.5 秒族长携卷随旋风消失，留半秒空景，3.5 秒硬切到坐在高座上伸手的神官，至 8 秒仍未石化。无对白时明确写无对白并清空旧台词字幕。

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
