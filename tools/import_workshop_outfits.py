"""Import verified two-layer 64px workshop sheets into outfit-preview and Godot (Pillow, NumPy)."""
import argparse
import json
import shutil
from pathlib import Path
from statistics import median
from tempfile import TemporaryDirectory

from PIL import Image, ImageChops

ROOT = Path(__file__).resolve().parents[1]

PLUGIN = ROOT / "game-archive/game_data/plugins/.projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/outfit-preview"


def read(file):
    return json.loads(file.read_text(encoding="utf-8"))


def write(file, data):
    file.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def neck(head, outfit, flat):
    # Sample the skull, avoiding hair tips. Fallen characters lie with their head to the left.
    if flat:
        head, outfit = (im.transpose(Image.Transpose.ROTATE_270) for im in (head, outfit))
    top = head.getbbox()[1]
    band = head.crop((0, top + 2, 64, top + 10))
    xs = [i % 64 for i, v in enumerate(band.tobytes()) if v]
    x = round(median(xs))
    edges = []
    for u in range(x - 2, x + 3):
        for y in range(top + 9, min(top + 20, 64)):
            if outfit.getpixel((u, y)) and head.getpixel((u, y - 1)):
                edges.append(y)
                break
    y = round(median(edges)) if edges else top + 14
    # The plugin's mask editor and anchors use 256 units even for native 64px frames.
    point = [4 * y, 4 * (63 - x)] if flat else [4 * x, 4 * y]
    return {"head": point, "outfit": point}


def collar(head, outfit, point):
    """Extend the nearest cloth beneath long hair for mixed outfits only."""
    x, y = (v // 4 for v in point)
    patch = Image.new("RGBA", head.size)
    if head.getbbox()[3] <= y + 2:
        return patch
    for u in range(max(0, x - 8), min(64, x + 9)):
        top = max(0, y - 1 + max(0, abs(u - x) - 4) // 2)
        for v in range(top, min(64, y + 15)):
            color = outfit.getpixel((u, v))
            if not color[3]:
                continue
            for t in range(top, v):
                if head.getpixel((u, t)):
                    patch.putpixel((u, t), color)
            break
    return patch


def prepare(root, actor):
    src = root / actor
    release = src / "layers_batch_03/release"
    meta = read(release / "atlas.json")
    assert meta["character"] == actor and meta["cell"] == [64, 64]
    files = {"original": src / f"{actor}_64.png", "head": release / "head.png", "outfit": release / "outfit.png"}
    original, head, outfit = [Image.open(f).convert("RGBA") for f in files.values()]
    assert original.size == head.size == outfit.size == (1024, 2048)
    assert Image.alpha_composite(outfit, head).tobytes() == original.tobytes()
    h, o = head.getchannel("A"), outfit.getchannel("A")
    assert ImageChops.darker(h, o).getbbox() is None
    actions, anchors = [], {}
    underlap = Image.new("RGBA", original.size)
    for key, a in sorted(meta["actions"].items(), key=lambda item: item[1]["row"]):
        row, n = a["row"], a["frames"]
        assert row == len(actions) and 0 < n <= 16
        frames = [row * 16 + i for i in range(n)]
        label = a["title"].removesuffix("（右前镜像）") if key == "run/sw" else a["title"]
        actions.append(dict(id=key.replace("/", "_"), label=label, frames=frames, fps=1000 / a["frame_ms"]))
        for i, frame in enumerate(frames):
            rect = (64*i, 64*row, 64*i+64, 64*row+64)
            parts = h.crop(rect), o.crop(rect)
            assert all(part.getbbox() for part in parts)
            flat = key.endswith("_downed") and i >= 3
            anchors[frame] = neck(*parts, flat)
            if not flat:
                underlap.paste(collar(parts[0], outfit.crop(rect), anchors[frame]["outfit"]), rect)
    assert len(actions) == 32 and len(anchors) == 274
    return actions, anchors, files, underlap


def stage_friend(root, stage):
    # The shared base has three separate source folders and a different run order.
    src = root / "best_friend"
    layers = src / "layers_batch_03"
    keys = read(layers / "keys.json")
    old = read(layers / "release/atlas.json")["actions"]
    layout = read(root / "hero/atlas.json")["actions"]
    assert old.keys() == layout.keys()
    dest = stage / "best_friend"
    release = dest / "layers_batch_03/release"
    release.mkdir(parents=True)
    sheets = {name: Image.new("RGBA", (1024, 2048)) for name in ("original", "head", "outfit")}
    for key, row in layout.items():
        assert all(old[key][k] == row[k] for k in ("frames", "frame_ms"))
        for name, sheet in sheets.items():
            path = (src / keys[key]["folder"] / key / "strip64.png" if name == "original"
                    else layers / "release" / key / (name + ".png"))
            with Image.open(path) as strip:
                assert strip.size == (row["frames"] * 64, 64)
                sheet.paste(strip.convert("RGBA"), (0, row["row"] * 64))
    sheets["original"].save(dest / "best_friend_64.png")
    for name in ("head", "outfit"):
        sheets[name].save(release / (name + ".png"))
    write(release / "atlas.json", dict(character="best_friend", cell=[64, 64], actions=layout))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("outputs", type=Path, nargs="?", default=ROOT.parent / "sprite-action-studio/outputs")
    args = parser.parse_args()
    actors = [actor["id"] for actor in read(PLUGIN / "cast.json")]
    assert len(set(actors)) == len(actors)
    with TemporaryDirectory() as tmp:
        stage_friend(args.outputs, Path(tmp))
        install(args.outputs, Path(tmp), actors)
    from import_outfits import main as sync_game
    sync_game()


def install(root, stage, actors):
    data = {actor: prepare(stage if actor == "best_friend" else root, actor) for actor in actors}
    actions = data["hero"][0]
    assert all(rows == actions for rows, _, _, _ in data.values())
    for actor, (_, anchors, files, underlap) in data.items():
        target = PLUGIN / "cast" / actor / "workshop"
        target.mkdir(parents=True, exist_ok=True)
        for name, file in files.items():
            shutil.copyfile(file, target / (name + ".png"))
        write(target / "anchors.json", anchors)
        underlap.save(target / "underlap.png")
    write(PLUGIN / "workshop.json", {"actors": actors, "actions": actions})
    print(f"Verified {len(data)} actors, {len(actions)} actions, 274 frames each")


if __name__ == "__main__":
    main()
