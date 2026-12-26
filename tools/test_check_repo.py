"""仓库规则回归，所有变异只发生在内存中。"""
from __future__ import annotations

from contextlib import redirect_stdout
from copy import deepcopy
import io
import json
import unittest
from unittest.mock import patch

from tools import agent_context as audit, check_repo as check, godot_debug, run_contracts


class RepoTests(unittest.TestCase):
	@classmethod
	def setUpClass(cls):
		cls.files = audit.paths()
		cls.manifest = json.loads((audit.ROOT / check.MANIFEST).read_text(encoding="utf-8"))

	def test_project_drift(self):
		text = (audit.ROOT / "game/project.godot").read_text(encoding="utf-8")
		self.assertEqual(list(check.check_project(text, self.files)), [])
		for old, new in (("Campaign.tscn", "Battle.tscn"), ("4.7", "4.6"), ("1280", "1200"),
		                 ("gl_compatibility", "mobile"), ("game_session.gd", "settings.gd")):
			with self.subTest(old=old):
				self.assertTrue(list(check.check_project(text.replace(old, new), self.files)))
		self.assertTrue(list(check.check_project(text, self.files - {"game/scenes/Game.tscn"})))

	def test_manifest_rejects_mistyped_flags_and_wrong_script(self):
		self.assertEqual(list(check.check_manifest(self.manifest, self.files)), [])
		for field, bad in (("fast_flag_safe", "false"), ("known_status", "green"),
		                   ("path", self.manifest["contracts"][1]["path"]), ("group", "typo"),
		                   ("name", self.manifest["contracts"][1]["name"])):
			with self.subTest(field=field):
				raw = deepcopy(self.manifest)
				raw["contracts"][0][field] = bad
				self.assertTrue(list(check.check_manifest(raw, self.files)))
		self.assertTrue(list(check.check_manifest(self.manifest, self.files | {"game/tests/new_contract.gd"})))

	def test_rules_do_not_match_examples_in_strings_or_comments(self):
		path = "game/scripts/core/valid.gd"
		body = ('# preload("res://removed.gd")\nvar help = """\n  --test\n"""\n'
		        'var icon = load("res://ui/" + name)\n'
		        '\tvar dict = {"key": "text # not a comment"}\n')
		self.assertEqual(list(check.check_script(path, body, self.files)), [])
		for suffix in ('    pass', 'preload("res://removed.gd")', 'load("res://scenes/Game.tscn")'):
			with self.subTest(suffix=suffix):
				self.assertTrue(list(check.check_script(path, body + suffix, self.files)))
		self.assertTrue(list(check.check_script("BadName.gd", body, self.files)))

	def test_sdk_is_portable(self):
		for stmt in ('preload("res://scripts/settings.gd")', 'extends "../../scripts/settings.gd"'):
			self.assertTrue(list(check.check_script(check.SDK + "plugin.gd", stmt, self.files)))

	def test_shared_resolver_in_game_and_automation(self):
		for path in check.DRIVERS:
			text = (audit.ROOT / path).read_text(encoding="utf-8")
			self.assertEqual(list(check.check_script(path, text, self.files)), [])
			mutant = text.replace(".resolve_item(", ".replace_item(")
			self.assertIn("item 应调用共享 BattleActionResolver", list(check.check_script(path, mutant, self.files)))

	def test_skill_and_cursor_discovery(self):
		for path in (".cursorrules", "game/.cursor/rules/game.mdc", ".cursor/rules/ui/RULE.md"):
			self.assertEqual(audit.category(path), "cursor")
		path = ".claude/skills/genres/ui/SKILL.md"
		body = "---\nname: ui\ndescription: >\n  inspect\n  a panel\n---\n[ok](../view.md#anchor)\n"
		self.assertEqual(audit.frontmatter(body)["description"], "inspect a panel")
		files = {path, ".claude/skills/genres/view.md"}
		self.assertEqual(list(audit.findings(files, {path: body})), [])
		for mutant in (body.replace("ui", "bad"), body.replace("view", "wrong"), body.replace("description", "note"),
		               body + "\x60scripts/lost.py\x60"):
			self.assertTrue(list(audit.findings(files, {path: mutant})))
		self.assertTrue(list(audit.findings(files, {path: body, "skills/ui/SKILL.md": body})))
		self.assertTrue(list(audit.findings(files, {"AGENTS.md": "\x60res://scenes/MapEditor.tscn\x60"})))
		self.assertTrue(list(check.check_examples({"rules/ui.md": "run_contracts.py --test ui gone"}, {"ui"})))

	def test_debug_preview_has_no_activation_or_confirmation(self):
		out = io.StringIO()
		with patch("sys.argv", ["debug", "--scene", "battle", "--since", "0"]), redirect_stdout(out):
			godot_debug.main()
		data = json.loads(out.getvalue())
		self.assertEqual(data["dbg_launch"]["scene"], "res://scenes/Battle.tscn")
		self.assertEqual(data["runtime_get_log"], {"levels": ["error", "warning"], "since_seq": 0})
		self.assertEqual(data["mcp_connector_session_tools"], {
			"action": "preview-activate", "connectionKey": "json-godot",
			"publicNames": ["mcp__godot__dbg_launch", "mcp__godot__runtime_get_log"],
		})
		for names in ([], ["editor_ping"], ["*"]):
			with self.assertRaises(ValueError):
				godot_debug.preview(names)

	def test_repeated_selection_and_evidence_query(self):
		out = io.StringIO()
		with redirect_stdout(out):
			self.assertEqual(run_contracts.main(["--test", "ui", "--test", "game_rules", "--dry-run"]), 0)
		for name in ("ui", "game_rules"):
			self.assertIn(f"res://tests/{name}_contract.gd", out.getvalue())
		out = io.StringIO()
		with redirect_stdout(out):
			self.assertEqual(run_contracts.main(["--list", "出入口"]), 0)
		self.assertIn("scene_portals", out.getvalue())


if __name__ == "__main__":
	unittest.main()
