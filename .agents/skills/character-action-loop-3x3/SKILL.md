---
name: character-action-loop-3x3
description: 用 LibTV 将单张像素角色图制成 SRPG 九宫格循环视频。支持斜视、纯侧视及待机、奔跑、攻击、技能、受击、防御、倒地、虚弱和胜利动作。
---

# 九宫格动作循环

LibTV 登录并绑定项目后，从仓库根运行 [generate.sh](scripts/generate.sh)。参数见脚本头。已有视图用 `--skip-view view.png`，只重切用 [postprocess.py](scripts/postprocess.py)。

```bash
bash .agents/skills/character-action-loop-3x3/scripts/generate.sh --image hero.png --name thief --char 盗贼 --weapon 匕首
```

检查 `.tmp/action_loop/thief/timeline.png` 中各格独立行动、停留原格并回到起势。首尾差低于约 4 仅作参考，循环交付 seamless.mp4。调试网格的辅助线不能上传。改动作编辑 [视频模板](templates/video_prompt.txt)，强调原地，倒地后也要原地起身。

Wan 3.0 的首尾帧模式曾失败，Kling Flash 曾九格同步。默认用混合参考并预留 5 秒完成倒地起身。按用户偏好排除 Seedance。[实测对照](references/results.md)
