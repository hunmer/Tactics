"""Exercise the checker without launching a game or modifying the main project."""

import os
import subprocess
import tempfile
import unittest
from pathlib import Path


CHECKER = Path(__file__).resolve().parents[1] / "assets/check_shaders.gd"


class ShaderCheck(unittest.TestCase):
    def test_status(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "project.godot").write_text("config_version=5\n", encoding="utf-8")
            for name, expr in (("ok", "vec4(1.0)"), ("bad", "NO_SUCH_UNIFORM")):
                (root / f"{name}.gdshader").write_text(
                    "shader_type canvas_item;\nvoid fragment() { COLOR = " + expr + "; }\n", encoding="utf-8"
                )
            for names, status in [((), 2), (("ok",), 0), (("bad", "ok"), 1), (("missing",), 1)]:
                with self.subTest(names=names):
                    args = [f"res://{name}.gdshader" for name in names]
                    run = subprocess.run(
                        [os.environ.get("GODOT", "godot"), "--headless", "--path", root, "--script", CHECKER, "--", *args],
                        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, encoding="utf-8", timeout=15,
                    )
                    self.assertEqual(run.returncode, status, run.stdout)
                    if status == 1:
                        self.assertIn(f"BROKEN {args[0]}", run.stdout)
                    if "bad" in names:
                        self.assertIn("SHADER ERROR", run.stdout)


if __name__ == "__main__":
    unittest.main()
