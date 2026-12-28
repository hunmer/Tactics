"""Prepare a D1 item sheet or split the native transparent result."""
import argparse
from pathlib import Path
from PIL import Image, ImageDraw

COLS, ROWS, REF_ROWS = 9, 5, 2
MAX_ITEMS = COLS * (ROWS - REF_ROWS)


def prepare(source, names, out):
    sheet = Image.new("RGB", (1440, 810), "#fbfaf6")
    draw = ImageDraw.Draw(sheet)
    for i, ref in enumerate(source):
        ref = ref.copy()
        ref.thumbnail((146, 146))
        sheet.paste(ref, (160*(i%COLS) + (160-ref.width)//2, 162*(i//COLS) + (162-ref.height)//2))
    lines = ["编辑此图，输出严格9列×5行物品图标表。前两行18件为画风参照，位置和造型保留。下方每个红框内画一件指定物品，从左到右逐格填充，禁止合并、换序或重复。未标框的空位留透明。"]
    for i in range(len(names)):
        x, y = (i%COLS)*160, (REF_ROWS+i//COLS)*162
        draw.rectangle((x+10, y+11, x+149, y+150), outline="#ee4141", width=2)
    for i in range(0, len(names), COLS):
        lines.append(f"第{i//COLS+REF_ROWS+1}行：" + "、".join(names[i:i+COLS]) + "。")
    lines.append("统一为前两行的中世纪复古手绘风，深褐墨线，外粗内细，低饱和色，简洁平涂，少量高光，无繁复细节。每件居中最大边占格宽70%，长武器倾斜完整放入格内。去掉全部红框和投影，背景完全透明Alpha=0，物品内部不透明，原生RGBA PNG，无网格、文字、数字、棋盘格。")
    sheet.save(out/"guide.png")
    (out/"prompt.txt").write_text("\n".join(lines), encoding="utf-8")


def d1_refs(path):
    img = Image.open(path).convert("RGB").resize((640, 640))
    refs = [img.crop((x-88, y-88, x+88, y+88))
            for y in (128, 320, 507) for x in (138, 320, 497)]
    strip = Image.open(Path(__file__).resolve().parents[1]/'references/row2.png').convert('RGBA')
    side = strip.height
    if strip.width != COLS * side:
        raise ValueError('第二行需为九个等宽正方格')
    for i in range(COLS):
        tile = strip.crop((i*side, 0, (i+1)*side, side))
        ref = Image.new('RGB', tile.size, '#fbfaf6')
        ref.paste(tile, mask=tile.getchannel('A'))
        refs.append(ref)
    return refs


def split(path, names, out, skip=()):
    image = Image.open(path)
    if image.mode != "RGBA" or image.getchannel("A").getextrema()[0] != 0:
        raise ValueError("原图没有透明背景")
    slots = out/"slots"
    slots.mkdir(exist_ok=True)
    preview = Image.new("RGB", (144*COLS, 144*((len(names)+8)//9)), "#394054")
    warnings = []
    # The model shifts whole rows. Split at the nearest transparent gutters.
    alpha_mask = image.getchannel("A").point(lambda a: 255 if a > 8 else 0)
    occupied = alpha_mask.getprojection()[1]
    height = image.height / ROWS
    cuts = [0]
    for r in range(1, ROWS):
        center = round(height*r)
        radius = round(height*.35)
        gap = [y for y in range(center-radius, center+radius) if not occupied[y]]
        cuts.append(gap[len(gap)//2] if gap else center)
    cuts.append(image.height)
    size = max(round(height), round(image.width/COLS))
    columns = []
    for row in range((len(names)+COLS-1)//COLS):
        r = row + REF_ROWS
        mask = alpha_mask.crop((0, cuts[r], image.width, cuts[r+1]))
        occupied_x = mask.getprojection()[0]
        spans = []
        for x, visible in enumerate(occupied_x):
            if visible:
                if not spans or x-spans[-1][1] > size*.02:
                    spans.append([x, x])
                spans[-1][1] = x
        spans = [s for s in spans if s[1]-s[0] > size*.05]
        edges = [0] + [(a[1]+b[0])//2 for a,b in zip(spans,spans[1:])] + [image.width]
        pairs = [(a,b) for j,(a,b) in enumerate(zip(edges,edges[1:]),1)
                 if f"{r+1}:{j}" not in skip]
        expected = min(COLS, len(names)-row*COLS)
        if len(pairs) != expected:
            raise ValueError(f"第{r+1}行检测到{len(pairs)}件，预期{expected}件，请核对原图")
        columns.append(pairs)
    for i, name in enumerate(names):
        row, col = divmod(i, COLS)
        left, right = columns[row][col]
        tile = image.crop((left, cuts[row+REF_ROWS], right, cuts[row+REF_ROWS+1]))
        alpha = tile.getchannel("A")
        box = alpha.point(lambda a: 255 if a >= 128 else 0).getbbox()
        if not box or min(box[:2]) == 0 or box[2] == tile.width or box[3] == tile.height:
            warnings.append((i+1, name))
        elif max(box[2]-box[0], box[3]-box[1]) <= size-8:
            icon = tile.crop((box[0]-4, box[1]-4, box[2]+4, box[3]+4))
            tile = Image.new("RGBA", (size, size))
            tile.paste(icon, ((size-icon.width)//2, (size-icon.height)//2))
        else:
            warnings.append((i+1, name))
        tile.save(slots/f"{i+1:02}.png")
        tile.thumbnail((144, 144))
        preview.paste(tile, (col*144, row*144), tile)
    preview.save(out/"preview.png")
    print(image.size, image.mode, len(names), "空格或触边", warnings)
    if warnings:
        raise SystemExit(1)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("items", type=Path, help="UTF-8 list, one item per line")
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--d1", type=Path)
    mode.add_argument("--input", type=Path)
    parser.add_argument("--skip-slot", action="append", default=[], help="排除原图多出的物品，行:列，从1起算")
    args = parser.parse_args()
    names = [s.strip() for s in args.items.read_text(encoding="utf-8-sig").splitlines() if s.strip()]
    if not 1 <= len(names) <= MAX_ITEMS:
        parser.error("每批 1–27 件")
    if args.d1:
        prepare(d1_refs(args.d1), names, args.items.parent)
    else:
        split(args.input, names, args.items.parent, args.skip_slot)
