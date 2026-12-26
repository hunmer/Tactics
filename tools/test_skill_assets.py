"""Offline contract tests for the asset skills. No generation or publishing."""
import importlib.util
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

try:
    from PIL import Image
except ImportError:
    Image = None


TOOLS = Path(__file__).resolve().parent
SKILLS = TOOLS.parent / ".agents/skills"
SHEET = TOOLS / "skill_assets.ps1"
NPC = SKILLS / "sprite-style-transfer/scripts/npc_batch.py"
REVIEW = SKILLS / "character-sprite-actions/scripts/render_review.py"
PNG = SKILLS / "ego-imagegen/scripts/check_png.py"
ATTACK = SKILLS / "weapon-equip-system/scripts/generate_attack.py"
HAS_IMAGES = Image is not None and importlib.util.find_spec("numpy")


class AssetTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)

    def cli(self, *cmd, error=None):
        proc = subprocess.run(cmd, cwd=self.root, capture_output=True, encoding="utf-8", errors="replace")
        if error:
            self.assertNotEqual(proc.returncode, 0)
            self.assertIn(error, proc.stderr)
        else:
            self.assertEqual(proc.returncode, 0, proc.stderr)

    def test_manual_choices(self):
        frames = self.root / "hero/idle"
        frames.mkdir(parents=True)
        for name in ["guide.gif", "guide_strip.png", "raw.png", "comparison.gif"] + [
            k + ext for k in "ABC" for ext in (".png", ".gif")
        ]:
            (frames / name).touch()
        (self.root / "candidates.json").write_text('[{"id":1,"unit":"hero","key":"idle"}]')
        selected = self.root / "selected/manifest.json"
        selected.parent.mkdir()
        selected.write_text('[{"id":1,"choice":"B"}]')
        self.cli(sys.executable, REVIEW, ".")
        self.assertTrue((self.root / "review_site/index.html").is_file())
        selected.write_text('[{"id":1,"choice":"AB"}]')
        self.cli(sys.executable, REVIEW, ".", error="Invalid choice")
        selected.write_text('[{"id":1,"choice":"A"},{"id":1,"choice":"C"}]')
        self.cli(sys.executable, REVIEW, ".", error="Duplicate selection")
        selected.write_text("[]")
        (self.root / "directions.json").write_text('{"hero":{"actions":{"idle":{"front":{}}}}}')
        self.cli(sys.executable, REVIEW, ".", error="all eight")

    def test_movie_output(self):
        path = SKILLS / "story-cutscene-3d-anime/scripts/stitch_and_verify.py"
        spec = importlib.util.spec_from_file_location("stitch", path)
        stitch = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(stitch)
        video = dict(codec_type="video", codec_name="h264")
        audio = dict(codec_type="audio", codec_name="aac", channels=2)
        probe = dict(streams=[video, audio], format={"duration": "5.03"})
        self.assertEqual(stitch.verify_output(probe, 5), 5.03)
        with self.assertRaisesRegex(ValueError, "duration|Expected 7"):
            stitch.verify_output(probe, 7)
        audio["channels"] = 1
        with self.assertRaisesRegex(ValueError, "stereo"):
            stitch.verify_output(probe, 5)
        video["codec_name"] = "hevc"
        with self.assertRaisesRegex(ValueError, "H.264"):
            stitch.verify_output(probe, 5)

    @unittest.skipUnless(Image, "Pillow required")
    def test_downloaded_png(self):
        sheet = self.root / "raw.png"
        im = Image.new("RGBA", (18, 10))
        im.putpixel((1, 1), (20, 34, 67, 255))
        im.save(sheet)
        cmd = (sys.executable, PNG, sheet, "--grid", "2", "1")
        self.cli(*cmd, "--empty", "2")
        self.cli(*cmd, error="cell 2")
        self.cli(*cmd, "--empty", "1", error="cell 1")
        Image.new("RGBA", (18, 10), "white").save(sheet)
        self.cli(*cmd, error="fully transparent")

    @unittest.skipUnless(HAS_IMAGES, "Pillow and NumPy required")
    def test_one_npc(self):
        ref = Image.new("RGBA", (64, 64))
        ref.paste("blue", (25, 23, 39, 63))
        ref.save(self.root / "frame_00.png")
        self.cli(sys.executable, ATTACK, "--pose-dir", ".", "--out", "attack")
        self.cli(sys.executable, NPC, "prepare", "--refs", *(["frame_00.png"] * 8),
                 "--characters", "npc", "--out", "batch")
        sheet = Image.new("RGBA", (192, 192))
        sheet.paste(ref, (128, 128))
        sheet.save(self.root / "generated.png")
        cut = (sys.executable, NPC, "extract", "--input", "generated.png", "--out", "batch")
        self.cli(*cut)
        self.assertEqual([p.name for p in (self.root / "batch").glob("slot*.png")], ["slot9.png"])
        self.cli(*cut, "--count", "2", error="ValueError")
        Image.new("RGBA", (64, 64), "white").save(self.root / "frame_01.png")
        self.cli(sys.executable, ATTACK, "--pose-dir", ".", "--out", "invalid", error="64")

    @unittest.skipUnless(HAS_IMAGES and shutil.which("pwsh") and shutil.which("python3"),
                         "pwsh, python3, Pillow and NumPy required")
    def test_offline_batches(self):
        src = self.root / "reference tile.png"
        ref = Image.new("RGBA", (16, 16))
        ref.paste("green", (3, 2, 11, 14))
        ref.save(src)
        for kind, count in (("Plant", 9), ("Terrain", 9), ("Tree", 4), ("Tree", 9)):
            with self.subTest(kind=kind, count=count):
                job = self.root / f"{kind}_{count}"
                batch = job.with_suffix(".csv")
                batch.write_text("ref,name,item\n" + "".join(
                    f'{src.name},sprite_{i},"green, {i}"\n' for i in range(count)))
                cmd = ("pwsh", "-NoProfile", "-File", SHEET, kind, batch)
                self.cli(*cmd, "Prepare")
                (job / "raw").mkdir()
                shutil.copyfile(job / "ref.png", job / f"raw/{job.name}.png")
                self.cli(*cmd, "Split")
                self.assertEqual(len(list((job / "tiles").glob("*.png"))), count)
                with Image.open(job / "tiles/sprite_0.png") as tile:
                    self.assertEqual(tile.size, (8, 12))
                self.assertTrue((job / "preview.png").is_file())

    @unittest.skipUnless(shutil.which("pwsh"), "pwsh required")
    def test_invalid_batches(self):
        (self.root / "input.png").touch()
        batch = self.root / "oak.csv"
        rows = [f"input.png,oak_{i},oak\n" for i in range(4)]
        for data, reason in [(rows[:3], "Expected 9"), (rows[:1]*4, "Duplicate"),
                             (rows[:3] + ["input.png,../output,oak\n"], "filename stem")]:
            batch.write_text("ref,name,item\n" + "".join(data))
            self.cli("pwsh", "-NoProfile", "-File", SHEET, "Tree", batch, error=reason)
            self.assertFalse((self.root / "oak").exists())


if __name__ == "__main__":
    unittest.main()
