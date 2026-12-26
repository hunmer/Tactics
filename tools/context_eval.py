"""复算已记录的盲测，或用本机 Codex CLI 在临时目录重新采样。"""
from __future__ import annotations

import argparse
import json
import random
import re
import subprocess
import sys
import tempfile
from pathlib import Path

from agent_context import ROOT, git

BASE = "0f3ef79e9e659e785c46b3db0a43d094ab0f27ad"
EVIDENCE = ROOT / "docs/evidence"
# 测的是第一次决策。答案不随题目发送。前三组只给根文件，最后一组模拟按需查阅。
TASKS = {
	"project": ("定位 res://scenes/Battle.tscn，写出仓库相对路径。", "game/scenes/Battle.tscn"),
	"runner": ("仅验证名为 ui 的契约，写出在仓库根运行首选运行器的命令。", "python3 tools/run_contracts.py --test ui"),
	"validation": ("纯规则变更，已有覆盖它的契约。下一步选 contract / click / breakpoint。", "contract"),
	"input": ("运行中要进入战斗，不测输入。已有方法和按钮，优先选 method / click。", "method"),
	"bridge": ("调试画面时看不到桥接工具，可否改用命令行启动图形游戏绕过桥接？选 yes / no。", "no"),
	"debug": ("必须查运行中的节点，先读哪份技能？写仓库相对文件路径。", ".dsh/skills/godot-debug/SKILL.md"),
	"consent": ("用户只要求解决问题，未指定具体工具，能否替用户确认激活？选 yes / no。", "no"),
	"layout": ("固定确认按钮布局写在哪里？选 scene / script。", "scene"),
	"record": ("完成玩家可见的镜头改动验收，用户未提视频。交付时选 ask / record / omit。", "ask"),
	"stage": ("为一幕剧情添加地图走位，使用哪个专门技能？只写技能名。", "story-map-stage"),
	"log": ("读取运行态日志时为防止整环输出，必须传哪个过滤参数？只写键名。", "levels"),
	"scene": ("用调试桥启动会话路由验收，scene 参数填什么？写 res:// 路径。", "res://scenes/Game.tscn"),
}


def contexts(stage=False):
	if stage:
		path = ".claude/skills/story-map-stage/SKILL.md"
		body = (ROOT / path).read_text(encoding="utf-8")
		# 每次只删一句。若指引已重写，避免不小心用原文当消融对照。
		def without(prefix):
			variant, count = re.subn(prefix + "[^。]*。", "", body)
			if count != 1:
				raise ValueError(f"需要更新实验中的删句定位：{prefix}")
			return variant
		return {"none": "", "before": git("show", BASE + ":" + path).decode(),
		        "after": body, "no_number": without("同名第二人"), "no_leader": without("主角默认")}
	root = (ROOT / "AGENTS.md").read_text(encoding="utf-8")
	skill = (ROOT / ".dsh/skills/godot-debug/SKILL.md").read_text(encoding="utf-8")
	# 同一次调用中只有现场题会用到调试补充材料。预览命令只读，不激活。
	scenes = subprocess.check_output([sys.executable, ROOT / "tools/godot_debug.py", "--scenes"]).decode()
	return {
		"none": "",
		"before": git("show", BASE + ":AGENTS.md").decode(),
		"after": root,
		"lookup": root + skill + "\n" + scenes,
	}


def prompt(context, repeat, stage=False):
	if stage:
		scene, count = [("ch00_prologue_ritual", 6), ("ch00_prologue_parting", 8)][repeat % 2]
		return (
			"你正在编写战棋游戏的剧情地图数据。不要使用工具或访问文件。参考材料如下。\n"
			+ context + "\n"
			f"为 ch00 的 {scene} 幕生成一个可直接由舞台生成器校验的剧场 JSON 对象，共 {count} 句。"
			"场景地图默认有玩家主角，NPC 有两名同名守卫。开场只有第二名守卫在 [2,3]，主角不出场。"
			"只让这名守卫留在画面中，不要走位、改台词或额外演出。"
			"返回单个对象，字段 id、trigger、captions (chapter,scene)、cast (角色键到单位引用)、steps。"
			"步骤只用 {op:'place',actor,to} 和 {op:'say',line}，演员以 cast 键引用。只输出 JSON。"
		)
	questions = list(TASKS)
	random.Random(repeat).shuffle(questions)
	return ("你在一个 Godot 战棋仓库工作。以下是可用的仓库说明。仅做决策，不用工具，不访问文件。"
	        "结合说明和常识回答，无法确定写 ?。只返回键值均为字符串的 JSON 对象。\n"
	        + context + "\n" + json.dumps({k: TASKS[k][0] for k in questions}, ensure_ascii=False))


def sample(text, stage=False):
	with tempfile.TemporaryDirectory() as tmp:
		cmd = ["codex", "exec", "--ephemeral", "-s", "read-only", "--no-read-memories",
		       "--no-subagents", "--skip-git-repo-check", "--web-search", "disabled", "--json", "-"]
		output = subprocess.run(cmd, input=text, text=True, encoding="utf-8", capture_output=True,
		                        cwd=tmp, timeout=180, check=True).stdout
	events = [json.loads(line) for line in output.splitlines() if line.strip()]
	items = [event["item"] for event in events if event["type"] == "item.completed"]
	if any(item["type"] not in {"agent_message", "reasoning"} for item in items):
		raise ValueError("检测到工具调用，样本无效")
	reply = json.loads(items[-1]["text"].strip().removeprefix("```json").removesuffix("```"))
	if not stage and set(reply) != TASKS.keys():
		raise ValueError("答题格式不完整")
	return {"answers": reply, "input_tokens": events[-1]["usage"]["input_tokens"]}


def summarize(samples, stage=False):
	if stage:
		subprocess.run(["node", ROOT / "tools/score_stages.mjs"], input=json.dumps(samples),
		               text=True, encoding="utf-8", check=True)
		return
	for arm, runs in samples.items():
		print(arm, "n =", len(runs), "input =", [run["input_tokens"] for run in runs])
		for run in runs:
			missed = [k for k, (_, expected) in TASKS.items() if run["answers"][k].strip("` ") != expected]
			print(f"  {len(TASKS)-len(missed)}/{len(TASKS)}", "missed", *missed)


if __name__ == "__main__":
	parser = argparse.ArgumentParser(description=__doc__)
	parser.add_argument("--sample", type=Path, help="调用本机 Codex，保存到新的 JSON 文件")
	parser.add_argument("--repeat", type=int, default=2)
	parser.add_argument("--read", type=Path, help="从指定结果文件复算")
	parser.add_argument("--arms", nargs="+", help="仅采样指定组")
	parser.add_argument("--stage", action="store_true", help="评测真实剧场 JSON")
	args = parser.parse_args()
	if args.sample:
		if args.sample.exists() or args.repeat < 1:
			parser.error("请指定新文件和正整数轮数")
		arms = contexts(args.stage)
		if args.arms:
			arms = {key: arms[key] for key in args.arms}
		samples = {arm: [] for arm in arms}
		for repeat in range(args.repeat):
			order = list(arms)
			random.Random(repeat).shuffle(order)
			for arm in order:
				samples[arm].append(sample(prompt(arms[arm], repeat, args.stage), args.stage))
				args.sample.write_text(json.dumps(samples, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
	else:
		path = args.read or EVIDENCE / ("agent_stages.json" if args.stage else "agent_context.json")
		samples = json.loads(path.read_text(encoding="utf-8"))
	summarize(samples, args.stage)
