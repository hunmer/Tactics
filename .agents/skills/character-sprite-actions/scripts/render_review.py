"""Render a local sprite review site from a trusted workshop export."""
import argparse
import hashlib
import html
import json
from pathlib import Path

templates = Path(__file__).resolve().parents[1] / "templates"
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("folder", type=Path)
parser.add_argument("--out", default="review_site")
args = parser.parse_args()
root = args.folder.resolve()
out = root / args.out
out.mkdir(exist_ok=True, parents=True)


def load(name, default=None):
    file = root / name
    return json.loads(file.read_text(encoding="utf-8-sig")) if file.exists() else default


def embed(obj):
    return json.dumps(obj, ensure_ascii=False).replace("<", r"\u003c")


def source(path):
    folder = (root / path).resolve()
    folder.relative_to(root)
    return folder


def link(path):
    import os
    return Path(os.path.relpath(path, out)).as_posix()


rows = load("candidates.json")
units = load("units.json", {})
compass = load("directions.json", {})
choices = load("selected/manifest.json", [])
selected = {r["id"]: r["choice"] for r in choices}
if len(choices) != len(selected):
    raise ValueError("Duplicate selection id")
labels = dict(idle="待机", walk="步行", run="奔跑", fly="飞行")
views = dict(front="正面", back="背面", left="左侧", se="右前", ne="右后")
data = []
for row in rows:
    uid, key, i = row["unit"], row["key"], row["id"]
    if type(i) is not int or i <= 0:
        raise ValueError("Candidate ids must be positive integers (0 is the original)")
    action, _, direction = key.partition("/")
    folder = source(uid + "/" + key)
    second = (folder / "second.png").exists()
    allowed = "ABCDEF" if second else "ABC"
    if i in selected and selected[i] not in tuple(allowed):
        raise ValueError(f"Invalid choice for {i}")
    for name in ["comparison.gif", "guide.gif", "guide_strip.png", "raw.png"] + [
        k + ext for k in allowed for ext in (".png", ".gif")
    ]:
        if not (folder / name).exists():
            raise FileNotFoundError(folder / name)
    original = root / uid / "source.png"
    data.append(dict(id=i, path=link(folder), unit=html.escape(units.get(uid, uid)),
                     a=html.escape(labels.get(action, action)), r=html.escape(views.get(direction, direction)),
                     original=link(original) if original.exists() else "", done=True,
                     second=second, alt=(folder / "guide_display.png").exists(),
                     mirror=direction in ("left", "se", "ne"), qa=load(folder / "qa.json", [])))
ids = {r["id"] for r in data}
if len(ids) != len(data) or selected.keys() - ids:
    raise ValueError("Duplicate or unknown group id")
for unit in compass.values():
    for directions in unit["actions"].values():
        if set(directions) != {"front", "back", "left", "right", "se", "ne", "sw", "nw"}:
            raise ValueError("Expected all eight compass directions")
        for item in directions.values():
            if item["group"] != 0 and item["group"] not in ids:
                raise ValueError(f"Unknown compass group {item['group']}")
            item["source"] = link(source(item["source"]))
            item["chosen"] = selected.get(item["group"])
if compass:
    page = (templates / "compass.html").read_text(encoding="utf-8")
    (out / "directions.html").write_text(page.replace("__MAP__", embed(compass)), encoding="utf-8")
# New candidate pixels or a new published selection start an independent review.
digest = hashlib.sha256(embed([str(root), rows, selected]).encode()).hexdigest()[:20]
page = (templates / "page.html").read_text(encoding="utf-8")
page = page.replace("__STORAGE_KEY__", embed("sprite-review-" + digest))
page = page.replace("__HIDE_COMPASS__", "" if compass else "hidden")
(out / "index.html").write_text(page.replace("__DATA__", embed(data)).replace("__SELECTED__", embed(selected)), encoding="utf-8")
print(out / "index.html", len(data), len(selected))
