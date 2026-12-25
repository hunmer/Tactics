"""导入工坊骑乘图层并刷新游戏种子包。支持按角色增量入库。"""
import argparse
import hashlib
import json
from pathlib import Path

from PIL import Image, ImageChops

from import_outfits import ROOT, SOURCE, OUTPUT, read

DEST = OUTPUT.parent / "riding"
CATALOG = DEST.parents[1] / "media_manifest.json"
META = ROOT / "game/data/riding_frames.json"
MOUNTS = ("horse", "wyvern")


def import_variants(folder, save):
    """Rebuild skins using the masks and rider motion of the installed riding pack."""
    for kind, numbers in (("horse", ("02", "03", "08", "09")), ("wyvern", ("01", "03", "07", "08"))):
        source = Image.open(DEST / (kind + ".webp")).convert("RGBA").resize((768, 3072), 0)
        for number in numbers:
            key = kind + number
            sheet = Image.open(folder / (key + ".png")).convert("RGBA")
            assert sheet.size == (768, 1024)
            atlas = source.copy()
            for row in range(16):
                strip = sheet.crop((0, row * 64, 768, row * 64 + 64))
                for x in range(0, 768, 64):
                    assert strip.crop((x, 0, x + 64, 64)).getbbox(), (key, row, x)
                y = row * 192
                atlas.paste(strip, (0, y))
                front = source.crop((0, y + 64, 768, y + 128))
                front.putalpha(ImageChops.darker(front.getchannel("A"), strip.getchannel("A")))
                atlas.paste(front, (0, y + 64))
            save(key, atlas)

    # Each row contains the same seated pose following the saddle through twelve frames.
    head = Image.open(DEST / "hero_head.webp").convert("RGBA").resize((768, 2048), 0)
    offsets = []
    for row in range(32):
        y = row * 64
        for x in range(0, 768, 64):
            left, top, right, _ = head.crop((x, y, x + 64, y + 64)).getbbox()
            center = (left + right) // 2
            if x == 0:
                first_x, first_y = center, top
            offsets.append((x + center - first_x, y + top - first_y))
    roles = read(ROOT / "docs/outfit_catalog/hero338/manifest.json")["roles"]
    for role in roles:
        key = "job_" + role["id"]
        poses = Image.open(folder / (key + ".png")).convert("RGBA")
        assert poses.size == (1024, 128)
        layer = Image.new("RGBA", head.size)
        for row in range(32):
            x, y = row % 16 * 64, row // 16 * 64
            pose = poses.crop((x, y, x + 64, y + 64))
            assert pose.getbbox(), (key, row)
            # Extend cloth behind the chin so shorter hairstyles meet the neckline.
            face = head.crop((0, row * 64, 64, row * 64 + 64))
            left, _, right, bottom = face.getbbox()
            center = (left + right) // 2
            for u in range(center - 2, center + 3):
                band = pose.crop((u, 0, u + 1, 64)).getbbox()
                if not band or band[1] > bottom + 6:
                    continue
                top = band[1]
                for v in range(top - 1, max(0, top - 6), -1):
                    if v < bottom - 5 or (v < bottom and not face.getpixel((u, v))[3]):
                        break
                    pose.putpixel((u, v), pose.getpixel((u, top)))
            for col in range(12):
                layer.alpha_composite(pose, offsets[row * 12 + col])
        save(key + "_outfit", layer)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("actors", nargs="*")
    parser.add_argument("--source", type=Path)
    parser.add_argument("--upgrade", type=Path, help="Import archived 64px riding WebPs at double resolution")
    parser.add_argument("--mounts", type=Path)
    parser.add_argument("--variants", type=Path, help="工坊 resources/64px_3h/mounts/variants")
    args = parser.parse_args()
    cast = [item["id"] for item in read(SOURCE / "cast.json")]
    actors = set(read(META)["actors"] if META.exists() else [])
    DEST.mkdir(exist_ok=True)
    media = read(CATALOG)
    records = {entry["path"]: entry for entry in media["files"]}

    def save(key, image):
        path = DEST / (key + ".webp")
        if image.width == 768:
            image = image.resize((1536, image.height * 2), 0)
        assert image.size in ((1536, 4096), (1536, 6144))
        image.save(path, lossless=True, method=3)
        if key in MOUNTS:
            (SOURCE / "mounts").mkdir(exist_ok=True)
            (SOURCE / "mounts" / path.name).write_bytes(path.read_bytes())
        elif key.startswith("job_"):
            (SOURCE / "jobs" / (key[:-7] + "_riding.webp")).write_bytes(path.read_bytes())
        raw = path.read_bytes()
        name = path.relative_to(CATALOG.parent).as_posix()
        records[name] = dict(path=name, sha256=hashlib.sha256(raw).hexdigest(), bytes=len(raw))

    if args.upgrade:
        for path in sorted(args.upgrade.glob("*.webp")):
            if path.stem.startswith(("horse", "wyvern", "job_")):
                save(path.stem, Image.open(path).convert("RGBA"))
    for mount in MOUNTS:
        if args.mounts:
            atlas = Image.open(args.mounts / (mount + ".png")).convert("RGBA")
            assert atlas.size in ((768, 3072), (1536, 6144))
            save(mount, atlas)
        assert (DEST / (mount + ".webp")).exists()
    for actor in args.actors or (sorted(actors) if args.upgrade else [] if args.variants else cast):
        assert actor in cast
        target = SOURCE / "cast" / actor / "riding"
        src = args.source / actor / "release" if args.source else target
        layers = {part: Image.open(src / (part + ".png")).convert("RGBA")
                  for part in ("original", "head", "outfit")}
        original, head, outfit = layers.values()
        assert original.size in ((768, 2048), (1536, 4096))
        assert all(layer.size == original.size for layer in layers.values())
        size = original.width // 12
        assert not ImageChops.multiply(head.getchannel("A"), outfit.getchannel("A")).getbbox()
        assert Image.alpha_composite(outfit, head).tobytes() == original.tobytes()
        for part, layer in layers.items():
            for y in range(0, layer.height, size):
                for x in range(0, layer.width, size):
                    assert layer.crop((x, y, x+size, y+size)).getbbox(), (actor, part, x, y)
            if part != "original":
                save(actor + "_" + part, layer)
        if args.source or size == 64:
            target.mkdir(exist_ok=True)
            for part, layer in layers.items():
                layer.resize((1536, 4096), 0).save(target / (part + ".png"))
        actors.add(actor)
    meta = dict(actors=[a for a in cast if a in actors], columns=12, size=128,
                rows=["horse_walk", "horse_run", "wyvern_idle", "wyvern_fly"],
                horse_idle=dict(suffix="_idle", fps=6, rider_column=0),
                directions=["s", "se", "e", "ne", "n", "nw", "w", "sw"])
    for path in (META, SOURCE / "riding.json"):
        path.write_text(json.dumps(meta, indent=2) + "\n")
    if args.variants:
        import_variants(args.variants, save)
    media["files"] = list(records.values())
    CATALOG.write_text(json.dumps(media, ensure_ascii=False, indent=2) + "\n")


if __name__ == "__main__":
    main()
