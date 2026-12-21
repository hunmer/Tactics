"""Build one-shot mounted combat strips from the approved riders and in-game skins."""
import argparse
import hashlib
import json
from pathlib import Path
from PIL import Image
from import_riding import OUTPUT, SOURCE, DEST, CATALOG, read

# Left-facing, 64 px, 16 columns. The return half of each loop stays in the source.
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
    armor = Image.open(OUTPUT / path.name).convert("RGBA")
    riding = Image.open(path).convert("RGBA")
    guide = Image.open(SOURCE / "cast/hero/riding_special/outfit.png")
    out = Image.new("RGBA", guide.size)
    for row, sequence in enumerate([[SEATED]*16, MOUNT, DISMOUNT, DOWN,
                                    [SEATED]*16, MOUNT, DRAGON_OFF, DOWN]):
        for i, index in enumerate(sequence):
            if index == SEATED:
                y = (6 if row < 4 else 22)*64
                cell = riding.crop((0, y, 64, y+64))
            else:
                x, y = index % 16 * 64, index // 16 * 64
                cell = armor.crop((x, y, x+64, y+64))
            x, y = i*64, row*64
            mask = guide.crop((x, y, x+64, y+64)).getchannel("A")
            left, top, right, bottom = mask.point(lambda a: 255 if a > 100 else 0).getbbox()
            part = cell.crop(cell.getbbox())
            height = bottom-top+2
            width = min(round(part.width*height/part.height), right-left+6)
            if index == 421:
                width = right-left
            part = part.resize((width, height), 0)
            out.alpha_composite(part, ((left+right-width)//2+x, top-2+y))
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
        folder = root / key
        atlas = Image.open(folder / "atlas.png")
        if atlas.mode != "RGBA" or atlas.size != (1024, 256):
            raise ValueError(f"Invalid atlas: {key}")
        start = 4 if key.startswith("wyvern") else 0
        for row, action in enumerate(ACTIONS[start:start+4]):
            strip = Image.open(folder / action / "strip.png").convert("RGBA")
            y = row * 64
            if strip.size != (1024, 64) or strip.tobytes() != atlas.crop((0, y, 1024, y+64)).tobytes():
                raise ValueError(f"Mismatched strip: {key}/{action}")
            for x in range(0, 1024, 64):
                if not strip.crop((x, 0, x+64, 64)).getchannel("A").getbbox():
                    raise ValueError(f"Empty frame: {key}/{action}/{x//64}")
        result[key] = atlas
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mounts", type=Path, help="Import only mount atlases from a verified release directory")
    args = parser.parse_args()
    meta = read(SOURCE / "riding_special.json")
    assert [a["id"] for a in meta["actions"]] == ACTIONS
    media = read(CATALOG)
    records = {item["path"]: item for item in media["files"]}

    def save(key, image):
        path = DEST / ("special_" + key + ".webp")
        image.save(path, lossless=True, method=4)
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
            for part in ("head", "outfit"):
                layer = Image.open(folder / (part + ".png")).convert("RGBA")
                assert layer.size == (1024, 512)
                save(actor + "_" + part, layer)
        for path in sorted(DEST.glob("job_*_outfit.webp")):
            save(path.stem, job_strip(path))
    media["files"] = list(records.values())
    CATALOG.write_text(json.dumps(media, ensure_ascii=False, indent=2) + "\n", encoding="utf8")


if __name__ == "__main__":
    main()
