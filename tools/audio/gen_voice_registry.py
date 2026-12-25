#!/usr/bin/env python3
"""从战斗语音清单及项目 OGG 生成图鉴语音注册表，校验全部文件后写入。"""
import csv
import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / "game/assets"
SAMPLES = ROOT / "gen/audio/character_samples/manifest.json"
LINES = ROOT / "gen/audio/battle_ja/lines.tsv"


def unit_voices(voice):
    """普通战斗单位只有无词短声，不参与剧情角色台词表校验。"""
    units = {}
    for folder in (voice / "unit_male", voice / "unit_female"):
        clips = {}
        for slot in ("attack", "hurt", "death"):
            path = folder / (slot + ".ogg")
            duration = float(subprocess.check_output([
                "ffprobe", "-v", "error", "-show_entries", "format=duration",
                "-of", "csv=p=0", path]))
            clips[slot] = {
                "path": f"res://assets/audio/voice/{folder.name}/{path.name}",
                "duration_s": round(duration, 3),
            }
        units[folder.name] = {"voices": clips}
    return units


def unit_voice_ids(project):
    """按素材库的实际引用分配共用声线，避免再维护一份性别表。"""
    library = ROOT / "game-archive/game_data/assets" / project / "library.json"
    result = {}
    for asset in json.loads(library.read_text(encoding="utf-8"))["assets"]:
        if not asset["id"].startswith(("unit_", "npc_")) or asset["kind"] != "character":
            continue
        voices = asset["profile"]["voices"]
        bank = Path(voices["attack"]["source_file"]).parent.name
        for slot in ("attack", "hurt", "death"):
            if bank not in ("unit_male", "unit_female") or voices[slot]["source_file"] != f"content/audio/voice/{bank}/{slot}.ogg":
                raise ValueError(f"{asset['id']} 的 {slot} 未引用共用战斗语音")
        result[asset["id"]] = bank
    return result


def main():
    samples = json.loads(SAMPLES.read_text(encoding="utf-8"))
    slots = {entry["id"]: entry["slot"] for entry in samples["voices"]}
    voice = ROOT / "game-archive/game_data/projects" / samples["project"] / "content/audio/voice"
    cast = json.loads((ASSETS / "character_art_registry.json").read_text(encoding="utf-8"))["characters"]
    with LINES.open(encoding="utf-8") as source:
        reader = csv.DictReader(source, delimiter="\t")
        order = reader.fieldnames[1:]
        lines = {row["id"]: row for row in reader}
    for table in ("reactions.tsv", "selection.tsv", "level_up.tsv"):
        with LINES.with_name(table).open(encoding="utf-8") as source:
            reader = csv.DictReader(source, delimiter="\t")
            extra = reader.fieldnames[1:]
            if set(order).intersection(extra):
                raise ValueError("新增语音槽与已有语音重复")
            order.extend(extra)
            for row in reader:
                lines[row["id"]].update(row)
    target = ASSETS / "audio/voice/voice_registry.json"
    previous = json.loads(target.read_text(encoding="utf-8"))["characters"] if target.exists() else {}
    entries = {}
    for character_id, character in cast.items():
        if not character.get("class_id"):
            continue
        asset_id = "char_" + character_id
        base = f"res://assets/audio/voice/{asset_id}/"
        folder = voice / asset_id
        for name in ("sample.ogg", "battle_all.ogg", "reactions_all.ogg"):
            if not (folder / name).is_file():
                raise FileNotFoundError(folder / name)
        clips = {}
        old_clips = previous.get(character["voice_id"], {}).get("voices", {})
        for key in order:
            duration = float(subprocess.check_output([
                "ffprobe", "-v", "error", "-show_entries", "format=duration",
                "-of", "csv=p=0", folder / (key + ".ogg")]))
            clips[key] = {
                "path": base + key + ".ogg",
                "line_ja": lines[asset_id][key],
                **({"line_zh": old_clips[key]["line_zh"]} if "line_zh" in old_clips.get(key, {}) else {}),
                "duration_s": round(duration, 3),
            }
        entries[character["voice_id"]] = {
            "name_cn": character["name_cn"],
            "sample": base + "sample.ogg",
            "sample_slot": slots[asset_id],
            "battle_all": base + "battle_all.ogg",
            "reactions_all": base + "reactions_all.ogg",
            "voices": clips,
        }
    if len(entries) != len(lines):
        raise ValueError("战斗角色和台词表数量不一致或 voice_id 重复")
    registry = {
        "meta": {"language": "ja", "model": "seed-audio-1.5", "emo_order": order},
        "characters": entries,
        "units": unit_voices(voice),
        "unit_voice_ids": unit_voice_ids(samples["project"]),
    }
    target.write_text(json.dumps(registry, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"{len(entries)} characters, {len(registry['unit_voice_ids'])} NPCs, "
          f"{len(entries) * len(order) + 3 * len(registry['units'])} clips")


if __name__ == "__main__":
    main()
