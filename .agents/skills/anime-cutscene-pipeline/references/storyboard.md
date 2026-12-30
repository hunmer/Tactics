# 首尾帧项目资料

## 角色三视图参考库（Midjourney `Attachments`）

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

## 分镜交接：转成 JSON 并导入视频分镜 Miniapp

首尾帧选定、视频提示词写好后即可交接。只需交付 JSON 时，完成转换和校验即可。要求导入时再打开目标应用。导入本身不触发生成，已在 Miniapp 提交的镜头无需再运行LibTV 任务。

### 整理输入

1. 按剧本播放顺序把镜头归并成生成片段。每个片段分配唯一 ID，保留原编号和分支，例如 `C01`、`CA1`、`E1_C01`。同一条视频提示词内的硬切仍属于一个片段。
2. 提示词总档和 `cvXX_keyframes/` 放在同一目录。总档开头用独立行写 `[STYLE_PREFIX]`、`[PARAMS_LOCK]`，各自下一行写具体内容。按下例记录每段，三行提示词分别放进一对反引号。按下方示例标记日语对白。未标镜头时间且没有原片的片段要明确写时长。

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

在 Tactics 仓库根目录执行 [转换脚本](../scripts/storyboard.mjs)。需要 Node.js 22、`cwebp`，有原片时还需要 `ffprobe`。以下示例沿用《余烬与四卷》的目录。末尾可只传一个编号，重新生成时用 `--out` 指向新目录，避免覆盖原文件。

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
