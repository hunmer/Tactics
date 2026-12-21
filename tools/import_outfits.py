"""uv run --with pillow --with numpy --with scipy tools/import_outfits.py — 从预览插件提取 64px 独立图层。"""
import hashlib
import json
from pathlib import Path
from PIL import Image, ImageChops

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "game-archive/game_data"
PROJECT = "2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a"
SOURCE = DATA / "plugins/.projects" / PROJECT / "outfit-preview"
OUTPUT = DATA / "projects" / PROJECT / "content/characters/outfits"
# 工坊每行一个动作。末尾仅保留工坊尚未提供的独立武器轨道。
WEAPONS = ("sword_slash", "greatsword_cleave", "axe_sweep", "dagger_stab")
SIZE = (1024, 64 * (32 + len(WEAPONS)))
ROWS = ("diag_se_hurt", "attack_left", "walk_front", "walk_sw", "diag_se_downed",
        "use_item", "walk_back", "run_front", "run_sw", "run_back", "idle_front", "idle_sw", "idle_back")


def read(path):
    return json.loads(path.read_text(encoding="utf8"))


def cell(index, columns=16):
    return index % columns * 64, index // columns * 64


def tile(image, index):
    x, y = cell(index)
    return image.crop((x, y, x + 64, y + 64))


def update_media():
    content = OUTPUT.parents[1]
    catalog = content / "media_manifest.json"
    media = read(catalog)
    listed = {entry["path"] for entry in media["files"]}
    for file in sorted(OUTPUT.glob("job_*.webp")):
        name = file.relative_to(content).as_posix()
        if name not in listed:
            media["files"].append(dict(path=name))
    for entry in media["files"]:
        if entry["path"].startswith(("characters/outfits/", "characters/outfit_sheets/")):
            raw = (content / entry["path"]).read_bytes()
            entry.update(sha256=hashlib.sha256(raw).hexdigest(), bytes=len(raw))
    catalog.write_text(json.dumps(media, ensure_ascii=False, indent=2) + "\n")


def outfit_sheet(actor, meta, entry):
    """用当前换装图层生成动画编辑器和旧六列接口需要的兼容帧。"""
    import numpy as np
    from scipy.ndimage import distance_transform_edt

    path = OUTPUT.parent / "outfit_sheets" / (actor + ".webp")
    path.parent.mkdir(exist_ok=True)
    info = meta["actors"][actor]
    frames = {k: list(range(start, start + n)) for k, (start, n) in meta["actions"].items()}
    head, outfit, front = [Image.open(OUTPUT / f"{actor}_{part}.webp").convert("RGBA")
                           for part in ("head", "outfit", "front")]
    original = Image.new("RGBA", SIZE)
    for indices in frames.values():
        for index in indices:
            source = info["swaps"].get(str(index), index)
            a, b = info["anchors"][source], info["anchors"][index]
            shift = tuple(int(np.sign(d)) * ((abs(d) + 2) // 4)
                          for d in (b[2] - a[0], b[3] - a[1]))
            merged = tile(outfit, index)
            merged.alpha_composite(tile(head, source), shift)
            merged.alpha_composite(tile(front, index))
            assert merged.getbbox(), (actor, index)
            original.paste(merged, cell(index))
    sheet = Image.new("RGBA", (384, 1600))
    for row, action in enumerate(ROWS):
        indices = frames[action]
        if row == 4:
            indices = indices[-3:]
        elif row == 6:
            indices = indices[:3]
        for col, index in enumerate(indices[:6]):
            sheet.paste(tile(original, index), (col * 64, row * 64))
    diagonal = []
    for direction in ("se", "ne"):
        diagonal.extend(frames["idle_" + direction][:4] + frames["run_" + direction]
                        + frames[f"diag_{direction}_hurt"] + frames[f"diag_{direction}_downed"])
    assert len(diagonal) == 50
    for i, index in enumerate(diagonal):
        sheet.paste(tile(original, index), cell(13 * 6 + i, 6))
    for i, index in enumerate(frames["sword_slash"]):
        sheet.paste(tile(original, index), cell(132 + i, 6))
    sheet.save(path, lossless=True, method=2)
    entry.update(source_file="content/characters/outfit_sheets/" + path.name, height=sheet.height)
    entry["animation"]["actions"]["attack"] = dict(frames=list(range(132, 148)), fps=24)
    normal = entry.get("normal_map")
    if normal and normal.get("source_file"):
        pixels = np.array(sheet)
        for y in range(0, sheet.height, 64):
            for x in range(0, sheet.width, 64):
                block = pixels[y:y+64, x:x+64]
                dy, dx = np.gradient(distance_transform_edt(block[:, :, 3] > 0))
                vectors = np.stack((-dx, dy, np.ones_like(dx)), axis=-1)
                block[:, :, :3] = np.rint(128 + 127 * vectors / np.linalg.norm(vectors, axis=-1, keepdims=True))
        target = DATA / "projects" / PROJECT / normal["source_file"]
        if normal.get("source", "").startswith("LibTV"):
            prior = np.asarray(Image.open(target).convert("RGBA"))
            if prior.shape == pixels.shape:
                covered = prior[:, :, 3] > 0
                pixels[covered, :3] = prior[covered, :3]
        Image.fromarray(pixels).save(target, lossless=True, method=2)
        raw = target.read_bytes()
        normal.update(sha256=hashlib.sha256(raw).hexdigest(), bytes=len(raw), height=sheet.height)
    raw = path.read_bytes()
    return dict(sha256=hashlib.sha256(raw).hexdigest(), bytes=len(raw))


def import_jobs(actions, jobs=None):
    """Unpack the approved compact pages into the game's sparse, 16-column rows."""
    folder = ROOT / "docs/outfit_catalog/hero338"
    catalog = read(folder / "manifest.json")
    indices = catalog["runtimeIndices"]
    assert catalog["base"] == "hero" and len(catalog["clips"]) == len(actions) == 36
    for clip in catalog["clips"]:
        start, count = actions[clip["id"]]
        assert [indices[p][n] for p, n in clip["frames"]] == list(range(start, start + count))
    mask = Image.open(OUTPUT / "hero_front.webp").convert("RGBA").getchannel("A")
    for role in catalog["roles"]:
        job = role["id"]
        if jobs and job not in jobs:
            continue
        suit = Image.new("RGBA", SIZE)
        for page, frames in enumerate(indices, 1):
            image = Image.open(folder / role["directory"] / f"outfit{page}.png").convert("RGBA")
            assert image.size == (1024, 768)
            for i, target in enumerate(frames):
                cloth = tile(image, i)
                assert cloth.getbbox(), (job, target)
                suit.paste(cloth, cell(target))
        front = suit.copy()
        front.putalpha(ImageChops.darker(suit.getchannel("A"), mask))
        for part, image in (("outfit", suit), ("front", front)):
            image.save(OUTPUT / f"job_{job}_{part}.webp", lossless=True, method=3)


def main(jobs=None):
    meta = ROOT / "game/data/outfit_frames.json"
    old = read(meta)
    workshop = read(SOURCE / "workshop.json")
    frames = {a["id"]: a["frames"] for a in workshop["actions"]}
    registry = ROOT / "game/assets/character_art_registry.json"
    art = read(registry)
    library = DATA / "assets" / PROJECT / "library.json"
    assets = read(library)
    chars = {a["id"]: a for a in assets["assets"] if a["kind"] == "character"}
    assert set(workshop["actors"]) == art["characters"].keys() == old["actors"].keys()
    assert len(frames) == 32 and sum(map(len, frames.values())) == 274
    actions = {}
    for row, (name, indices) in enumerate(frames.items()):
        assert indices == list(range(row * 16, row * 16 + len(indices)))
        actions[name] = [indices[0], len(indices)]
    remap = {}
    for row, name in enumerate(WEAPONS, len(frames)):
        start, count = old["actions"][name]
        assert count == 16
        actions[name] = [row * 16, count]
        remap.update({start + i: row * 16 + i for i in range(count)})

    def save(name, layer):
        path = OUTPUT / (name + ".webp")
        prior = Image.open(path).convert("RGBA")
        for src, dst in remap.items():
            layer.paste(tile(prior, src), cell(dst))
        layer.save(path, lossless=True, method=2)

    actors = {}
    for actor in workshop["actors"]:
        folder = SOURCE / "cast" / actor / "workshop"
        anchors = read(folder / "anchors.json")
        prior = old["actors"][actor]
        points = [[] for _ in range(SIZE[1] // 64 * 16)]
        for key, pair in anchors.items():
            points[int(key)] = pair["head"] + pair["outfit"]
        for src, dst in remap.items():
            points[dst] = prior["anchors"][src]
        swaps = {str(remap[int(k)]): remap[v] for k, v in prior["swaps"].items() if int(k) in remap}
        actors[actor] = dict(anchors=points, swaps=swaps, poses={})
        layers = {}
        for part, source in (("head", "head"), ("outfit", "outfit"), ("fill", "underlap"), ("front", None)):
            layer = Image.new("RGBA", SIZE)
            if source:
                layer.paste(Image.open(folder / (source + ".png")).convert("RGBA"))
            layers[part] = layer
            save(actor + "_" + part, layer)
        info = outfit_sheet(actor, dict(actions=actions, actors=actors), chars["char_" + actor])
        art["characters"][actor]["sha256"] = info["sha256"]
        entry = chars["char_" + actor]
        entry.update(info)
        entry["animation"]["actions"]["downed"]["frames"] = [24]
        print(actor, flush=True)
    import_jobs(actions, jobs)
    meta.write_text(json.dumps(dict(actions=actions, actors=actors), separators=(',', ':')) + "\n")
    registry.write_text(json.dumps(art, ensure_ascii=False, indent=2) + "\n")
    library.write_text(json.dumps(assets, ensure_ascii=False, indent="\t") + "\n")
    update_media()


if __name__ == "__main__":
    main()
