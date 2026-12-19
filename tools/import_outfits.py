"""uv run --with pillow tools/import_outfits.py — 从预览插件提取 64px 独立图层。"""
import hashlib
import json
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "game-archive/game_data"
PROJECT = "2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a"
SOURCE = DATA / "plugins/.projects" / PROJECT / "outfit-preview"
OUTPUT = DATA / "projects" / PROJECT / "content/characters/outfits"
SIZE = (16 * 64, 18 * 64)


def read(path):
    return json.loads(path.read_text(encoding="utf8"))


def extract(folder, name, columns):
    with Image.open(folder / (name + ".png")) as src:
        scale = src.width // columns
        assert scale in (64, 256)
        return src.convert("RGBA").resize((64 * columns, src.height * 64 // scale),
                                          Image.Resampling.NEAREST)


def cell(index, columns=16):
    return index % columns * 64, index // columns * 64


def update_media():
    content = OUTPUT.parents[1]
    catalog = content / "media_manifest.json"
    media = read(catalog)
    media["files"] = [r for r in media["files"] if not r["path"].startswith("characters/outfits/")]
    for path in sorted(OUTPUT.glob("*.webp")):
        raw = path.read_bytes()
        media["files"].append(dict(path=path.relative_to(content).as_posix(),
                                   sha256=hashlib.sha256(raw).hexdigest(), bytes=len(raw)))
    catalog.write_text(json.dumps(media, ensure_ascii=False, indent=2) + "\n", encoding="utf8")


def main():
    OUTPUT.mkdir(exist_ok=True)
    masks = read(SOURCE / "masks.json")
    assert not masks["edits"], "新增画笔遮罩需同步导入逻辑"
    registry = read(ROOT / "game/assets/character_art_registry.json")
    actors = {"best_friend": SOURCE}
    actors.update({c["id"]: SOURCE / "cast" / c["id"] for c in read(SOURCE / "cast.json")})
    assert actors.keys() == registry["characters"].keys()
    manifest = {"actions": {}, "actors": {}}
    batches = ["idle", "walk_run"] + sorted(p.name for p in SOURCE.glob("batch_*"))
    for actor, root in actors.items():
        layers = {k: Image.new("RGBA", SIZE) for k in ("head", "outfit", "fill", "front")}
        anchors, swaps, poses = [], {}, {}
        for batch in batches:
            folder = root / batch
            data = read(folder / "layers.json")
            cols = data["columns"]
            images = {k: extract(folder, k, cols) for k in ("face", "hair", "outfit")}
            if (folder / "underlap.png").exists():
                images["fill"] = extract(folder, "underlap", cols)
            images["face"].alpha_composite(images.pop("hair"))
            images["head"] = images.pop("face")
            indices = {}
            for action in data["actions"]:
                spec = [len(anchors) + len(indices), len(action["frames"])]
                assert manifest["actions"].setdefault(action["id"], spec) == spec
                for frame in action["frames"]:
                    indices[frame] = len(anchors) + len(indices)
            for frame, index in indices.items():
                x, y = cell(frame, cols)
                key = str(frame)
                a = data["anchors"][key]
                anchors.append(a["head"] + a["outfit"])
                if key in data.get("poses", {}):
                    pose = data["poses"][key]
                    poses[index] = [indices[pose["reference"]], indices[pose["upright"]]]
                rule = masks["overrides"].get(f"{actor}/{batch}/{frame}",
                                               masks["frames"].get(batch, {}).get(key, {}))
                if "head" in rule:
                    swaps[index] = indices[rule["head"]]
                for name, image in images.items():
                    tile = image.crop((x, y, x + 64, y + 64))
                    if name == "outfit":
                        assert tile.getbbox(), (actor, batch, frame)
                    if name == "outfit" and rule:
                        mask = Image.new("1", (64, 64))
                        for poly in rule.get("front", masks["shapes"].get(rule.get("shape"), [])):
                            ImageDraw.Draw(mask).polygon([(v + a["outfit"][i % 2]) / 4
                                                        for i, v in enumerate(poly)], fill=1)
                        layers["front"].paste(tile, cell(index), mask)
                        tile.paste((0, 0, 0, 0), (0, 0, 64, 64), mask)
                    layers[name].paste(tile, cell(index))
        assert len(anchors) == 284
        manifest["actors"][actor] = dict(anchors=anchors, swaps=swaps, poses=poses)
        for name, layer in layers.items():
            layer.save(OUTPUT / f"{actor}_{name}.webp", lossless=True, method=2)
    update_media()
    (ROOT / "game/data/outfit_frames.json").write_text(json.dumps(manifest, separators=(',', ':')) + "\n")


if __name__ == "__main__":
    main()
