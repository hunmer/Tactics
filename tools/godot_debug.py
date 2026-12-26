"""生成 json-godot 会话预览与调用参数。离线，不激活、不授权、不启动游戏。"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

GAME = Path(__file__).resolve().parents[1] / "game"
SCENES = {
	"battle": "Battle",
	"skills": "test/SkillTest",
	"title": "Campaign",
	"session": "Game",
}
# 项目连接的 runtime,dap,knowledge 组快照，实际可用性及参数看连接器 preview。
GROUPS = {
	"knowledge": "find_symbol find_usages project_search example_snippet",
	"dap": """dbg_attach dbg_continue dbg_data_breakpoints dbg_evaluate dbg_goto dbg_launch
		dbg_restart dbg_scopes dbg_set_breakpoints dbg_set_exception_breakpoints
		dbg_set_variable dbg_stack_trace dbg_step dbg_variables dbg_watch""",
	"runtime": """runtime_anim_get_state runtime_anim_play runtime_anim_stop runtime_assert_node_state
		runtime_assert_perf runtime_assert_scene_structure runtime_assert_screen_text runtime_audio_capture
		runtime_await_condition runtime_call_method runtime_emit_signal runtime_get_log runtime_get_monitors
		runtime_get_property runtime_get_tree runtime_inject_input runtime_node_add runtime_node_remove
		runtime_peer_stop runtime_peers_digest runtime_read_state runtime_screenshot runtime_screenshot_diff
		runtime_screenshot_save runtime_seed_rng runtime_set_property runtime_spawn_peers runtime_state_digest
		runtime_step_frames runtime_time_scale""",
}
TOOLS = {name for names in GROUPS.values() for name in names.split()}
PREFIX = "mcp__godot__"


def scene_path(target: str, game: Path = GAME) -> str:
	path = f"scenes/{SCENES[target]}.tscn"
	if not (game / path).is_file():
		raise ValueError(f"场景不存在：{game / path}")
	return "res://" + path


def preview(names: list[str]) -> dict:
	if not names or set(names) - TOOLS:
		raise ValueError("请用 --list 选择工具短名")
	return {"action": "preview-activate", "connectionKey": "json-godot",
	        "publicNames": [PREFIX + name for name in dict.fromkeys(names)]}


def main():
	parser = argparse.ArgumentParser(description=__doc__)
	parser.add_argument("--list", choices=[*GROUPS, "all"], nargs="?", const="all", help="列出可选工具短名")
	parser.add_argument("--scenes", action="store_true", help="核对调试目标并列出实际场景")
	parser.add_argument("--scene", choices=SCENES, help="生成 dbg_launch 参数")
	parser.add_argument("--log", action="store_true", help="生成错误和警告过滤条件")
	parser.add_argument("--since", type=int, help="以 latest_seq 增量读取日志")
	parser.add_argument("tools", nargs="*", help="附加预览工具短名，如 runtime_get_tree")
	args = parser.parse_args()
	if args.scenes:
		print(json.dumps({target: scene_path(target) for target in SCENES}, indent=2))
		return
	if args.list:
		for group, names in GROUPS.items():
			if args.list in ("all", group):
				print(group, *names.split())
		return
	calls = {}
	if args.scene:
		calls["dbg_launch"] = {"scene": scene_path(args.scene)}
	if args.log or args.since is not None:
		calls["runtime_get_log"] = {"levels": ["error", "warning"]}
		if args.since is not None:
			if args.since < 0:
				parser.error("序号不能为负")
			calls["runtime_get_log"]["since_seq"] = args.since
	if "dbg_launch" in args.tools and not args.scene:
		parser.error("dbg_launch 需要 --scene")
	if "runtime_get_log" in args.tools and "runtime_get_log" not in calls:
		parser.error("runtime_get_log 需要 --log 或 --since")
	try:
		request = preview([*calls, *args.tools])
	except ValueError as exc:
		parser.error(str(exc))
	print(json.dumps({"mcp_connector_session_tools": request, **calls}, indent=2))


if __name__ == "__main__":
	main()
