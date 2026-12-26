"""轻量仓库检查，不需要 Godot、网络或第三方依赖。"""
from __future__ import annotations

import configparser
import json
import posixpath
import re
import sys
from collections import Counter

if __package__:
	from . import agent_context as audit, godot_debug, run_contracts
else:
	import agent_context as audit
	import godot_debug
	import run_contracts

SDK = "game/addons/game_content_sdk/"
BATTLE = "game/scripts/battle/"
DRIVERS = {BATTLE + "battle_action_execution.gd", BATTLE + "automation/battle_runner.gd"}
MANIFEST = "game/tests/contract_manifest.json"
# 保留字符串所在的行数，避免把 CLI 帮助中的缩进、注释和示例当作代码。
TOKENS = re.compile(r'''(?s)""".*?"""|'{3}.*?'{3}|"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|#[^\n]*''')
LOAD = re.compile(r"""\b(?:(?:preload|load)\s*\(\s*["']([^'"]+)["']\s*\)|extends\s+["']([^'"]+)["'])""")


def check_script(path: str, text: str, files: set[str]):
	if not re.fullmatch(r"[a-z][a-z0-9]*(?:_[a-z0-9]+)*\.gd", posixpath.basename(path)):
		yield "GDScript 文件名应为 snake_case.gd"
	code = TOKENS.sub(lambda m: re.sub(r"[^\n]", "_", m[0]), text)
	if match := re.search(r"(?m)^\t* +\S", code):
		yield f"第 {code.count(chr(10), 0, match.start()) + 1} 行应使用 Tab 缩进"
	for m in LOAD.finditer(text):
		# 只校验静态路径，跳过注释和示例。
		ref = m[1] or m[2]
		if code[m.start()] == "_" or ref.startswith("uid://"):
			continue
		target = posixpath.normpath("game/" + ref[6:] if ref.startswith("res://")
		                           else posixpath.join(posixpath.dirname(path), ref))
		if path.startswith(SDK) and not target.startswith(SDK):
			yield f"通用 SDK 不应依赖宿主 {ref}"
		if path.startswith(("game/scripts/core/", "game/scripts/systems/")) and target.startswith(
			("game/ui/", "game/scenes/", "game/scripts/scenes/", "game/scripts/battle/")
		):
			yield f"规则层不应加载战斗编排或 UI {ref}"
		if text.startswith("preload", m.start()) and target not in files:
			yield f"预加载目标不存在 {ref}"
	if path in DRIVERS:
		# 两条驱动可给同一结算器使用不同别名。
		alias = re.search(r"""const\s+(\w+)\s*:?=\s*preload\(["']res://scripts/battle/battle_action_resolver\.gd["']\)""", text)
		for action in ("attack", "item", "skill"):
			if not alias or not re.search(rf"\b{alias[1]}\.resolve_{action}\s*\(", code):
				yield f"{action} 应调用共享 BattleActionResolver"


def check_project(text: str, files: set[str]):
	cfg = configparser.ConfigParser(interpolation=None, strict=False, allow_no_value=True)
	cfg.optionxform = str
	# 输入映射含跨行数组，只取需要的节。
	cfg.read_string("\n".join(section for section in re.split(r"(?m)(?=^\[)", text)
	                          if section.startswith(("[application]", "[rendering]", "[autoload]", "[display]"))))
	for section, key, expected in (
		("application", "run/main_scene", '"res://scenes/Campaign.tscn"'),
		("autoload", "SceneArgs", '"*res://scripts/scenes/scene_args.gd"'),
		("autoload", "GameSession", '"*res://scripts/scenes/game_session.gd"'),
		("autoload", "CampaignSession", '"*res://scripts/campaign/campaign_session.gd"'),
		("display", "window/size/viewport_width", "1280"),
		("display", "window/size/viewport_height", "800"),
		("rendering", "renderer/rendering_method", '"gl_compatibility"'),
		("rendering", "renderer/rendering_method.mobile", '"gl_compatibility"'),
	):
		if cfg.get(section, key, fallback=None) != expected:
			yield f"[{section}] {key} 应为 {expected}"
	if '"4.7"' not in cfg.get("application", "config/features", fallback=""):
		yield "工程版本应为 Godot 4.7"
	autoloads = cfg["autoload"] if "autoload" in cfg else {}
	for service, value in autoloads.items():
		ref = value.strip('"').lstrip("*")
		if ref.startswith("res://") and "game/" + ref[6:] not in files:
			yield f"autoload {service} 脚本不存在 {ref}"
	for target, name in godot_debug.SCENES.items():
		if f"game/scenes/{name}.tscn" not in files:
			yield f"{target} 调试场景不存在 {name}"


def check_manifest(raw: dict, files: set[str]):
	items = raw["contracts"]
	probes = raw.get("probes", [])
	if raw.get("groups") != dict(Counter(c["group"] for c in items)):
		yield "groups 与实际契约分组计数不一致"
	if raw.get("status_values") != list(run_contracts.STATUSES):
		yield "status_values 与运行器不一致"
	seen = set()
	scripts = set()
	drivers = {"campaign_battle_integration": "run_campaign_integration.gd",
	           "studio_content_baseline": "run_studio_content_baseline.gd"}
	for item in items + probes:
		name = item["name"]
		if name in seen:
			yield f"重复登记 {name}"
		seen.add(name)
		for key in ("path", "scene", "gdtest"):
			if key in item:
				path = "game/" + item[key].removeprefix("res://")
				if path not in files:
					yield f"{name} 的 {key} 不存在 {path}"
				if key == "path":
					scripts.add(path)
	for item in items:
		name = item["name"]
		expected = "tests/" + drivers.get(name, f"{name}_contract.gd")
		if item["path"].removeprefix("res://") != expected:
			yield f"{name} 应运行 {expected}"
		if item.get("known_status", "pass") not in {"pass", "known-fail", "environment-skip"}:
			yield f"{item['name']} 的 known_status 非法"
		for flag in ("fast_flag_safe", "parallel_safe"):
			if type(item.get(flag)) is not bool:
				yield f"{item['name']} 的 {flag} 必须显式填布尔值"
	for path in sorted(files - scripts):
		m = re.fullmatch(r"game/tests/([^/]+)_contract\.gd", path)
		if m and not (m[1] in drivers and m[1] in seen):
			yield f"未登记 {path}"


def check_examples(docs, names):
	for path, body in docs.items():
		if audit.category(path) in {"history", "content", "story", "vendor"}:
			continue
		for example in re.findall(r"run_contracts\.py --test ((?:[a-z][a-z0-9_]* *)+)", body):
			for unknown in sorted(set(example.split()) - names):
				yield path, f"示例使用未登记契约 {unknown}"


def main():
	files = audit.paths()
	docs = audit.documents(files)
	errors = list(audit.findings(files, docs))
	scripts = {p for p in files if p.endswith(".gd") and (
		(p.startswith("game/") and not p.startswith("game/addons/")) or p.startswith((SDK, "examples/content_sdk_demo/", "tools/"))
	)}
	for path in sorted(scripts):
		text = (audit.ROOT / path).read_text(encoding="utf-8-sig")
		errors.extend((path, msg) for msg in check_script(path, text, files))
	for path in (DRIVERS | {"AGENTS.md", "CLAUDE.md", "game-archive/src/features/maps/biomes/generate.mjs"}) - files:
		errors.append((path, "必要入口不存在"))
	project = "game/project.godot"
	errors.extend((project, msg) for msg in check_project((audit.ROOT / project).read_text(encoding="utf-8"), files))
	raw = json.loads((audit.ROOT / MANIFEST).read_text(encoding="utf-8"))
	errors.extend((MANIFEST, msg) for msg in check_manifest(raw, files))
	errors.extend(check_examples(docs, {c["name"] for c in raw["contracts"]}))
	for path, message in errors:
		print(f"{path}: {message}", file=sys.stderr)
	print(f"{len(scripts)} scripts, {len(raw['contracts'])} contracts, {len(docs)} documents, {len(errors)} errors")
	return int(bool(errors))


if __name__ == "__main__":
	sys.exit(main())
