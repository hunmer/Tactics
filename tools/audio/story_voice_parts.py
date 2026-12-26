"""日语分段配音清单。例：python3 tools/audio/story_voice_parts.py ch05_call_01 pegasus "待って、{hero}！"

用同一说话人的音色按 ssml 录制正文，在标记的停顿处切开，或按 clips 逐段录制。
姓名单独录制，同一说话人可复用。文件相对于项目 content/，将 voice_ja_parts
写在对应台词上，保留原 voice_ja 作缺段回退。没有姓名标记的旧句无需处理。
"""
import argparse
import json
import re
from pathlib import Path
from xml.sax.saxutils import escape

NAMES = Path(__file__).resolve().parents[2] / "game/config/character_names.json"


def plan(line_id, speaker, text):
    for key in (line_id, speaker):
        if not re.fullmatch(r"[a-zA-Z0-9_-]+", key):
            raise ValueError(f"非法编号 {key}")
    names = json.loads(NAMES.read_text(encoding="utf-8"))
    root = "audio/voice/story_ja/"
    parts, clips, ssml = [], {}, []
    for index, token in enumerate(re.split(r"([{][^{}]+[}])", text)):
        if index % 2:
            key = token[1:-1]
            if key not in names:
                raise ValueError(f"未登记的角色 {key}")
            ssml.append('<break time="800ms"/>')
            path = f"{root}name_{speaker}_{key}.ogg"
            clips[path] = names[key]["ja"]
        else:
            if "{" in token or "}" in token:
                raise ValueError("姓名占位符格式错误")
            ssml.append(escape(token))
            if not any(c.isalnum() for c in token):
                continue
            path = f"{root}{line_id}_{speaker}_part{index // 2:02}.ogg"
            clips[path] = token.strip()
        parts.append(path)
    if len(ssml) == 1:
        raise ValueError("无姓名占位符，请沿用整句配音")
    return dict(speaker=speaker, ssml="<speak>" + "".join(ssml) + "</speak>",
                clips=clips, voice_ja_parts=parts)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for field in ("line_id", "speaker", "text"):
        parser.add_argument(field)
    print(json.dumps(plan(**vars(parser.parse_args())), ensure_ascii=False, indent=2))
