"""Record a Godot scene or scripted demo as a silent MP4."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def recording_parser(description):
    parser = argparse.ArgumentParser(description=description)
    parser.add_argument("output", type=Path)
    parser.add_argument("--fps", type=int, choices=(24, 30, 60), default=30)
    parser.add_argument("--godot", default=os.getenv("GODOT_BIN") or shutil.which("godot")
                        or "D:/Godot/Godot_v4.7.2-stable_win64_console.exe")
    return parser


def record(args, driver, params):
    if not shutil.which("ffmpeg") or not shutil.which(args.godot):
        raise SystemExit("Install ffmpeg and specify --godot PATH")
    output = args.output.resolve()
    if output.exists() or output.suffix.lower() != ".mp4":
        raise SystemExit("Choose a new .mp4 output path")
    output.parent.mkdir(parents=True, exist_ok=True)
    fps = str(args.fps)
    with tempfile.TemporaryDirectory(prefix="studio-godot-preview-", dir=str(output.parent)) as folder:
        work = Path(folder)
        subprocess.run([
            args.godot, "--path", str(ROOT / "game"), "--fixed-fps", fps,
            "--disable-vsync", "--audio-driver", "Dummy", "--resolution", "1280x800",
            "--script", driver, "--", folder, fps, *params,
        ], check=True, timeout=600)
        marker = work / "frames.txt"
        if not marker.exists():
            raise SystemExit("Recording stopped before the driver finished")
        count = int(marker.read_text())
        if count <= 0 or count != len(list(work.glob("*.jpg"))):
            raise SystemExit("Incomplete frame sequence")
        movie = work / "video.mp4"
        subprocess.run([
            "ffmpeg", "-v", "error", "-xerror", "-n", "-framerate", fps,
            "-i", str(work / "%06d.jpg"), "-an", "-c:v", "libx264",
            "-crf", "16", "-pix_fmt", "yuv420p", "-movflags", "+faststart", str(movie),
        ], check=True)
        result = subprocess.run([
            "ffmpeg", "-v", "error", "-xerror", "-progress", "pipe:1",
            "-i", str(movie), "-map", "0:v:0", "-f", "null", "-",
        ], check=True, stdout=subprocess.PIPE, text=True)
        if f"frame={count}" not in result.stdout.splitlines():
            raise SystemExit("Decoded frame count mismatch")
        movie.rename(output)
    print(f"{output} ({count} frames, {count / args.fps:.2f}s, {fps} fps)")


def main():
    parser = recording_parser(__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--scene", help="res:// path to a self-running scene")
    mode.add_argument("--driver", help="res:// script extending record_game.gd")
    parser.add_argument("--seconds", type=float, help="scene duration (default 5)")
    parser.add_argument("--arg", action="append", default=[], help="repeat for each driver argument")
    args = parser.parse_args()
    if args.scene:
        seconds = 5 if args.seconds is None else args.seconds
        if args.arg or not 0.1 <= seconds <= 120:
            parser.error("--scene accepts --seconds 0.1..120 and no --arg")
        record(args, "res://tools/record_game.gd", [args.scene, str(seconds)])
    else:
        if args.seconds is not None:
            parser.error("The driver controls its own duration")
        record(args, args.driver, args.arg)


if __name__ == "__main__":
    main()
