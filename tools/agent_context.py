"""清点受 Git 管理和未忽略的新文档。按文件计量，区分入口、按需加载和非指令资料。"""
from __future__ import annotations

import argparse
import json
import posixpath
import re
import subprocess
import sys
from collections import Counter
from pathlib import Path
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[1]


def git(*args, data=None):
	return subprocess.check_output(["git", *args], input=data, cwd=ROOT)


def paths():
	names = git("ls-files", "-z", "--cached", "--others", "--exclude-standard")
	return {p for p in names.decode().split("\0") if p and (ROOT / p).is_file()}


def category(path: str) -> str:
	p = path.lower()
	name = p.rsplit("/", 1)[-1]
	if name == ".cursorrules" or "/.cursor/rules/" in "/" + p:
		return "cursor"
	if "/skills/" in "/" + p:
		if name == "skill.md":
			return "skill"
		if name in ("openai.yaml", "openai.yml") or (("prompt" in name or "/templates/" in p) and name.endswith(".txt")):
			return "skill_prompt"
		if p.endswith((".md", ".mdx", ".mdc", ".rst")):
			return "skill_reference"
	if name in ("agents.md", "claude.md", "gemini.md", "copilot-instructions.md"):
		return "entry" if "/" not in path else "module"
	if not p.endswith((".md", ".mdx", ".mdc", ".rst", ".markdown")):
		return ""
	if p.startswith(("game-archive/game_data/", "outputs/")):
		return "content"
	if p.startswith("story/"):
		return "story"
	if p.startswith(("handoff/", "docs/plans/")) or name == "changelog.md" or re.search(
		r"^docs/(?:.*\d{4}-\d\d-\d\d|test_automation_results)\.md$", p
	):
		return "history"
	if p.startswith("roadmap/") or p == "design.md":
		return "design"
	if p.startswith("game/addons/") and not p.startswith("game/addons/game_content_sdk/") and "/claude/" not in p:
		return "vendor"
	if name.endswith("license.md"):
		return "vendor"
	if p.startswith("rules/"):
		return "rules"
	if "/claude/" in "/" + p:
		return "architecture"
	return "docs"


def normalize(data):
	return data.decode("utf-8-sig").replace("\r\n", "\n")


def documents(files):
	return {p: normalize((ROOT / p).read_bytes()) for p in sorted(files) if category(p)}


def snapshot(ref):
	"""一次读取 Git 树和所有文本 blob，不切分支，不依赖当前工作树是否干净。"""
	rev = git("rev-parse", "--verify", "--end-of-options", ref + "^{commit}").decode().strip()
	blobs = {}
	files = set()
	for record in git("ls-tree", "-rz", rev).split(b"\0"):
		if not record:
			continue
		info, path = record.decode().split("\t", 1)
		files.add(path)
		if category(path) and info.split()[1] == "blob":
			blobs[path] = info.split()[2]
	data = git("cat-file", "--batch", data="".join(v + "\n" for v in blobs.values()).encode())
	start = 0
	for path in blobs:
		end = data.index(b"\n", start)
		size = int(data[start:end].split()[-1])
		blobs[path] = normalize(data[end + 1:end + 1 + size])
		start = end + size + 2
	return files, blobs


def frontmatter(body):
	"""读取仓库现用的简单标量和换行续写。"""
	head = re.match(r"\A---[ \t]*\n(.*?)\n---[ \t]*(?:\n|$)", body, re.S)
	fields = {}
	if head:
		for match in re.finditer(r"^([\w-]+):[ \t]*(.*(?:\n[ \t]+.*)*)", head[1], re.M):
			value = re.sub(r"^[>|][-+]?\s*", "", match[2])
			fields[match[1]] = " ".join(value.split()).strip("\"'")
	return fields


def links(path, body):
	# 只处理实际 Markdown 链接。代码示例里的括号、虚构路径不是仓库引用。
	fence = None
	for line in body.splitlines():
		m = re.match(r"\s*(\x60{3,}|~{3,})", line)
		if m:
			if fence is None:
				fence = m[1][0]
			elif m[1][0] == fence:
				fence = None
		elif not fence:
			for target in re.findall(r"\[[^]\n]+\]\(([^)\s]+)(?:\s+\"[^\"]*\")?\)", line):
				rel = unquote(re.split("[?#]", target)[0])
				if not rel or re.match(r"(?:[a-zA-Z][\w+.-]*:|/)", rel):
					continue
				yield posixpath.normpath(posixpath.join(posixpath.dirname(path), rel))


def findings(files, docs):
	dests = set(files)
	for p in files:
		while "/" in p:
			p = p.rsplit("/", 1)[0]
			dests.add(p)
	names = {}
	for path, body in docs.items():
		kind = category(path)
		if kind == "skill":
			meta = frontmatter(body)
			name = meta.get("name", "")
			if not re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", name) or not meta.get("description"):
				yield path, "缺少有效的 name 或 description"
			elif name in names:
				yield path, f"技能名与 {names[name]} 重复"
			names[name] = path
			if path.startswith((".claude/skills/genres/", ".claude/skills/disciplines/")) and name != path.split("/")[-2]:
				yield path, f"技能名 {name} 与目录名不一致"
			# assets/ 也常指生成目录，只检查可执行脚本。
			for ref in sorted(set(re.findall(r"\x60((?:references|scripts|templates)/[\w./-]+\.\w+|assets/[\w./-]+\.gd)\x60", body))):
				if posixpath.join(posixpath.dirname(path), ref) not in files:
					yield path, f"失效的技能文件 {ref}"
		if kind in {"content", "story", "vendor", "history", "skill_prompt"}:
			continue
		for target in sorted(set(links(path, body)) - dests):
			yield path, f"失效链接 {target}"
		if kind in {"entry", "module", "architecture", "rules", "docs", "design"} or path.startswith((".dsh/", ".agents/")):
			for target in sorted(set(re.findall(r"\x60((?:game/|res://)[\w./-]+\.(?:tscn|gd|cfg))\x60", body))):
				if target.replace("res://", "game/") not in files:
					yield path, f"失效的工程路径 {target}"


def measure(docs, tokens=False):
	if tokens:
		import tiktoken
		encoder = tiktoken.get_encoding("o200k_base")
	rows = {}
	for path, body in docs.items():
		row = {"category": category(path), "bytes": len(body.encode()), "lines": len(body.splitlines())}
		if tokens:
			row["tokens"] = len(encoder.encode_ordinary(body))
		if row["category"] == "skill":
			meta = frontmatter(body)
			row["name"] = meta.get("name")
			if tokens:
				row["metadata_tokens"] = len(encoder.encode_ordinary(meta.get("name", "") + "\n" + meta.get("description", "")))
		rows[path] = row
	return rows


def report(files, docs, tokens):
	rows = measure(docs, tokens)
	groups = {"cursor": Counter()}
	for row in rows.values():
		group = groups.setdefault(row["category"], Counter())
		group["files"] += 1
		for key in ("bytes", "lines", "tokens", "metadata_tokens"):
			if key in row:
				group[key] += row[key]
	return {"groups": groups, "findings": list(findings(files, docs)), "files": rows}


def main():
	sys.stdout.reconfigure(encoding="utf-8")
	sys.stderr.reconfigure(encoding="utf-8")
	parser = argparse.ArgumentParser(description=__doc__)
	parser.add_argument("--base", help="对比指定 Git 提交")
	parser.add_argument("--json", action="store_true", help="逐文件输出")
	parser.add_argument("--tokens", action="store_true", help="按 o200k_base 分词，需安装 tiktoken")
	parser.add_argument("--skills", nargs="?", const="", help="按技能名、描述检索入口和有元数据的专题")
	args = parser.parse_args()
	files = paths()
	docs = documents(files)
	if args.skills is not None:
		for path, body in docs.items():
			if category(path) in {"skill", "skill_reference"}:
				meta = frontmatter(body)
				if meta.get("name") and args.skills.casefold() in (meta["name"] + " " + meta.get("description", "")).casefold():
					print(meta.get("name"), path)
		return
	if args.tokens:
		try:
			import tiktoken
		except ImportError:
			parser.error("请使用 uv run --python 3.13 --with tiktoken==0.12.0 python tools/agent_context.py --tokens")
	reports = {}
	if args.base:
		reports["base"] = report(*snapshot(args.base), args.tokens)
	reports["current"] = report(files, docs, args.tokens)
	if args.json:
		print(json.dumps(reports, ensure_ascii=False, indent=2))
	else:
		for label, result in reports.items():
			print(label, "files bytes lines", "tokens" if args.tokens else "")
			for kind, counts in sorted(result["groups"].items()):
				print(f"{kind:18}", counts["files"], counts["bytes"], counts["lines"], counts.get("tokens", ""))
			print("findings", len(result["findings"]))
			if args.tokens:
				print("skill names + descriptions", result["groups"].get("skill", {}).get("metadata_tokens", 0))
		for path, issue in reports["current"]["findings"]:
			print(path, issue, file=sys.stderr)


if __name__ == "__main__":
	main()
