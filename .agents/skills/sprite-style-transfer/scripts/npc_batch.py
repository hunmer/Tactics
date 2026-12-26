"""Prepare a transparent Tactics NPC guide or extract its final 1–5 slots."""
import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw


def prepare(args):
    count = len(args.characters)
    if not 1 <= count <= 5 or len(args.refs) != 9 - count:
        raise ValueError("需要 1–5 个目标角色，目标和参照合计 9 人")
    guide = Image.new("RGBA", (1344, 1344))
    draw = ImageDraw.Draw(guide)
    lines = [f"以图1为画风和排版母版，保持前{9-count}人不变。只在{count}个红框中各画一个全身小人。后续图片仅参考服装与身份，禁止直接粘贴。"]
    for i in range(9):
        x, y = i % 3 * 448, i // 3 * 448
        if i < len(args.refs):
            ref = Image.open(args.refs[i]).convert("RGBA")
            if not ref.getbbox() or ref.getchannel("A").getextrema()[0] != 0:
                raise ValueError(f"需要原生像素尺寸的透明参照图 {args.refs[i]}")
            ref = ref.crop(ref.getbbox())
            w, h = ref.size
            if w > 52 or h > 46:
                raise ValueError(f"参照超出格子，请使用游戏原生像素图 {args.refs[i]}")
            guide.paste(ref.resize((w*8, h*8), Image.NEAREST),
                        (x + (28-w//2)*8, y + (48-h)*8))
        else:
            draw.rectangle((x+27, y+62, x+421, y+393), outline=(225, 45, 45, 255), width=3)
            j = i - len(args.refs)
            lines.append(f"第{i//3+1}行第{i%3+1}列对应图{j+2}，{args.characters[j]}")
    lines.append("按图1简化重画，保持同样的像素颗粒、深褐单像素描边、头身比例、低饱和暖色和明暗分块。极简脸，眼睛一两个像素。正面略俯视站立，脚底同行对齐，成人高约格高70%，儿童略矮。输出完整正方形3×3九人精灵表，原生透明RGBA PNG，背景Alpha为零，去掉所有红框，无文字、阴影、网格或棋盘格。")
    guide.save(args.out / "guide.png")
    (args.out / "prompt.txt").write_text("\n".join(lines), encoding="utf-8")
    (args.out / "targets.json").write_text(json.dumps(args.characters, ensure_ascii=False), encoding="utf-8")


def crisp_tile(crop, h):
    # Sample each native pixel on a 9×9 grid without blending adjacent colors.
    bbox = crop.getchannel("A").point(lambda a: 255 if a >= 128 else 0).getbbox()
    if not bbox or bbox[0] == 0 or bbox[1] == 0 or (
            bbox[2] == crop.width or bbox[3] == crop.height):
        raise ValueError("目标为空、背景不透明或轮廓碰到格子边界，请检查原图")
    crop = crop.crop(bbox)
    w = round(crop.width * h / crop.height)
    if not 1 <= w <= 64 or not 1 <= h <= 63:
        raise ValueError("角色超出 64×64，检查道具、残留红框或目标高度")
    samples = np.asarray(crop.resize((w*9, h*9), Image.NEAREST))
    samples = samples.reshape(h, 9, w, 9, 4).transpose(0, 2, 1, 3, 4).reshape(h, w, 81, 4).astype(float)
    valid = samples[..., 3] > 127
    mask = valid.mean(2) > .32
    m = np.pad(mask, 1)
    edge = mask & ~(m[1:-1, :-2] & m[1:-1, 2:] & m[:-2, 1:-1] & m[2:, 1:-1])
    colors = samples[..., :3]
    lum = colors @ np.array([.3, .58, .12])
    order = np.argsort(np.where(valid, lum, 999), axis=2)
    k = np.floor(valid.sum(2) * np.where(edge, .17, .48)).astype(int)
    r, c = np.indices((h, w))
    rgb = colors[r, c, order[r, c, k]]
    rgb[edge] = np.clip(rgb[edge]*.47 + [10, 5, 4], [29, 17, 16], [67, 42, 32])
    rgb[~mask] = 0
    sprite = Image.fromarray(rgb.astype("uint8")).quantize(28, dither=0).convert("RGBA")
    sprite.putalpha(Image.fromarray(mask.astype("uint8")*255))
    tile = Image.new("RGBA", (64, 64))
    tile.paste(sprite, (32-w//2, 63-h))
    return tile


def extract(args):
    targets = args.out / "targets.json"
    if targets.exists():
        count = len(json.loads(targets.read_text(encoding="utf-8")))
        if count not in range(1, 6) or (args.count is not None and args.count != count):
            raise ValueError("提取数量与准备的目标角色数不一致")
        args.count = count
    elif args.count is None:
        args.count = 5  # Legacy full sheets have no targets.json.
    sheet = Image.open(args.input).convert("RGBA")
    if sheet.width != sheet.height:
        raise ValueError("需要正方形 3×3 原图")
    heights = args.heights or [39]*args.count
    if len(heights) != args.count:
        raise ValueError("每个目标须指定一个高度")
    preview = Image.new("RGB", (64*args.count, 64), "#ddd6c6")
    for j, h in enumerate(heights):
        i = 9 - args.count + j
        x, y = i % 3, i // 3
        bounds = [round(v*sheet.width/3) for v in range(4)]
        crop = sheet.crop((bounds[x], bounds[y], bounds[x+1], bounds[y+1]))
        tile = crisp_tile(crop, h)
        tile.save(args.out / f"slot{i+1}.png")
        preview.paste(tile, (64*j, 0), tile)
    preview.resize((preview.width*5, 320), Image.NEAREST).save(args.out / "preview.png")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_subparsers(required=True)
    prep = modes.add_parser("prepare")
    prep.add_argument("--refs", nargs="+", required=True)
    prep.add_argument("--characters", nargs="+", required=True)
    prep.set_defaults(run=prepare)
    cut = modes.add_parser("extract")
    cut.add_argument("--input", required=True)
    cut.add_argument("--count", type=int, choices=range(1, 6), help="自动读取同目录 targets.json，旧批次默认 5")
    cut.add_argument("--heights", type=int, nargs="+")
    cut.set_defaults(run=extract)
    for mode in (prep, cut):
        mode.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    args.run(args)
