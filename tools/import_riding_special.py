"""Build one-shot mounted combat strips from the approved riders and in-game skins."""
import argparse
import hashlib
import json
from pathlib import Path
from PIL import Image
from import_riding import OUTPUT, SOURCE, DEST, CATALOG, read

# Left-facing, 128 px, 16 columns. The return half of each loop stays in the source.
ACTIONS = ["ride_horse_rear_w", "ride_horse_mount_w", "ride_horse_dismount_w", "ride_horse_fall_w",
           "ride_wyvern_roar_w", "ride_wyvern_mount_w", "ride_wyvern_dismount_w", "ride_wyvern_fall_w"]


# The job sets share hero's skeleton. Use the west saddle, climbing, stepping,
# and prone poses from their existing wardrobe sheets, aligned to his collar.
SEATED = -1
MOUNT = [0, 16, 96, 97, 98, 99, 193, 194] + [SEATED]*8
DISMOUNT = [SEATED, SEATED, 193, 194, 195, 0, 1, 2, 3, 4, 16, 96, 97, 98, 99, 193]
DRAGON_OFF = [SEATED]*5 + [193, 194, 0, 483, 0, 1, 2, 16, 96, 97, 193]
DOWN = [SEATED]*4 + [418, 419] + [421]*8 + [418, SEATED]


def job_strip(path):
    armor = Image.open(OUTPUT / path.name).convert("RGBA").resize((2048, 4608), 0)
    riding = Image.open(path).convert("RGBA")
    guide = Image.open(SOURCE / "cast/hero/riding_special/outfit.png")
    out = Image.new("RGBA", guide.size)
    for row, sequence in enumerate([[SEATED]*16, MOUNT, DISMOUNT, DOWN,
                                    [SEATED]*16, MOUNT, DRAGON_OFF, DOWN]):
        for i, index in enumerate(sequence):
            if index == SEATED:
                y = (6 if row < 4 else 22)*128
                cell = riding.crop((0, y, 128, y+128))
            else:
                x, y = index % 16 * 128, index // 16 * 128
                cell = armor.crop((x, y, x+128, y+128))
            x, y = i*128, row*128
            mask = guide.crop((x, y, x+128, y+128)).getchannel("A")
            left, top, right, bottom = mask.point(lambda a: 255 if a > 100 else 0).getbbox()
            part = cell.crop(cell.getbbox())
            height = bottom-top+4
            width = min(round(part.width*height/part.height), right-left+12)
            if index == 421:
                width = right-left
            part = part.resize((width, height), 0)
            out.alpha_composite(part, ((left+right-width)//2+x, top-4+y))
    return out


def mount_atlases(root):
    """Validate the entire approved release before replacing any game files."""
    items = read(root / "manifest.json")["items"]
    mounts = sorted(p.stem for kind in ("horse", "wyvern") for p in DEST.glob(kind + "*.webp"))
    expected = {(key, i + (4 if key.startswith("wyvern") else 0)) for key in mounts for i in range(4)}
    if len(items) != len(expected) or {(e["mount"], e["row"]) for e in items} != expected or any(e["qa"] for e in items):
        raise ValueError("Incomplete or unapproved mount release")
    result = {}
    for key in mounts:
        atlas = Image.new("RGBA", (2048, 512))
        for item in (e for e in items if e["mount"] == key):
            action = ACTIONS[item["row"]]
            raw = root / key / action / "raw.png"
            if hashlib.sha256(raw.read_bytes()).hexdigest() != item["source"]:
                raise ValueError(f"Unverified original: {raw}")
            image = Image.open(raw)
            if image.mode != "RGBA" or image.size != (item["size"], item["size"]):
                raise ValueError(f"Invalid original: {raw}")
            image.putalpha(image.getchannel("A").point(lambda a: 255 if a >= 112 else 0))
            for i in range(16):
                frame = grid_cell(image, i).resize((128, 128), 0)
                if not frame.getbbox():
                    raise ValueError(f"Empty frame: {key}/{action}/{i}")
                atlas.paste(frame, (i * 128, item["row"] % 4 * 128))
        result[key] = atlas
    return result


def grid_cell(image, index):
    size = image.width // 4
    x, y = index % 4 * size, index // 4 * size
    return image.crop((x, y, x + size, y + size))


def rider_atlases(root, actor):
    # Replay the approved alignment with the original Gemini head layer.
    hero = actor == "hero"
    prefix = "hero" if hero else "cast"
    source = root / (prefix + "-mount-single-20261221")
    split = root / (prefix + "-mount-split-20261221")
    paths = {a["action"]: a["key"] for a in read(source / "manifest.json")["actions"]} if hero else {}
    layers = {k: Image.new("RGBA", (2048, 1024)) for k in ("original", "head", "outfit")}
    for row, action in enumerate(ACTIONS):
        folder = source / actor / paths.get(action, action)
        head = Image.open(split / action / "head.png" if hero else split / actor / action / "head2k.png")
        strip = Image.open(folder / "strip.png").convert("RGBA")
        alignment = read(folder / "align.json")
        assert len(alignment) == 16 and strip.size == (2816, 176)
        for i, info in enumerate(alignment):
            mask = Image.new("L", (512, 512))
            alpha = grid_cell(head, i).getchannel("A").crop(info["box"])
            mask.paste(alpha.resize(info["size"], 0), info["offset"])
            mask = mask.resize((176, 176), 0).resize((128, 128), 0).point(lambda a: 255 if a else 0)
            tile = strip.crop((176*i, 0, 176*i+176, 176)).resize((128, 128), 0)
            point = (128*i, 128*row)
            layers["original"].paste(tile, point)
            layers["head"].paste(tile, point, mask)
            layers["outfit"].paste(tile, point, mask.point(lambda a: 255-a))
    return layers


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mounts", type=Path, help="Import only mount atlases from a verified release directory")
    parser.add_argument("--riders", type=Path, help="Archived outputs directory with the aligned originals and Gemini layers")
    args = parser.parse_args()
    meta = read(SOURCE / "riding_special.json")
    assert [a["id"] for a in meta["actions"]] == ACTIONS
    media = read(CATALOG)
    records = {item["path"]: item for item in media["files"]}

    def save(key, image):
        path = DEST / ("special_" + key + ".webp")
        image.save(path, lossless=True, method=4)
        if key.startswith("job_"):
            (SOURCE / "jobs" / (key[:-7] + "_riding_special.webp")).write_bytes(path.read_bytes())
        name = path.relative_to(CATALOG.parent).as_posix()
        raw = path.read_bytes()
        records[name] = dict(path=name, sha256=hashlib.sha256(raw).hexdigest(), bytes=len(raw))

    if args.mounts:
        for key, atlas in mount_atlases(args.mounts).items():
            save(key, atlas)
            if key in ("horse", "wyvern"):
                name = "special_" + key + ".webp"
                (SOURCE / "mounts").mkdir(exist_ok=True)
                (SOURCE / "mounts" / name).write_bytes((DEST / name).read_bytes())
    else:
        for actor in meta["actors"]:
            folder = SOURCE / "cast" / actor / "riding_special"
            assert [a["id"] for a in read(folder / "atlas.json")["actions"]] == ACTIONS
            if args.riders:
                for part, image in rider_atlases(args.riders, actor).items():
                    image.save(folder / (part + ".png"))
            for part in ("head", "outfit"):
                layer = Image.open(folder / (part + ".png")).convert("RGBA")
                assert layer.size == (2048, 1024)
                save(actor + "_" + part, layer)
        for path in sorted(DEST.glob("job_*_outfit.webp")):
            save(path.stem, job_strip(path))
    media["files"] = list(records.values())
    CATALOG.write_text(json.dumps(media, ensure_ascii=False, indent=2) + "\n", encoding="utf8")


if __name__ == "__main__":
    main()
