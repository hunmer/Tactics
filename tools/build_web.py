"""Build a self-contained, subpath-safe Godot Pages export from an isolated project."""
import argparse
import gzip
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import zipfile

from build_player_pack import REPO, SEED_CONTENT_DIR, read_media_manifest

ROOT = Path(REPO)
WEB = ROOT / "tools/web"
OUTPUT = ROOT / ".tmp/export/web"
# 仅在进入战场时挂载，不占用序章和战前剧情的首载。前两章没有独立敌方曲。
BATTLE_MUSIC = (
    "bgm_battle_player_adv", "bgm_battle_player_dis", "bgm_battle_boss",
    "bgm_result_victory", "bgm_result_defeat",
)


def chapter_media(groups):
    """Group each file by the exact set of chapters that can use it, including cold resumes."""
    base = groups["base"]
    sample = json.loads(base["web_data/sample.json"].read_bytes())
    registry = json.loads((ROOT / "game/assets/character_art_registry.json").read_bytes())
    actors = {row["name_cn"]: key for key, row in registry["characters"].items()}
    jobs = sample["content_snapshot"]["professions"]["professions"]
    cavalry = {job["id"] for job in jobs if job["moveType"] == "cavalry"}
    layers = set()
    actors_by_chapter = {}
    owners = {}

    def need(path, chapter):
        owners.setdefault(path, set()).add(chapter)

    opening = sample["campaign_document"]["opening"]
    tracks = json.loads((ROOT / "game/data/story_tracks.json").read_bytes())
    for story in opening["chapters"]:
        chapter = story["chapter_id"]
        cast = actors_by_chapter.setdefault(chapter, set())
        for scene in story["scenes"]:
            if bgm := scene.get("bgm"):
                need(f"audio/bgm/{tracks.get(bgm, bgm)}.mp3", chapter)
            for line in scene["lines"]:
                speaker = story["speakers"].get(line["speaker"], {})
                for key in ("portrait", "expression_sheet"):
                    if speaker.get(key):
                        cast.add(Path(speaker[key]).stem)
                if line.get("background"):
                    need("web_data/" + opening["backgrounds"][line["background"]], chapter)

    def visit(data, cast):
        if isinstance(data, list):
            for item in data:
                visit(item, cast)
        elif isinstance(data, dict):
            job = data.get("class")
            if job:
                actor = data.get("characterId") or actors.get(data.get("name")) or registry["class_defaults"].get(job)
                if str(data.get("asset_id", "")).startswith("char_"):
                    actor = data["asset_id"][5:]
                if actor:
                    cast.add(actor)
                if job in cavalry or job == "pegasusKnight" or data.get("mountId"):
                    layers.add(data.get("mountId") or ("pegasus" if job == "pegasusKnight" else "horse"))
                    if actor:
                        layers.update((actor + "_head", actor + "_outfit"))
                    if data.get("jobOutfit"):
                        layers.add("job_" + data.get("outfitId", job) + "_outfit")
            for value in data.values():
                visit(value, cast)

    party = set()
    for level in sample["manifest"]["levels"]:
        doc = json.loads(base["web_data/" + level["path"]].read_bytes())
        chapter = sample["battle_packs"][level["id"]].removeprefix("battle_")
        cast = actors_by_chapter[chapter]
        for variant in [doc, *doc.get("difficultyUnits", {}).values()]:
            for field in ("initialRoster", "playerUnits"):
                visit(variant.get(field), party)
            for field in ("enemyUnits", "reinforcements"):
                visit(variant.get(field), cast)
        cast.update(party)

    voices = json.loads((ROOT / "game/assets/audio/voice/voice_registry.json").read_bytes())
    talk = json.loads((ROOT / "game/data/battle_talk.json").read_bytes())
    for chapter, cast in actors_by_chapter.items():
        for actor in cast:
            for folder in ("busts", "expressions", "outfit_sheets"):
                need(f"characters/{folder}/{actor}.webp", chapter)
            voice = registry["characters"][actor].get("voice_id", actor)
            for clip in voices["characters"].get(voice, {}).get("voices", {}).values():
                need(clip["path"].removeprefix("res://assets/"), chapter)
        if chapter == "ch00":
            continue
        lines = []
        for actor in cast.intersection(talk["downed"]):
            dialogue = talk["downed"][actor]
            lines.extend([dialogue["low"], dialogue["death"], *dialogue["responses"]])
        for duel in talk["duels"]:
            if set(duel["pair"]) <= cast:
                lines.extend(duel["lines"])
        for recruit in talk["recruit"]:
            if {recruit["actor"], recruit["target"]} <= cast:
                lines.extend([*recruit["lines"], talk["failure"]])
        for line in lines:
            need(f"audio/voice/battle_talk/{line['clip']}.ogg", chapter)
    media = {path: "cast_" + "_".join(sorted(ids)) for path, ids in owners.items()}
    for track in BATTLE_MUSIC:
        media[f"audio/bgm/{track}.mp3"] = "battle_common"
    return layers, media, voices["units"]


def seed_group(name, riding):
    if name.startswith(("audio/ambience/", "characters/turnarounds/")):
        return None
    if name.startswith("audio/bgm/") and not name.endswith("bgm_menu_main.mp3"):
        return None
    if name.startswith(("characters/busts/", "characters/expressions/", "characters/outfit_sheets/",
                        "backgrounds/", "audio/voice/")):
        return None
    if name.startswith(("terrain/", "buildings/")):
        chapter = re.match(r"(terrain|buildings)/(ch0[12])_", name)
        return "battle_" + chapter[2] if chapter else None
    if name.startswith("characters/riding/"):
        key = Path(name).stem.removeprefix("special_")
        return "battle_common" if key in riding or key.endswith("_arm") else "wardrobe"
    if name.startswith(("characters/outfits/", "bg/battle_", "weapons/", "tiles/")):
        return "battle_common"
    return "base"


def package(directory, site):
    subprocess.run(["node", "game-archive/scripts/web-sample.mjs", directory], cwd=ROOT, check=True)
    groups = {p.name: {f.relative_to(p).as_posix(): f for f in p.rglob("*") if f.is_file()}
              for p in directory.iterdir() if p.is_dir()}
    riding, media, unit_voices = chapter_media(groups)
    for name, path in groups.pop("cast", {}).items():
        groups.setdefault(media[name], {})[name] = path
    files, _ = read_media_manifest()
    for name, path in files:
        group = media.get(str(name)) or seed_group(str(name), riding)
        if group:
            groups.setdefault(group, {})["archive_content/" + str(name)] = path
    for unit in unit_voices.values():
        for clip in unit["voices"].values():
            name = clip["path"].removeprefix("res://assets/")
            groups["battle_common"]["archive_content/" + name] = Path(SEED_CONTENT_DIR, name)
    groups["base"]["archive_content/weapons/catalog.json"] = Path(SEED_CONTENT_DIR, "weapons/catalog.json")
    # 骑战轨迹及持械手臂未列入旧媒体清单，必须与默认骑乘图层同时可用。
    for name in ("weapons/mounted.json", "characters/riding/horse_lance_arm.webp",
                 "characters/riding/horse_sword_arm.webp", "characters/riding/wyvern_lance_arm.webp"):
        groups["battle_common"]["archive_content/" + name] = Path(SEED_CONTENT_DIR, name)
    for name, group in media.items():
        target = name if name.startswith("web_data/") else "archive_content/" + name
        if target not in groups.get(group, {}):
            raise RuntimeError(f"Missing chapter media: {name}")
    packs = {}
    for group in sorted(groups, key=lambda k: k == "base"):
        target = site / (group + ".zip")
        with zipfile.ZipFile(target, "w") as archive:
            for name, path in sorted(groups[group].items()):
                entry = zipfile.ZipInfo(name)
                if name.endswith(".json"):
                    entry.compress_type = zipfile.ZIP_DEFLATED
                archive.writestr(entry, path.read_bytes())
            if group == "base":
                # Web's JS bridge can round large numeric arguments to float32.
                index = {k: dict(v, bytes=str(v["bytes"])) for k, v in packs.items()}
                archive.writestr(zipfile.ZipInfo("web_data/packs.json"), json.dumps(index))
        digest = hashlib.sha256(target.read_bytes()).hexdigest()
        path = target.rename(site / f"{group}-{digest[:16]}.zip")
        packs[group] = dict(file=path.name, bytes=path.stat().st_size, sha256=digest)
    return packs


def stage_project(stage, packs, template, probe):
    shutil.copytree(ROOT / "game", stage, ignore=shutil.ignore_patterns(
        ".godot", ".tmp", "build", "exports", "tests", "tools", "startup.cfg", "breakpoint_mcp"))
    project = stage / "project.godot"
    settings = project.read_text(encoding="utf-8")
    settings = re.sub(r"^(BreakpointRuntimeBridge|Panku|enabled)=.*$", "", settings, flags=re.M)
    settings = settings.replace("[autoload]", '[autoload]\nWebCampaign="*res://scripts/campaign/web_campaign.gd"')
    settings = settings.replace("[rendering]", "[rendering]\nlights_and_shadows/directional_shadow/size=1024")
    # Keep nested scene ownership and unique nodes in hand-authored UI layouts.
    settings += "\n[editor]\nexport/convert_text_resources_to_binary=false\n"
    if probe:
        shutil.copyfile(WEB / "probe.gd", stage / "web_probe.gd")
        settings = settings.replace("[display]", 'WebProbe="*res://web_probe.gd"\n\n[display]')
    for marker in (stage / "assets/markers").glob("*.png.import"):
        marker.write_text(marker.read_text().replace("compress/mode=2", "compress/mode=0"))
    for texture in (stage / "assets/ui/backgrounds").glob("*.png.import"):
        texture.write_text(texture.read_text().replace("compress/mode=0", "compress/mode=1"))
    project.write_text(settings, encoding="utf-8")
    preset = (WEB / "export_presets.cfg").read_text(encoding="utf-8")
    if template:
        preset = preset.replace('custom_template/release=""', f'custom_template/release="{template.resolve().as_posix()}"')
    (stage / "export_presets.cfg").write_text(preset, encoding="utf-8")
    shell = (WEB / "shell.html").read_text(encoding="utf-8").replace("$BASE_PACK", json.dumps(packs["base"]))
    (stage / "web_shell.html").write_text(shell, encoding="utf-8")


def compress_engine(site):
    # Pages does not need to set Content-Encoding. The shell decompresses verified bytes.
    assets = {}
    for ext in ("wasm", "pck"):
        source = site / ("index." + ext)
        compressed = gzip.compress(source.read_bytes(), compresslevel=6, mtime=0)
        digest = hashlib.sha256(compressed).hexdigest()
        target = site / f"{ext}-{digest[:16]}.bin"
        target.write_bytes(compressed)
        assets[source.name] = dict(file=target.name, bytes=len(compressed), sha256=digest)
        source.unlink()
    loader = site / "index.js"
    js = loader.read_text(encoding="utf-8")
    hook = "return fetch(file).then(function (response)"
    attempts = "const DOWNLOAD_ATTEMPTS_MAX = 4;"
    if js.count(hook) != 1 or js.count(attempts) != 1:
        raise RuntimeError("Unexpected Godot Web loader. Check the template version.")
    # The shell retries all transfers. Do not multiply this by the engine's own retry loop.
    js = js.replace(attempts, "const DOWNLOAD_ATTEMPTS_MAX = 1;")
    loader.write_text(js.replace(hook, hook.replace("fetch(file)", "window.fetchWebExport(file)")), encoding="utf-8")
    html = site / "index.html"
    (site / "game.html").write_text(html.read_text(encoding="utf-8").replace("$ENGINE_PACKS", json.dumps(assets)), encoding="utf-8")
    shutil.copyfile(WEB / "landscape.html", html)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
    parser.add_argument("--template", type=Path, help="Optional matching web_nothreads_release.zip")
    parser.add_argument("--probe", action="store_true", help="Build isolated browser test site")
    args = parser.parse_args()
    output = OUTPUT.with_name("web-probe") if args.probe else OUTPUT
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=ROOT / ".tmp") as tmp:
        stage, site = Path(tmp, "game"), Path(tmp, "site")
        site.mkdir()
        packs = package(Path(tmp, "sample"), site)
        stage_project(stage, packs, args.template, args.probe)
        cmd = [args.godot, "--headless", "--path", stage]
        # The pixel theme needs the imported font. Enable it after the clean import.
        project = stage / "project.godot"
        settings = project.read_text(encoding="utf-8")
        project.write_text(re.sub(r"^theme/custom=.*$", "", settings, flags=re.M), encoding="utf-8")
        subprocess.run([*cmd, "--import"], check=True)
        project.write_text(settings, encoding="utf-8")
        subprocess.run([*cmd, "--export-release", "Web Sample", site / "index.html"], check=True)
        for ext in ("html", "js", "pck", "wasm"):
            if not (site / ("index." + ext)).stat().st_size:
                raise RuntimeError(f"Empty export: {ext}")
        compress_engine(site)
        (site / "manifest.json").write_text(json.dumps(packs, indent=2), encoding="utf-8")
        (site / ".nojekyll").touch()
        if sum(p.stat().st_size for p in site.rglob("*") if p.is_file()) > 1_000_000_000:
            raise RuntimeError("Exceeds GitHub Pages site size limit")
        if output.exists():
            output.rename(Path(tmp, "previous"))
        site.rename(output)
    print("Web sample:", output)


if __name__ == "__main__":
    main()
