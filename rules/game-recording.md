# 游戏展示改动后的实录

## 何时询问

- 本次任务改变玩家看得到的效果（角色动作、技能特效、战斗演出、地图、镜头、剧情、UI 或交互反馈）时，完成相关代码测试和验收后，在交付时主动问一次。例如「要看这次信使跑入营地的游戏实录吗？可以选原镜头或近景跟拍。」
- 用户已要求录制或展示视频时直接录，已拒绝时跳过。未答复时先交付改动和验收结果，等用户选择后再录。纯逻辑、工具、文档或无可见变化的重构无需询问。
- 展示视频不替代契约测试。按根 AGENTS.md 和 godot-debug skill 选择验证层级。以下命令用于独立脚本实录，编辑器运行态调试仍走 MCP。

## 录制与交付

- Windows 默认使用 `--window hidden`，在独立的 Windows 桌面渲染，不切换当前桌面。通用场景、战斗和剧场录制均适用。仅在用户要求显示录制窗口时加 `--window visible`。隐藏模式失败时报告原因，不自动改用可见窗口。其他平台默认可见，暂不支持隐藏模式。
- 隐藏模式仍使用 GPU 渲染，不能用 `--headless` 代替。Windows 指定 `_console.exe` 时会使用同目录配套的 Godot 图形程序。

从仓库根目录执行。需要已导入资源的 Godot 4.7 工程、可用图形环境、Python 3.8+、带 libx264 的 FFmpeg。可用 --godot 指定可执行文件或设置 GODOT_BIN。使用新的输出文件名，.tmp/ 下的媒体不提交。

~~~powershell
# 自行播放的场景，按时长录制
python tools/record_game.py .tmp/campaign.mp4 --scene res://scenes/Campaign.tscn --seconds 5

# 沉浸式战斗，战场切入、火球术命中、受击和经验结算
python tools/record_game.py .tmp/fireball.mp4 --driver res://tools/record_battle.gd --arg fireball

# 灰石关驿站，按剧场结束信号自动收尾
python tools/record_cutscene.py .tmp/inn.mp4

# 松溪行营，近景跟拍移动演员
python tools/record_cutscene.py .tmp/muster.mp4 --map-id 39bc1e21-5e2b-48a1-b1db-ee66c86b96a7 --cutscene pinebrook_muster --close-up
~~~

- 默认保留原镜头、原速，1280×800、30 FPS、无声。--fps 可选 24、30、60。场景地图剧场最长 120 秒，自动推进台词。--close-up 仅改内存副本，放大并用移动演员跟拍替换原 follow 指令。验证镜头改动时用原镜头。
- 工具从 Godot 主视口逐帧采集，检查结束标记、帧数并用 FFmpeg 完整解码后才交付。检查退出码，抽看关键动作前、中、后的画面，确认新效果在镜头内、素材正常、没有调试遮挡。可用下面的命令抽帧，按实际时间改秒数。

~~~powershell
ffmpeg -v error -n -ss 2 -i .tmp/muster.mp4 -frames:v 1 .tmp/muster-2s.png
~~~

- 回复中内嵌本地 MP4 并给出链接，标明关键时间点、时长、无声及镜头或速度调整。失败时说明原因和未覆盖项，截图或合成预览须标明来源。

## 沉浸式战斗

record_battle.gd 使用 Battle.tscn 和 building_demo 测试战场，临时配置主角的魔法武器、技能和属性，固定两格距离，自动确认战斗目标。通过 _resolve_skill 执行单次技能，检查沉浸舞台命中、特效自然播完、HP 和 MP 下降，再交给通用工具编码。日志中的命中帧除以帧率可定位命中时间。

默认技能为 fireball。替换 --arg 时仅适用于有特效、消耗 MP、能对两格外单个敌人造成伤害的技能。选格范围技、治疗、菜单操作或整回合托管需另配驱动和断言。

## 需要操作才能展示的场景

优先复用现有流程接口和测试夹具。--scene 只加载场景，不能自动触发技能等操作。需要时在 game/tools/ 下编写最小演示驱动，参考 record_cutscene.gd。通过函数触发具体流程，避免操作用户存档。驱动示例骨架如下。

~~~gdscript
extends "res://tools/record_game.gd"

func _record(args: PackedStringArray) -> void:
	if args.is_empty() or change_scene_to_file(args[0]) != OK:
		quit(1)
		return
	await scene_changed
	# 在这里通过场景 API 触发演示，按需等待准备完成。
	for i in range(fps * 5):
		if not await capture_frame():
			return
	# 在这里断言目标状态。失败或超时调用 quit(1) 并返回。
	finish_recording()
~~~

将示例保存为 game/tools/record_demo.gd 后可运行以下命令。每个 --arg 依次传给 _record。采集循环要有上限，只有成功时调用 finish_recording()。

~~~powershell
python tools/record_game.py .tmp/demo.mp4 --driver res://tools/record_demo.gd --arg res://scenes/Campaign.tscn
~~~
