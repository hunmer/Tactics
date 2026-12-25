"""Review, split or verify a 4x4 mounted action. Requires Pillow."""
import argparse
from pathlib import Path

from PIL import Image, ImageChops


def load(path, columns=1):
    with Image.open(path) as source:
        if source.width != columns * source.height or source.height % 4:
            raise ValueError(f"{path} 应为 {columns} 张等大方图横排，每张 4×4 格")
        if "A" not in source.getbands() and "transparency" not in source.info:
            raise ValueError(f"{path} 缺少透明通道")
        return source.convert("RGBA")


def cells(sheet, name):
    size = sheet.width // 4
    for i in range(16):
        x, y = i % 4 * size, i // 4 * size
        frame = sheet.crop((x, y, x + size, y + size))
        alpha = frame.getchannel("A")
        if not alpha.getbbox() or alpha.getextrema()[0] != 0:
            raise ValueError(f"{name} 第 {i+1} 格为空或背景未透明")
        box = alpha.point(lambda a: 255 if a > 64 else 0).getbbox()
        if not box:
            raise ValueError(f"{name} 第 {i+1} 格仅有透明噪点")
        if min(box[:2]) == 0 or max(box[2:]) == size:
            print(f"警告：{name} 第 {i+1} 格触边，请检查相邻帧")
        yield frame


def review(sheet, out, fps):
    frames = []
    for cell in cells(sheet, "原稿"):
        bg = Image.new("RGB", cell.size, "#d6dce3")
        bg.paste(cell, mask=cell.getchannel("A"))
        bg.thumbnail((320, 320), Image.Resampling.NEAREST)
        frames.append(bg)
    frames[0].save(out / "review.gif", save_all=True, append_images=frames[1:],
                   loop=0, duration=round(1000 / fps))


def split(path, names, out):
    panel = load(path, len(names))
    side = panel.height
    for i, name in enumerate(names):
        sheet = panel.crop((i * side, 0, (i + 1) * side, side))
        list(cells(sheet, name))
        sheet.save(out / f"{name}.png")


def verify(source, folder, names, out):
    merged = Image.new("RGBA", source.size)
    strips = {}
    for name in names:
        layer = load(folder / f"{name}.png")
        if layer.size != source.size:
            raise ValueError(f"{name} 与审核稿尺寸不一致，先按整格校准")
        merged.alpha_composite(layer)
        strip = Image.new("RGBA", (2048, 128))
        for i, cell in enumerate(cells(layer, name)):
            strip.paste(cell.resize((128, 128), Image.Resampling.LANCZOS), (i * 128, 0))
        strips[name] = strip
    diff = ImageChops.difference(merged, source)
    r, g, b, alpha = diff.split()
    rgb = ImageChops.lighter(r, ImageChops.lighter(g, b))
    visible = source.getchannel("A").point(lambda a: 255 if a else 0)
    errors = ImageChops.lighter(alpha, ImageChops.multiply(rgb, visible))
    if errors.getbbox():
        errors.point(lambda a: 255 if a else 0).save(out / "diff.png")
        size = source.width // 4
        bad = [i + 1 for i in range(16) if errors.crop((
            i % 4 * size, i // 4 * size, (i % 4 + 1) * size, (i // 4 + 1) * size
        )).getbbox()]
        raise ValueError(f"合成差异帧 {bad}，查看 {out / 'diff.png'}")
    for name, strip in strips.items():
        strip.save(out / f"{name}.webp", lossless=True, exact=True)
    print("16 帧透明度与可见 RGB 全部一致，已输出 2048×128 帧条")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=["review", "split", "verify"])
    parser.add_argument("image", type=Path, help="审核原稿，split 模式传 Gemini 横排图")
    parser.add_argument("--out", type=Path, required=True, help="新目录，避免覆盖原稿")
    parser.add_argument("--layers", type=Path, help="verify 模式的同尺寸 PNG 图层目录")
    parser.add_argument("--unarmed", action="store_true", help="无武器的双层动作")
    parser.add_argument("--fps", type=int, default=12)
    args = parser.parse_args()
    if args.mode == "verify" and not args.layers:
        parser.error("verify 需要 --layers")
    if not 1 <= args.fps <= 60:
        parser.error("fps 应在 1 到 60 之间")
    names = ["rider", "mount"] + ([] if args.unarmed else ["weapon"])
    try:
        args.out.mkdir(parents=True, exist_ok=False)
        if args.mode == "split":
            split(args.image, names, args.out)
        elif args.mode == "review":
            review(load(args.image), args.out, args.fps)
        else:
            names[0], names[1] = names[1], names[0]
            verify(load(args.image), args.layers, names, args.out)
    except (OSError, ValueError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
