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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("actors", nargs="*")
    parser.add_argument("--source", type=Path)
    parser.add_argument("--mounts", type=Path)
    args = parser.parse_args()
    cast = [item["id"] for item in read(SOURCE / "cast.json")]
    actors = set(read(META)["actors"] if META.exists() else [])
    DEST.mkdir(exist_ok=True)
    media = read(CATALOG)
    records = {entry["path"]: entry for entry in media["files"]}

    def save(key, image):
        path = DEST / (key + ".webp")
        image.save(path, lossless=True, method=3)
        raw = path.read_bytes()
        name = path.relative_to(CATALOG.parent).as_posix()
        records[name] = dict(path=name, sha256=hashlib.sha256(raw).hexdigest(), bytes=len(raw))

    for mount in MOUNTS:
        if args.mounts:
            atlas = Image.open(args.mounts / (mount + ".png")).convert("RGBA")
            assert atlas.size == (768, 3072)
            save(mount, atlas)
            (SOURCE / "mounts").mkdir(exist_ok=True)
            name = mount + ".webp"
            (SOURCE / "mounts" / name).write_bytes((DEST / name).read_bytes())
        assert (DEST / (mount + ".webp")).exists()
    for actor in args.actors or cast:
        assert actor in cast
        target = SOURCE / "cast" / actor / "riding"
        src = args.source / actor / "release" if args.source else target
        layers = {part: Image.open(src / (part + ".png")).convert("RGBA")
                  for part in ("original", "head", "outfit")}
        original, head, outfit = layers.values()
        assert all(layer.size == (768, 2048) for layer in layers.values())
        assert not ImageChops.multiply(head.getchannel("A"), outfit.getchannel("A")).getbbox()
        assert Image.alpha_composite(outfit, head).tobytes() == original.tobytes()
        for part, layer in layers.items():
            for y in range(0, layer.height, 64):
                for x in range(0, layer.width, 64):
                    assert layer.crop((x, y, x+64, y+64)).getbbox(), (actor, part, x, y)
            if part != "original":
                save(actor + "_" + part, layer)
        if args.source:
            target.mkdir(exist_ok=True)
            for part, layer in layers.items():
                layer.save(target / (part + ".png"))
        actors.add(actor)
    meta = dict(actors=[a for a in cast if a in actors], columns=12, size=64,
                rows=["horse_walk", "horse_run", "wyvern_idle", "wyvern_fly"],
                directions=["s", "se", "e", "ne", "n", "nw", "w", "sw"])
    for path in (META, SOURCE / "riding.json"):
        path.write_text(json.dumps(meta, indent=2) + "\n")
    media["files"] = list(records.values())
    CATALOG.write_text(json.dumps(media, ensure_ascii=False, indent=2) + "\n")


if __name__ == "__main__":
    main()
