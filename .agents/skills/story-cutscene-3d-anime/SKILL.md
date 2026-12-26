---
name: story-cutscene-3d-anime
description: 从 story/videos 剧本制作 16∶9 多镜头 JRPG 过场、OP 或 CG。用 LibTV Seedream 5.5 出 3D 动漫分镜，HappyWan 转动画与日语配音，FFmpeg 拼接验收。
---

# 3D 动漫过场

读 `story/videos/cv*.md`，按连续四镜头分幕，每幕建议 15–35 秒。翻译为自然的戏剧日语，保持统一旁白音色。用 [内置档案路径](../../../game-archive/game-paths.mjs) 查 `content/characters/turnarounds/<角色>.webp` 和 `content/audio/voice/char_<角色>/sample.ogg`。先用 [语音校验](../battle-voice-ja/SKILL.md) 核对角色，按实际文件确认可用素材，别用旧角色别名推断身份。

```powershell
$seconds = ffprobe -v error -show_entries format=duration -of csv=p=0 $voice
if ($LASTEXITCODE -or [double]$seconds -lt 2 -or [double]$seconds -gt 45) { throw '改选 2–45 秒的干净参考音' }
```

按 libtv-cli 指引检查账号和项目。仅上传本幕需要且获准的素材。创建独立分组，显式传 `-g`，避免 group use 改项目绑定。节点带 cvXX_ 前缀，记录每个 nodeKey，用 `{{Node <key>}}` 对应引用。上传失败只重试缺项。

## 分镜和动画

1. 每幕一张 2×2 分镜。等大 16∶9 画面，细暗分界，无字无 UI。用日式动画面容、立体发束、皮肤散射、金属铠甲、布料、体积光与电影景深约束三维观感，避免二维墨线。按左上、右上、左下、右下写镜号、构图与对应人设。Seedream 5.5 图生图可附最多 10 张参考。
2. 下载分镜并目检全部角色、光线和机位后再生成视频。第一份参考固定为分镜，后接本幕人设、日语声线。按秒写每个镜头的运动、配音和声源节点，逐段强调全屏展示单格，禁止画面出现四宫格边框、字幕或标签。预览用 480P，母版按要求用 720P 或 1080P。每幕时长 2–45 秒。

```powershell
libtv node create cvXX_sb_part1 -t image -g $group -s 'model=Seedream 5.5' -s modeType=image2image `
  -s ratio=16:9 -s quality=2K -s background=opaque --left $hero --prompt $shots --run
# 分镜检查通过后
libtv node create cvXX_hw_part1 -t video -g $group -s model=HappyWan -s modeType=mixed2video `
  -s ratio=16:9 -s resolution=480P -s duration=29 -s enableSound=on `
  --left $storyboard --left $hero --left $narrator --prompt $motion --run
```

## 拼接

从仓库根按幕顺序传节点，需 FFmpeg 与 ffprobe。新建独立输出目录，避免覆盖已验收文件。

```powershell
python3 .agents/skills/story-cutscene-3d-anime/scripts/stitch_and_verify.py --group $group `
  --nodes $part1 $part2 --out-dir story/videos/out/cvXX_480p --output cvXX_480p.mp4
```

[拼接脚本](scripts/stitch_and_verify.py) 核对视频、立体声音轨和拼接总时长。另看 contact_sheet.jpg 和转场，检查分镜均已全屏、人物一致、声画同步。
