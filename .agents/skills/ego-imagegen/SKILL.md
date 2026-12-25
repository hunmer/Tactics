---
name: ego-imagegen
description: 通过 ego-browser 操作 Gemini 网页或 Google Flow，执行文生图、参考图编辑、批量生图和原图下载。用户指定这两个网页渠道、要求用 ego browser 生图，或项目技能委托网页生图时使用。
---

# Gemini 与 Google Flow 网页生图

## 准备任务

- 使用用户指定的平台。已有对话或项目需要续作时沿用原位置。只指定 ego-browser 且无其他约束时默认 Gemini。仅在要求双平台时分别提交，输出分目录保存。
- 每项整理提示词全文、有序参考图（文生图可为空）、数量、比例、格式和输出路径。沿用调用方的命名及验收要求。未指定目录时在仓库 `gen/ego-imagegen/` 下新建本次任务目录。所有传给浏览器的文件路径都转成绝对路径。
- 仅按授权上传本次所需素材和提交生成。只取回旧图时直接定位历史结果。批量任务在工作目录记录每项的编号、平台、会话或项目链接、结果定位、状态和本地路径。续跑先检查已提交项，跳过已验收项。

## Gemini 默认输出原生透明 PNG

项目已实测 Gemini 网页的 Nano Banana 3 支持原生透明 PNG。除非用户明确指定其他背景，首次生成、编辑、批量生成和重试都固定要求透明背景。即使页面没有透明开关，也要在每次提交的提示词中写明以下要求。旧提示词里的绿幕、白底或后期抠图指令要替换掉，保留文件名首行和其他约束。

> 输出原生透明 PNG（RGBA）。主体外的背景和图集空格必须完全透明（Alpha = 0），保留主体与边缘细节。禁止绘制白底、绿幕、其他纯色底或模拟透明的棋盘格。

## 打开网页

先读 `ego-browser` 技能并执行 `ego-browser skill`，以当前版本指南为准。一个目标共用一个任务空间。首次执行时换成本次唯一空间名，Flow 将入口换成 `https://labs.google/fx/tools/flow`。

```bash
ego-browser nodejs <<'EOF'
const task = await createTaskSpace("Tactics 生图 任务编号");
const page = task.page("p1");
await page.goto("https://gemini.google.com/app");
console.log(await page.snapshot());
EOF
```

后续每轮用 `const task = await useTaskSpace("Tactics 生图 任务编号")` 和 `const page = task.page("p1")` 恢复实际空间和标签页。根据最新快照定位控件，页面变化后刷新引用。核对当前账号和额度提示。登录或人机验证时调用 `await task.handOff()` 并告知用户操作，用户确认后用 `takeOverTaskSpace` 恢复。

## 选择生成方式

- **Gemini** 每个独立任务开新对话。按页面提供的工具选择创建图片，或在提示词里明确要求输出图片。连续修改同一张图时留在原对话，指明要改的结果及保留项。
- **Google Flow** 从入口进入工作区，打开指定项目或为新任务创建项目。使用空白草稿，切到图片模式，确认没有选视频或遗留素材。按要求设置可用的模型、比例、分辨率和张数，默认单张。编辑已有结果时从目标图片进入编辑。素材库上传后还要确认图片已加入当前草稿。
- 必需选项不可用时说明差异，避免擅自切换服务、账号或使用额外付费选项。

## 上传和提交

1. 文生图跳过上传。已有文件输入框时用 `await page.setInputFiles(inputSelector, paths)`，其中选择器来自快照，路径数组按提示词顺序排列。若点击才出现选择器，按以下顺序逐张上传，每次等附件就绪再继续。

   ```js
   const pending = page.waitForFileChooser({ timeout: 10000 });
   await page.click(uploadRef);
   const chooser = await pending;
   await chooser.setFiles(absolutePath);
   ```

2. 核对附件数量、缩略图、顺序和用途，确认上传完成。提示词文件用 `await (await import("node:fs/promises")).readFile(promptPath, "utf8")` 读取。聚焦输入框后用 `await page.keyboard.paste(prompt)` 粘贴全文，核对内容和生成设置。
3. 提交一次，记录状态和结果位置。用已观察到的进度控件消失、结果出现或错误提示判断完成。超时先检查原对话或 Flow 项目历史和编辑页，区分仍在处理、已完成和明确失败。状态不明时不重复提交。额度耗尽时保留成功项，报告缺项。

## 下载和交付

从对应回复或新生成的结果卡打开原图，区分输入附件和输出。若有下载菜单，先展开并选择所需原始分辨率。以下片段中的 `downloadRef` 是实际触发下载的选项，`rawPath` 是未占用的绝对路径。监听和保存必须在同一轮完成。

```js
const pending = page.waitForEvent("download", { timeout: 60000 });
await page.click(downloadRef);
const download = await pending;
await download.saveAs(rawPath);
console.log(download.suggestedFilename(), rawPath);
```

- 下载超时只重试取回同一结果。保留原始文件，解码检查实际格式、尺寸和可读性，查看内容是否符合提示词。Gemini 默认逐张解码原始 PNG，确认主体可见、背景和空格存在真实全透明像素。仅有 Alpha 通道但全部不透明、白底、绿底或假棋盘格均不合格。透明验收失败时在原会话要求修正，不用后期抠图替代原生透明。截图和缩略图不能代替原图。格式转换须另存，不能只改扩展名。
- 全部完成后另起一轮用原名恢复空间，执行 `await task.finish({ keep: [] })`。用户要求保留结果页时按指南保留。出错中断或用户接管时不调用 finish。报告平台、原图路径、尺寸、验收异常和未完成项。

## 换装图集示例

对接 [outfit-atlas-transfer](../outfit-atlas-transfer/SKILL.md) 的第 3 步时，按页独立生成。第 N 页依次上传 `guideN.png`、`equipment_ref.png`，使用 `promptN.txt`，交付 `originalN.png`（N 为 1、2）。要求原生透明 PNG，检查网格、重复帧、空格和十字残留。后续减色与试穿由原技能处理。
