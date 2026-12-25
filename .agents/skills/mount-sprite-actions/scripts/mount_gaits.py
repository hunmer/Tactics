"""Isolated workshop guide generation and eight-way riding atlas review."""
import argparse
import json
import shutil
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageOps

DIRS = ("s", "se", "e", "ne", "n", "nw", "w", "sw")
GAITS = (("horse", "walk", 12), ("horse", "run", 20),
         ("wyvern", "idle", 6), ("wyvern", "fly", 14))
GUIDES = {"horse": "64px_quad_horse_guide", "wyvern": "64px_wyvern_guide"}


def load(path, size):
    with Image.open(path) as src:
        if src.size != size or "A" not in src.getbands():
            raise ValueError(f"{path}: expected {size} RGBA, got {src.size} {src.mode}")
        return src.convert("RGBA")


def row(sheet, index, size):
    return sheet.crop((0, index * size, 12 * size, (index + 1) * size))


def tile(strip, frame):
    s = strip.height
    return strip.crop((frame * s, 0, (frame + 1) * s, s))


def check(strip, label, mirror=None):
    for i in range(12):
        cell = tile(strip, i)
        if cell.getchannel("A").getextrema() != (0, 255):
            raise ValueError(f"{label} frame {i+1}: empty, opaque or missing solid pixels")
        if mirror is not None and cell.tobytes() != ImageOps.mirror(tile(mirror, i)).tobytes():
            raise ValueError(f"{label} frame {i+1}: mirror mismatch")


def preview(strips, folder, name, fps):
    size = strips[0].height
    atlas = Image.new("RGBA", (12 * size, 8 * size))
    for d, strip in enumerate(strips):
        atlas.paste(strip, (0, d * size))
    atlas.save(folder / (name + ".png"))
    frames = []
    for i in range(12):
        board = Image.new("RGB", (384, 384), "#cad4dd")
        for pos, direction in enumerate((5, 4, 3, 6, None, 2, 7, 0, 1)):
            if direction is None:
                continue
            cell = tile(strips[direction], i).resize((128, 128), Image.Resampling.NEAREST)
            board.paste(cell, (pos % 3 * 128, pos // 3 * 128), cell)
        frames.append(board)
    times = [10 * (round((i + 1) * 100 / fps) - round(i * 100 / fps)) for i in range(12)]
    frames[0].save(folder / (name + ".gif"), save_all=True, append_images=frames[1:],
                   loop=0, duration=times, disposal=2)
    print(f"{name}: 8 x 12 @ {fps} fps")


def guides(studio, out):
    scripts = out / "scripts"
    scripts.mkdir()
    (out / "presets").mkdir()
    for filename in ("build_horse", "horse_side", "build_quad_semantic", "build_wyvern"):
        shutil.copyfile(studio / "scripts" / (filename + ".py"), scripts / (filename + ".py"))
    # bundle() requires a separate pre-existing index.html. Only generate the art.
    for module in ("build_horse", "build_wyvern"):
        subprocess.run([sys.executable, "-B", "-X", "utf8", "-c",
                        f"import {module} as m; m.check(); m.register()"], cwd=scripts, check=True)
    for animal, motion, fps in (("horse", "idle", 6),) + GAITS:
        folder = out / "resources" / GUIDES[animal] / "strips" / motion
        strips = []
        for d in range(8):
            strip = load(folder / f"{motion}-{45*d}.png", (768, 64))
            check(strip, f"{motion}/{DIRS[d]}", strips[8-d] if d > 4 else None)
            strips.append(strip)
        preview(strips, out, animal + "_" + motion, fps)


def mounted(args):
    game = args.mode == "game"
    s = 128 if game else 64
    if game:
        folder = args.riding
        head = load(folder / (args.actor + "_head.webp"), (1536, 4096))
        suit = load(folder / ((args.outfit or args.actor) + "_outfit.webp"), (1536, 4096))
    else:
        folder = args.mounts or args.studio / "resources/64px_3h/mounts"
        config = args.studio / "config.local.json"
        cfg = json.loads(config.read_text("utf8")) if config.exists() else {}
        library = args.library or args.studio / Path(cfg.get("library", "../sprite-action-library")).expanduser()
        actions = json.loads((library / "catalog.json").read_text("utf8"))["64px_3h"]["actions"]
    for g, (animal, motion, fps) in enumerate(GAITS):
        if g % 2 == 0:
            key = getattr(args, animal) if game else animal
            atlas = load(folder / (key + (".webp" if game else ".png")), (12*s, 48*s))
            # Flat, unmasked skin template in import_variants row order.
            skin = Image.new("RGBA", (12*s, 16*s))
            for r in range(16):
                skin.paste(row(atlas, r*3, s), (0, r*s))
            skin.save(args.out / (key + "_skin.png"))
        name = key + "_" + motion
        dest = args.out / name
        dest.mkdir()
        combined = []
        for d, direction in enumerate(DIRS):
            index = g * 8 + d
            if game:
                top, body = row(head, index, s), row(suit, index, s)
                check(top, name + "/" + direction + "/head")
                check(body, name + "/" + direction + "/outfit")
                rider = Image.alpha_composite(body, top)
            else:
                action = f"ride_{name}_{direction}"
                entry = actions[action]
                if (entry["frame_count"], entry["fps"], entry["loop"]) != (12, fps, True):
                    raise ValueError(f"{action}: unexpected frame_count, fps or loop")
                rider = load(library / "64px_3h" / action / Path(entry["strip"]).name, (768, 64))
            base = (index % 16) * 3
            mount, front, clip = (row(atlas, base+j, s) for j in range(3))
            label = name + "/" + direction
            check(rider, label + "/rider")
            check(mount, label + "/mount")
            if not game and d > 4:
                other = (g % 2 * 8 + 8 - d) * 3
                for j, layer in enumerate((mount, front, clip)):
                    pair = row(atlas, other + j, s)
                    for i in range(12):
                        if tile(layer, i).tobytes() != ImageOps.mirror(tile(pair, i)).tobytes():
                            raise ValueError(f"{label} layer {j} frame {i+1}: mirror mismatch")
            for part, strip in (("mount", mount), ("rider", rider), ("front", front), ("clip", clip)):
                strip.save(dest / f"{direction}_{part}.png")
            mask = ImageChops.lighter(front.getchannel("A"), clip.getchannel("A"))
            if game:
                # Godot blit_rect_mask clears every pixel with nonzero mask alpha.
                mask = mask.point(lambda a: 255 if a else 0)
            rider.paste((0, 0, 0, 0), (0, 0, 12*s, s), mask)
            check(rider, label + "/visible")
            combined.append(Image.alpha_composite(mount, rider))
        preview(combined, args.out, name, fps)


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("mode", choices=["guides", "mounted", "game"])
    p.add_argument("--studio", type=Path, default=Path("E:/sprite-action-studio"))
    p.add_argument("--library", type=Path)
    p.add_argument("--mounts", type=Path)
    p.add_argument("--riding", type=Path, help="game content/characters/riding directory")
    p.add_argument("--horse", default="horse")
    p.add_argument("--wyvern", default="wyvern")
    p.add_argument("--actor", default="hero")
    p.add_argument("--outfit", help="e.g. job_paladin")
    p.add_argument("--out", required=True, type=Path)
    args = p.parse_args()
    if args.mode == "game" and not args.riding:
        p.error("game requires --riding")
    try:
        args.out.mkdir(parents=True, exist_ok=False)
        if args.mode == "guides":
            guides(args.studio, args.out)
        else:
            mounted(args)
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        p.error(str(error))
