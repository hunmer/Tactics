"""Cache individual 1080p60 takes, then join them in order without re-encoding video."""
import argparse
import json
import re
import subprocess
import tempfile
from pathlib import Path

FPS = 60
RATE = 48000


def frames(path):
    info = json.loads(subprocess.check_output([
        "ffprobe", "-v", "error", "-show_streams", "-of", "json", str(path),
    ]))
    video, audio = info["streams"]
    if (video["codec_name"], video["width"], video["height"], video["avg_frame_rate"],
            audio["sample_rate"], audio["channels"]) != ("h264", 1920, 1080, "60/1", "48000", 2):
        raise SystemExit(f"Expected 1080p60 H.264 and 48 kHz stereo in {path}")
    count = int(video["nb_frames"])
    if abs(float(audio["duration"]) - count / FPS) > 1 / FPS:
        raise SystemExit(f"Audio duration mismatch in {path}")
    return count


def assemble(folder, output):
    takes = json.loads((folder / "edit.json").read_text(encoding="utf-8"))
    cache = folder / "clips"
    cache.mkdir(exist_ok=True)
    # 原片切点按帧记录。缓存用 PCM，拼接时不会逐段累加 AAC 的编码延迟。
    total = 0
    order = []
    with tempfile.TemporaryDirectory(dir=folder) as tmp:
        work = Path(tmp)
        for name, spec in takes.items():
            if not re.fullmatch(r"[a-z0-9_-]+", name):
                raise SystemExit(f"Invalid clip name {name}")
            target = cache / f"{name}.mov"
            metadata = cache / f"{name}.json"
            source = folder / spec[0]
            start, count = spec[1:]
            if start < 0 or count <= 0:
                raise SystemExit(f"Invalid frame range for {name}")
            key = [*spec, source.stat().st_mtime_ns] if source.exists() else None
            previous = json.loads(metadata.read_text()) if metadata.exists() else []
            if not target.exists() or previous[:-1] != spec or (key and previous != key):
                if not key or start + count > frames(source):
                    raise SystemExit(f"Missing or incomplete source for {name}")
                movie = work / target.name
                subprocess.run([
                    "ffmpeg", "-v", "error", "-xerror", "-nostdin", "-ss", str(start / FPS),
                    "-i", str(source), "-vf", f"trim=end_frame={count}",
                    "-af", f"apad,atrim=end_sample={count * RATE // FPS}",
                    "-t", str(count / FPS), "-c:v", "libx264", "-preset", "veryfast",
                    "-crf", "14", "-pix_fmt", "yuv420p", "-c:a", "pcm_s16le", str(movie),
                ], check=True)
                if frames(movie) != count:
                    raise SystemExit(f"Partial cut {name}")
                movie.replace(target)
                metadata.write_text(json.dumps(key))
            elif frames(target) != count:
                raise SystemExit(f"Cached length changed for {name}")
            print(f"{total / FPS:6.2f}  {name}  {count}f", flush=True)
            order.append(f"file '../clips/{target.name}'")
            total += count
        if not 0 < total <= 90 * FPS:
            raise SystemExit("Movie must be 1 to 5400 frames")
        listing = work / "list.txt"
        listing.write_text("\n".join(order) + "\n")
        final = work / "final.mp4"
        subprocess.run([
            "ffmpeg", "-v", "error", "-xerror", "-nostdin", "-f", "concat", "-safe", "0",
            "-i", str(listing), "-c:v", "copy", "-c:a", "aac", "-b:a", "192k",
            "-movflags", "+faststart", str(final),
        ], check=True)
        if frames(final) != total:
            raise SystemExit("Joined frame count mismatch")
        final.replace(output)
        print(f"{output}  {total / FPS:.3f}s")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--output", default="Tactics.mp4")
    args = parser.parse_args()
    assemble(args.folder, args.folder / args.output)
