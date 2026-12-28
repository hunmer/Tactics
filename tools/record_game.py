"""Record a Godot scene or scripted demo as an MP4, optionally with the game mix."""
import argparse
from concurrent.futures import ThreadPoolExecutor, wait
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def recording_parser(description):
    parser = argparse.ArgumentParser(description=description)
    parser.add_argument("output", type=Path)
    parser.add_argument("--game-root", type=Path, default=ROOT / "game")
    parser.add_argument("--progress", action="store_true", help="emit Studio progress lines on stdout")
    parser.add_argument("--fps", type=int, choices=(24, 30, 60), default=30)
    parser.add_argument("--resolution", choices=("1280x800", "1920x1080"), default="1280x800")
    parser.add_argument("--audio", action="store_true", help="mix Godot audio on the fixed frame clock")
    parser.add_argument("--window", choices=("hidden", "visible"),
                        default="hidden" if os.name == "nt" else "visible",
                        help="Windows defaults to a private desktop, other platforms to visible")
    parser.add_argument("--godot", default=os.getenv("GODOT_BIN") or shutil.which("godot")
                        or "D:/Godot/Godot_v4.7.2-stable_win64_console.exe")
    return parser


def run_godot(args, work, options):
    binary = shutil.which(args.godot)
    if args.window == "visible":
        subprocess.run([binary, *options], check=True, timeout=600)
        return
    if os.name != "nt":
        raise SystemExit("Hidden recording requires Windows")
    from record_windows import run_hidden

    # The console launcher starts a separate process. Wait on the game itself.
    if binary.lower().endswith("_console.exe"):
        binary = binary[:-len("_console.exe")] + ".exe"
        if not Path(binary).is_file():
            raise SystemExit("Specify the Godot GUI executable with --godot")
    log = work / "godot.log"
    try:
        run_hidden([binary, "--log-file", str(log), *options], timeout=600)
    finally:
        if log.exists():
            print(log.read_text(encoding="utf-8", errors="replace"), end="",
                  file=sys.stderr if args.progress else sys.stdout)


def verify_streams(movie, args, count, flags):
    result = subprocess.run([
        "ffprobe", "-v", "error", "-show_entries", "stream=codec_name,width,height,duration",
        "-of", "json", str(movie),
    ], check=True, capture_output=True, creationflags=flags, timeout=20)
    streams = json.loads(result.stdout)["streams"]
    if [stream["codec_name"] for stream in streams] != (["h264", "aac"] if args.audio else ["h264"]):
        raise SystemExit("Unexpected movie tracks")
    video = streams[0]
    if f"{video['width']}x{video['height']}" != args.resolution:
        raise SystemExit("Movie resolution mismatch")
    if any(abs(float(stream["duration"]) * args.fps - count) > 1 for stream in streams):
        raise SystemExit("Movie duration mismatch")


def movie_clips(path, fps, count):
    """Cut the engine mix on the same frame boundaries as the video, excluding scene setup."""
    clips = json.loads(path.read_text())
    filters, streams = [], []
    total = previous_end = 0
    for i, (start, length) in enumerate(clips):
        if start < previous_end or length <= 0:
            raise SystemExit("Invalid movie clip range")
        previous_end = start + length
        total += length
        fade = min(0.45, length / fps / 2)
        filters.extend([
            f"[0:v]trim=start_frame={start}:end_frame={previous_end},setpts=PTS-STARTPTS[v{i}]",
            f"[0:a]atrim=start={start/fps}:end={previous_end/fps},asetpts=PTS-STARTPTS,"
            f"afade=in:d={fade},afade=out:st={length/fps-fade}:d={fade}[a{i}]",
        ])
        streams.append(f"[v{i}][a{i}]")
    if total != count:
        raise SystemExit("Movie clip frame count mismatch")
    filters.append("".join(streams) + f"concat=n={len(clips)}:v=1:a=1[video][mix]")
    filters.append("[mix]volume=6dB,alimiter=limit=0.88:level=false:latency=true[audio]")
    return ["-filter_complex", ";".join(filters), "-map", "[video]", "-map", "[audio]", "-r", str(fps)]


def record(args, driver, params):
    def progress(phase, frames):
        if args.progress:
            print(f"STUDIO_MOVIE {phase} {frames}", flush=True)

    if not shutil.which("ffmpeg") or not shutil.which(args.godot):
        raise SystemExit("Install ffmpeg and specify --godot PATH")
    # Keep the original silent recording path usable on machines with ffmpeg alone.
    verify_tracks = args.audio or args.resolution != "1280x800"
    if verify_tracks and not shutil.which("ffprobe"):
        raise SystemExit("Install ffprobe to verify audio and resolution")
    output = args.output.resolve()
    if output.exists() or output.suffix.lower() != ".mp4":
        raise SystemExit("Choose a new .mp4 output path")
    output.parent.mkdir(parents=True, exist_ok=True)
    fps = str(args.fps)
    with tempfile.TemporaryDirectory(prefix="studio-godot-preview-", dir=str(output.parent)) as folder:
        work = Path(folder)
        options = [
            "--path", str(args.game_root.resolve()), "--fixed-fps", fps,
            "--disable-vsync", "--windowed", "--resolution", args.resolution,
            *(["--write-movie", str(work / "capture.avi")] if args.audio else ["--audio-driver", "Dummy"]),
            "--script", driver, "--", folder, fps, "--record-size=" + args.resolution, *params,
        ]
        if args.progress:
            progress("recording", 0)
            with ThreadPoolExecutor(max_workers=1) as pool:
                job = pool.submit(run_godot, args, work, options)
                while not wait([job], timeout=1).done:
                    if args.audio:
                        try:
                            progress("recording", int((work / "progress.txt").read_text()))
                        except (OSError, ValueError):
                            pass  # No full second yet, or the driver is updating the count.
                    else:
                        progress("recording", len(list(work.glob("*.jpg"))))
                job.result()
        else:
            run_godot(args, work, options)
        marker = work / "frames.txt"
        if not marker.exists():
            raise SystemExit("Recording stopped before the driver finished")
        count = int(marker.read_text())
        if count <= 0:
            raise SystemExit("Empty recording")
        if args.audio:
            # Movie Maker also captures the quit frame. Trim both streams at the driver marker.
            clips = work / "clips.json"
            mapping = (movie_clips(clips, args.fps, count) if clips.exists()
                       else ["-map", "0:v:0", "-map", "0:a:0"])
            source = ["-i", str(work / "capture.avi"), "-t", str(count / args.fps),
                      *mapping, "-c:a", "aac", "-b:a", "192k"]
        else:
            if count != len(list(work.glob("*.jpg"))):
                raise SystemExit("Incomplete frame sequence")
            source = ["-framerate", fps, "-i", str(work / "%06d.jpg"), "-an"]
        movie = work / "video.mp4"
        flags = subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0
        progress("encoding", count)
        subprocess.run([
            "ffmpeg", "-v", "error", "-xerror", "-n", *source, "-c:v", "libx264",
            "-crf", "16", "-pix_fmt", "yuv420p", "-movflags", "+faststart", str(movie),
        ], check=True, creationflags=flags, timeout=300 if args.progress else None)
        progress("verifying", count)
        if verify_tracks:
            verify_streams(movie, args, count, flags)
        result = subprocess.run([
            "ffmpeg", "-v", "error", "-xerror", "-progress", "pipe:1",
            "-i", str(movie), "-map", "0:v:0", *(["-map", "0:a:0"] if args.audio else []), "-f", "null", "-",
        ], check=True, stdout=subprocess.PIPE, text=True, creationflags=flags, timeout=120 if args.progress else None)
        if f"frame={count}" not in result.stdout.splitlines():
            raise SystemExit("Decoded frame count mismatch")
        movie.rename(output)
    if args.progress:
        progress("done", count)
    else:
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
