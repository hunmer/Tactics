"""Record a scene map cutscene as a silent MP4 using Godot and FFmpeg."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
GREYSTONE = "d4d35c80-4afa-4359-9e30-0d0f74e5cd88"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--map-id", default=GREYSTONE)
    parser.add_argument("--cutscene", default="inn_council_rift")
    parser.add_argument("--fps", type=int, choices=(24, 30, 60), default=30)
    parser.add_argument("--godot", default=os.getenv("GODOT_BIN") or shutil.which("godot")
                        or "D:/Godot/Godot_v4.7.2-stable_win64_console.exe")
    args = parser.parse_args()
    if not shutil.which("ffmpeg") or not shutil.which(args.godot):
        parser.error("Install ffmpeg and specify --godot PATH")
    if args.output.exists() or args.output.suffix.lower() != ".mp4":
        parser.error("Choose a new .mp4 output path")
    args.output.parent.mkdir(parents=True, exist_ok=True)
    fps = str(args.fps)
    with tempfile.TemporaryDirectory(prefix="studio-godot-preview-") as frames:
        subprocess.run([
            args.godot, "--path", str(ROOT / "game"), "--fixed-fps", fps,
            "--disable-vsync", "--audio-driver", "Dummy", "--resolution", "1280x800",
            "--script", "res://tools/record_cutscene.gd", "--",
            args.map_id, args.cutscene, frames, fps,
        ], check=True, timeout=600)
        subprocess.run([
            "ffmpeg", "-v", "error", "-n", "-framerate", fps,
            "-i", str(Path(frames) / "%06d.jpg"), "-an", "-c:v", "libx264",
            "-crf", "16", "-pix_fmt", "yuv420p", "-movflags", "+faststart",
            str(args.output),
        ], check=True)
    print(args.output.resolve())


if __name__ == "__main__":
    main()
