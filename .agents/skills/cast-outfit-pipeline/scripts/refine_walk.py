"""Apply per-direction corrections to a six-column, 64px walking sheet."""
import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage


def check(ok, message):
    if not ok:
        raise ValueError(message)


def refine(frames, rule):
    split = rule.get("split_y", 54)
    center = rule.get("center_dx", 0)
    offsets = rule.get("legs_dx", [0] * 6)
    check(0 < split < 63 and len(offsets) == 6, "腰线或六帧偏移配置错误")
    result = []
    for frame, offset in zip(frames, offsets):
        tile = Image.new("RGBA", (64, 64))
        tile.paste(frame.crop((0, 0, 64, split)), (center, 0))
        tile.paste(frame.crop((0, split, 64, 64)), (center + offset, split))
        check(tile.getchannel("A").histogram() == frame.getchannel("A").histogram(), "平移裁边")
        result.append(tile)

    def region(key):
        l, t, r, b = rule[key]
        check(0 <= l < r <= 64 and 0 <= t < b <= split, f"{key} 超出上身区域")
        return l, t, r, b

    if "patch" in rule:
        ref = rule["reference"]
        check(1 <= ref <= 6, "基准帧必须在 1–6 之间")
        box = region("patch")
        patch = result[ref-1].crop(box)
        for tile in result:
            tile.paste(patch, box)
    if "head" in rule:
        heads = [tile.crop(region("head")).tobytes() for tile in result]
        check(len(set(heads)) == 1, "完整头部区域仍有差异，请复查后脑和颈部")
    check(len({tile.tobytes() for tile in result}) == 6, "存在重复步行帧")
    for i, (old, tile) in enumerate(zip(frames, result), 1):
        l, _, r, b = tile.getbbox() or (0, 0, 0, 0)
        check(0 < l < r < 64 and b == 63, f"第 {i} 帧触边或脚底错位")
        def components(image):
            return ndimage.label(np.asarray(image.getchannel("A")) > 0, np.ones((3, 3)))[1]
        check(components(tile) <= components(old), f"第 {i} 帧新增断裂")
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("sheet", type=Path)
    parser.add_argument("config", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    check(args.sheet.resolve() != args.output.resolve(), "请另存结果，避免重复平移")
    sheet = Image.open(args.sheet).convert("RGBA")
    check(sheet.width == 384 and sheet.height % 64 == 0, "需要六列 64px 帧格")
    rules = json.loads(args.config.read_text(encoding="utf8"))
    used = set()
    for action, rule in rules.items():
        y = (rule["row"] - 1) * 64
        check(0 <= y < sheet.height and y not in used, f"{action} 行号无效或重复")
        used.add(y)
        frames = [sheet.crop((x, y, x+64, y+64)) for x in range(0, 384, 64)]
        for i, tile in enumerate(refine(frames, rule)):
            sheet.paste(tile, (i*64, y))
    args.output.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(args.output, format="PNG")


if __name__ == "__main__":
    main()
