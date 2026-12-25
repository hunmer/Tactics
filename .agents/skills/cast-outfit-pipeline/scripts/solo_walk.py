"""Prepare and stabilize a single NPC's three walking cycles."""
import argparse
import json
from functools import lru_cache
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ACTIONS = ("walk_se", "walk_ne", "walk_left")
PROMPT = """Generate one landscape 2:1 sprite atlas as a native transparent RGBA PNG.
Image 1 is ONLY a pose and spacing guide. Replace every figure with the SAME single
character from image 2. {description} Match image 2's outfit, palette, hair and
accessories. Tiny three-head-tall pixel art with crisp dark outlines.
Exactly 3 rows x 6 columns, 18 separate full bodies. One seamless walk in place
per row. Row 1 faces bottom RIGHT at 45 degrees, front three-quarter. Row 2 faces
upper RIGHT at 45 degrees, rear three-quarter, no face. Row 3 faces screen LEFT
in pure profile. Hold each direction across all six frames. No turning.
Lock head angle, head design, scale, horizontal center and foot baseline.
Alternate legs and arms, opposite strides in frames 1 and 4, passing poses between.
Background alpha zero. No ground shadows, colored background, checkerboard,
text, grid lines or extra figures.
"""


def check(condition, message):
    if not condition:
        raise ValueError(message)


def prepare(args):
    root = Path("game-archive/game_data")
    library = root / "assets" / args.project / "library.json"
    assets = {a["id"]: a for a in json.loads(library.read_text("utf8"))["assets"]}

    @lru_cache(None)
    def source(key):
        asset = assets[key]
        anim = asset["animation"]
        check(anim["frame_width"] == anim["frame_height"] == 64, f"{key} 需要 64px 帧格")
        return Image.open(root / "projects" / args.project / asset["source_file"]).convert("RGBA")

    def place(canvas, x, y, key, action, phase=0):
        src = source(key)
        ids = assets[key]["animation"]["actions"][action]["frames"]
        check(phase < len(ids), f"{key} 缺少 {action} 第 {phase + 1} 帧")
        row, col = divmod(ids[phase], src.width // 64)
        cell = src.crop((col*64, row*64, col*64+64, row*64+64))
        check(cell.getbbox(), f"{key} {action} 空帧")
        body = cell.crop(cell.getbbox())
        canvas.paste(body, (x*64+32-body.width//2, y*64+51-body.height), body)

    guide = Image.new("RGBA", (384, 192))
    ref = Image.new("RGBA", (192, 64))
    for x, key in enumerate(("idle_down", "idle_up", "walk_left")):
        place(ref, x, 0, args.actor, key)
    for y, key in enumerate(ACTIONS):
        actor = args.template if y < 2 else args.actor
        count = len(assets[actor]["animation"]["actions"][key]["frames"])
        check(count in (6, 8), f"{actor} {key} 需要六帧或八帧模板")
        for x, phase in enumerate((0, 1, 3, 4, 5, 7) if count == 8 else range(6)):
            place(guide, x, y, actor, key, phase)
    args.work.mkdir(parents=True, exist_ok=False)
    guide.resize((1920, 960), Image.Resampling.NEAREST).save(args.work / "guide.png")
    ref.resize((960, 320), Image.Resampling.NEAREST).save(args.work / "reference.png")
    prompt = PROMPT.format(description=assets[args.actor].get("description", ""))
    (args.work / "prompt.txt").write_text(prompt, "utf8")


def profile(frame):
    rgba = np.asarray(frame, dtype=float)[24:37] / 255
    rgba[:, :, :3] *= rgba[:, :, 3:]
    return rgba


def stabilize(work):
    image = Image.open(work / "original.png")
    check(image.format == "PNG" and "A" in image.getbands(), "需要原生透明 PNG")
    alpha = np.asarray(image.getchannel("A"))
    check((alpha == 0).mean() > .30, "透明背景不足，请检查原图")
    labels, _ = ndimage.label(alpha > 120, np.ones((3, 3)))
    rows = [[] for _ in ACTIONS]
    for y, x in ndimage.find_objects(labels):
        if y.stop - y.start > image.height * .1:
            row = (y.start + y.stop) * 3 // (2 * image.height)
            rows[row].append((x.start, y.start, x.stop, y.stop))
    check([len(r) for r in rows] == [6, 6, 6], f"各行主体数异常 {list(map(len, rows))}")
    sheet = Image.new("RGBA", (384, 192))
    report = {}
    for y, row in enumerate(rows):
        frames = []
        for box in sorted(row):
            body = image.crop(box)
            width = round(39 * body.width / body.height)
            check(0 < width < 64, f"异常轮廓 {box}")
            body = body.resize((width, 39), Image.Resampling.LANCZOS)
            body.putalpha(body.getchannel("A").point(lambda v: 255 if v > 112 else 0))
            body = body.crop(body.getbbox())
            left, _, right, _ = body.crop((0, 0, body.width, 12)).getbbox()
            cell = Image.new("RGBA", (64, 64))
            cell.paste(body, (32-(left+right)//2, 63-body.height))
            frames.append(cell)
        heads = [profile(f) for f in frames]
        median = np.median(heads, axis=0)
        shifts = []
        for x, (frame, head) in enumerate(zip(frames, heads)):
            dx = min(range(-2, 3), key=lambda d: np.abs(np.roll(head, d, axis=1)-median).sum())
            aligned = Image.new("RGBA", (64, 64))
            aligned.paste(frame, (dx, 0))
            l, _, r, b = aligned.getbbox()
            check(0 < l < r < 64 and b == 63, f"第 {y+1} 行第 {x+1} 帧触边或脚底错位")
            sheet.paste(aligned, (x*64, y*64))
            shifts.append(dx)
        report[ACTIONS[y]] = shifts
    sheet.save(work / "walk.png")
    (work / "offsets.json").write_text(json.dumps(report, indent=2), "utf8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    prep = commands.add_parser("prepare")
    prep.add_argument("project")
    prep.add_argument("actor")
    prep.add_argument("work", type=Path)
    prep.add_argument("--template", default="unit_theocracy_lancer")
    commands.add_parser("stabilize").add_argument("work", type=Path)
    args = parser.parse_args()
    if args.command == "prepare":
        prepare(args)
    else:
        stabilize(args.work)
