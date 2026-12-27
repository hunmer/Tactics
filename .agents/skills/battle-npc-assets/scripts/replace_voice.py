"""Preview or apply one approved NPC Ogg take to existing shared banks."""
import argparse
import hashlib
import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[4]


def read(path):
    return json.loads(path.read_bytes())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("clip", type=Path)
    parser.add_argument("--bank", choices=["male", "female", "both"], required=True)
    parser.add_argument("--slot", choices=["attack", "hurt", "death"], required=True)
    parser.add_argument("--apply", action="store_true")
    args = parser.parse_args()
    info = json.loads(subprocess.check_output([
        "ffprobe", "-v", "error", "-show_streams", "-show_format", "-of", "json", args.clip]))
    stream, = info["streams"]
    duration = round(float(info["format"]["duration"]), 3)
    if (info["format"]["format_name"] != "ogg" or stream["codec_name"] != "vorbis"
            or stream["channels"] != 1 or stream["sample_rate"] != "24000" or duration <= 0):
        parser.error("需要 24 kHz 单声道 Ogg Vorbis")
    subprocess.run(["ffmpeg", "-v", "error", "-xerror", "-i", args.clip, "-f", "null", "-"], check=True)
    audio = args.clip.read_bytes()
    sha = hashlib.sha256(audio).hexdigest()
    project = read(ROOT / "gen/audio/character_samples/manifest.json")["project"]
    data = ROOT / "game-archive/game_data"
    pack = data / "projects" / project
    library = data / "assets" / project / "library.json"
    registry = ROOT / "game/assets/audio/voice/voice_registry.json"
    reg = read(registry)
    banks = {"unit_male", "unit_female"} if args.bank == "both" else {"unit_" + args.bank}
    ids = {k: v for k, v in reg["unit_voice_ids"].items() if v in banks}
    index = read(pack / "content/resources.index.json")["entries"]
    writes = {}
    previous = {}
    for bank in sorted(banks):
        key = f"audio/voice/{bank}/{args.slot}.ogg"
        target = pack / "content" / key
        clip = reg["units"][bank]["voices"][args.slot]
        if key not in index or clip["path"] != "res://assets/" + key:
            raise ValueError(f"未登记槽位 {key}")
        previous[bank] = hashlib.sha256(target.read_bytes()).hexdigest()
        writes[target] = audio
        clip["duration_s"] = duration

    def save(path, obj, indent):
        writes[path] = (json.dumps(obj, ensure_ascii=False, indent=indent) + "\n").encode()

    save(registry, reg, 2)
    seen = set()
    snapshots = 0
    for path in [library, *sorted(pack.glob("maps/*/info.json")), *sorted(pack.glob("maps/*/assets-character.json"))]:
        doc = read(path)
        assets = (doc["assets"] if path == library else
                  doc.get("document", doc).get("user_assets", {}).values())
        touched = False
        for asset in assets:
            uid = asset["id"]
            if uid not in ids:
                continue
            bank = ids[uid]
            slot = asset["profile"]["voices"][args.slot]
            if (slot["source_file"] != f"content/audio/voice/{bank}/{args.slot}.ogg"
                    or slot["sha256"] not in (previous[bank], sha)):
                raise ValueError(f"请先核实独立语音或旧快照 {uid} {path}")
            slot.update(sha256=sha, bytes=len(audio), mime="audio/ogg")
            touched = True
            if path == library:
                seen.add(uid)
            else:
                snapshots += 1
        if touched:
            save(path, doc, "\t")
    if not seen or seen != set(ids):
        raise ValueError(f"素材库与注册表不一致 {set(ids) - seen}")
    changed = {p: b for p, b in writes.items() if p.read_bytes() != b}
    print(f"{duration}s SHA256={sha} NPC={len(seen)} snapshots={snapshots} changed={len(changed)}")
    for path, content in changed.items():
        print("apply" if args.apply else "preview", path.relative_to(ROOT))
        if args.apply:
            path.write_bytes(content)


if __name__ == "__main__":
    main()
