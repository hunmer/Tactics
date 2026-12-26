---
name: scene-animate
description: 将静态场景图做成无缝循环 MP4、GIF 和交互 WebGL2 网页。可用 pixelcore 重绘像素场景，或用 LibTV 拆透明层保留原画风。
---

# 场景循环

用户明确模式时直接采用，未明确时先判断或询问。需要 Node 22+、FFmpeg、Chrome / Chromium（可设 CHROME）。

- 转像素风格按 [pixelcore 流程](references/mode-pixel.md)。重叠树冠等前景逐个创建独立 sprite，避免 liftArt 裁切重叠时出现竖缝。
- 保留 HD-2D、厚涂或插画风格按[分层流程](references/mode-cutout.md)。从根目录执行，第一步会上传原图并调用已登录的 LibTV。

```powershell
$S = '.agents/skills/scene-animate/scripts'
$O = 'tmp/scene_anim'
node "$S/extract-layers.mjs" --input scene.webp --out $O --name 秋日红枫林 `
  --mid-desc '清晰前排枫树至树根' --fore-desc '底部暗调虚化草叶' --particle-desc '九种秋枫叶'
```

检查 assets/bg_clean.png 是否残留前景，必要时用 `--clean-bg-only` 配 `--clean-bg-prompt`。对照 out/composite_check.png 校正贴地锚点 mid.rootY 与垂直位移 mid.yShift。按 [配置示例](templates/scene-config.example.json) 写工作目录下的 scene-config.json。

```powershell
node "$S/build-cutout-scene.mjs" --dir $O
node "$S/capture-cutout.mjs" --dir $O --seconds 6
```

录制器逐字节对比头尾，失败先修周期。检查 out 中的静帧、关键帧表、接地、裁边和粒子。交付实际生成的 MP4、GIF、单文件 HTML、预览与所用画布链接，报告循环检查、GPU 后端和残余瑕疵。
