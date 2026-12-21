"""Prepare two outfit guides or render the returned transparent sheets."""

import argparse, base64, json, shutil
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

ASSETS = Path(__file__).resolve().parents[1] / "assets"
MELEE = {
    "sword_slash": "单手剑横斩", "greatsword_cleave": "双手大剑重劈",
    "axe_sweep": "战斧蓄力横扫", "dagger_stab": "匕首快速连刺",
}
ROWS = 12
CAPACITY = 16 * ROWS


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def write(path, obj):
    path.write_text(json.dumps(obj, ensure_ascii=False, indent=2), encoding="utf-8")


def actor(root, name):
    project = root.resolve().parent.name
    path = root.resolve().parents[3] / "projects" / project / "content/characters/outfits"
    data = read(Path("game/data/outfit_frames.json"))
    meta = data["actors"][name]
    if meta["poses"]:
        raise ValueError("需要核对新姿势映射")
    layers = {part: Image.open(path / f"{name}_{part}.webp").convert("RGBA")
              for part in ("head", "outfit", "front")}
    if any(im.size != (1024, 2304) for im in layers.values()):
        raise ValueError("人物层尺寸与 36 行动作表不符")
    clips = {c["id"]: c for c in read(root / "workshop.json")["actions"]}
    records = []
    for key, (start, count) in sorted(data["actions"].items(), key=lambda item: item[1][0]):
        frames = list(range(start, start + count))
        if key in MELEE:
            label, fps = MELEE[key], 10
        else:
            clip = clips[key]
            if clip["frames"] != frames:
                raise ValueError(f"工坊帧序与游戏不一致 {key}")
            label, fps = clip["label"], round(clip["fps"], 3)
        for offset, n in enumerate(frames):
            anchor = meta["anchors"][n][2:]
            if len(anchor) != 2 or not layers["outfit"].crop(box(n, 16, 64)).getbbox():
                raise ValueError(f"缺失服装或锚点 {key} {n}")
            records.append(dict(base=name, action=key, frame=n, offset=offset,
                                anchor=anchor, label=label, fps=fps))
    if len(data["actions"]) != 36 or len(records) != 338 or len({r["frame"] for r in records}) != 338:
        raise ValueError("当前动作表需要 36 个动作、338 个独立帧")
    return records, meta, layers


def prepare(d, base, ref, palette, desc):
    layout, _, layers = base
    sheet = Image.alpha_composite(layers["outfit"], layers["front"])
    records = [(r, sheet.crop(box(r["frame"], 16, 64))) for r in layout]
    cuts = [
        i
        for i in range(1, len(records))
        if max(i, len(records) - i) <= CAPACITY
        and records[i][0]["action"] != records[i - 1][0]["action"]
    ]
    if not cuts:
        raise ValueError("动作无法按完整片段装进两个 16×12 网格")
    cut = min(cuts, key=lambda i: abs(2 * i - len(records)))
    d.mkdir(parents=True, exist_ok=False)
    if ref:
        shutil.copyfile(ref, d / "equipment_ref.png")
    shutil.copyfile(palette, d / "palette.hex")
    for j, part in enumerate([records[:cut], records[cut:]], 1):
        guide = Image.new("RGBA", (3072, ROWS * 192))
        pen = ImageDraw.Draw(guide)
        for i, (r, tile) in enumerate(part):
            x = i % 16 * 192
            y = i // 16 * 192
            guide.paste(tile.resize((192, 192), Image.NEAREST), (x, y))
            u, v = r["anchor"]
            x += round(u * 0.75)
            y += round(v * 0.75)
            r.update(x=x, y=y)
            for w, h in [(9, 3), (3, 9)]:
                pen.rectangle((x - w, y - h, x + w - 1, y + h - 1), "#ff00e8")
        guide.save(d / f"guide{j}.png")
        write(d / f"guide{j}.json", dict(cols=16, unit=192, list=[r for r, _ in part]))
        style = ("第二张是唯一装备款式和颜色标准，所有视角严格共用三视图的配色、剪影和结构。"
                 if ref else "只采用以下文字指定的新款式，所有方向保持配色、剪影和结构一致。")
        prompt = f"""原位编辑第一张游戏装备图集，生成一张最高分辨率4:3横版原生透明RGBA PNG。16列12行，行优先，前{len(part)}格有装备，末尾{CAPACITY-len(part)}格留空。重复帧也必须保留。{style}{desc}
第一张只提供动作、留白和定位。保留每帧位置、朝向、手脚、举臂、倒地姿态。领口对准粉色十字，成图完全擦除标记。从空领口到靴子保留整套装备，不画头、脖子、人物、武器和鞘。64px低分辨率像素画，一像素深色轮廓，大块平涂，简化细节。无碎光纹理、渐变、文字、网格线、棋盘背景或投影。"""
        (d / f"prompt{j}.txt").write_text(prompt, encoding="utf-8")
        print(j, len(part))


def validate(raw, guide, records):
    if (
        raw.format != "PNG"
        or "A" not in raw.getbands()
        or raw.getextrema()[-1] != (0, 255)
    ):
        raise ValueError("需要有效透明通道的原生 PNG")
    w, h = raw.size
    if w * ROWS != h * 16 or w % 16:
        raise ValueError("需要16×12等大方格")
    a = np.array(raw)
    if np.any(
        (a[:, :, 0] > 190)
        & (a[:, :, 1] < 65)
        & (a[:, :, 2] > 150)
        & (a[:, :, 3] >= 128)
    ):
        raise ValueError("有粉色标记残留，检查原图")

    def points(im, i):
        s = im.width // 16
        y, x = np.where(np.asarray(im.crop(box(i, 16, s)).getchannel("A")) >= 128)
        return np.array([x, y]).T * 64 / s

    issues = []
    for i in range(CAPACITY):
        p = points(raw, i)
        if i >= len(records):
            if len(p) > 0:
                issues.append([i, "空格有像素"])
            continue
        b = points(guide, i)
        if len(p) * (1024 / w) ** 2 < 60:
            issues.append([i, "疑似漏帧"])
            continue
        if np.linalg.norm(p.mean(0) - b.mean(0)) > 4:
            issues.append([i, "重心"])
        if abs(p[:, 1].max() - b[:, 1].max()) > 3:
            issues.append([i, "底边"])
        if np.linalg.norm(p - np.array(records[i]["anchor"]) / 4, axis=1).min() > 3:
            issues.append([i, "领口"])
    return issues


def reduce16(im, P):
    a = np.array(im)
    v = a[:, :, 3] >= 128
    a[~v] = 0
    a[v, 3] = 255
    vals = a[v, :3].astype(np.int32)
    vals0 = vals.copy()
    dist = np.full(len(vals), 999999)
    for c in P:
        r, g, b = (vals - c).T
        e = 3 * r * r + 4 * g * g + 3 * b * b
        a0 = e < dist
        vals0[a0] = c
        dist[a0] = e[a0]
    a[v, :3] = vals0
    return Image.fromarray(a)


def box(i, C, s):
    return (i % C * s, i // C * s, (i % C + 1) * s, (i // C + 1) * s)


def render(d, base, wearer, P, guides, N):
    _, body, layers = base
    _, person, head_layers = wearer
    hits = moved = 0
    clips = {}
    out = d / str(N)
    out.mkdir(exist_ok=True)
    preview = Image.new("RGB", (4 * N, 4 * N), "#354356")
    picked = [0, 3, 8, 16, 22, 42, 60, 100, 129, 140, 145, 146, 177, 209, 225, 241]
    head_sheet = head_layers["head"]
    actions = {}
    for j in [1, 2]:
        im = reduce16(
            Image.open(d / f"original{j}.png")
            .convert("RGBA")
            .resize((16 * N, ROWS * N), Image.Resampling.BOX),
            P,
        )
        before = Image.new("RGBA", im.size)
        reference = Image.new("RGBA", im.size)
        im.save(out / f"outfit{j}.png")

        sheet = Image.new("RGBA", im.size)
        for i, r in enumerate(guides[j - 1]):
            n = r["frame"]
            hf = body["swaps"].get(str(n), n)
            x, y = r["anchor"]
            hx, hy = person["anchors"][hf][:2]
            cloth = im.crop(box(i, 16, N))

            def part(layer, frame=n):
                return layer.crop(box(frame, 16, 64)).resize((N, N), Image.NEAREST)

            tile = Image.new("RGBA", cloth.size)
            tile.alpha_composite(part(head_sheet, hf),
                                 (round((x - hx) * N / 256), round((y - hy) * N / 256)))
            original = Image.alpha_composite(part(layers["outfit"]), tile)
            original.alpha_composite(part(layers["front"]))
            reference.paste(original, box(i, 16, N))
            prior = Image.alpha_composite(cloth, tile)
            flat = r["action"].endswith("_downed") and r["offset"] >= 3
            scale = N / 64
            u, v = round(x * N / 256), round(y * N / 256)
            if flat:
                u, v = v, u

            def orient(a):
                return a.transpose(Image.Transpose.TRANSPOSE) if flat else a

            h = np.array(orient(tile))
            b = np.array(orient(cloth))
            width = round(5 * scale)
            depth = round(4 * scale)
            band = round(scale)

            def seams():
                top = max(0, v - depth)
                for col in range(max(0, u - width), min(N, u + width + 1)):
                    hh = np.flatnonzero(h[top : v + depth + 1, col, 3] > 127)
                    bb = np.flatnonzero(b[top : v + depth + 1, col, 3] > 127)
                    if len(hh) and len(bb):
                        yield col, top + int(hh[-1]), top + int(bb[0])

            offsets = [
                end - start + 1
                for col, end, start in seams()
                if abs(col - u) <= round(2 * scale)
            ]
            # Close shallow gaps but keep established overlap and helmet/arm placement.
            if offsets and np.median(offsets) < 0:
                shift = min(band, round((band - np.median(offsets)) / 2))
                h[shift:] = h[:-shift].copy()
                h[:shift] = 0
                moved += 1
            # Mix a single logical pixel on the underside of the head into the scarf.
            joined = False
            for col, end, start in seams():
                if start > end + band + 1:
                    continue
                below = end + 1
                if below >= N or b[below, col, 3] < 128:
                    continue
                for dist in range(band):
                    pos = end - dist
                    if pos < 0 or h[pos, col, 3] < 128:
                        continue
                    color = h[pos, col, :3].astype(float)
                    collar = b[below, col, :3].astype(float)
                    h[pos, col, :3] = np.rint((color + collar) / 2)
                joined = True
            hits += int(joined)
            tile = Image.alpha_composite(cloth, orient(Image.fromarray(h)))
            # Only copy new garment pixels at the current game's foreground arm mask.
            mask = part(layers["front"]).getchannel("A")
            for surface in (prior, tile):
                surface.paste(cloth, (0, 0), Image.fromarray(np.minimum(
                    np.asarray(mask), np.asarray(cloth.getchannel("A")))))
            before.paste(prior, box(i, 16, N))
            clips.setdefault(
                r["action"], dict(id=r["action"], name=r["label"], fps=r["fps"], frames=[])
            )["frames"].append([j - 1, i])
            sheet.paste(tile, box(i, 16, N))
            actions.setdefault(r["action"], []).append((cloth, tile))
            t = i + len(guides[0]) * (j - 1)
            if t in picked:
                k = picked.index(t)
                preview.paste(tile, (k % 4 * N, k // 4 * N), tile)
        reference.save(out / f"base{j}.png")
        sheet.save(out / f"worn{j}.png")
        before.save(out / f"before{j}.png")

    write(out / "clips.json", list(clips.values()))
    preview.resize((768, 768), Image.NEAREST).save(out / "preview.png")
    for t, folder in enumerate(["clothes", "worn"]):
        (out / folder).mkdir(exist_ok=True)
        for name, frames in actions.items():
            a = Image.new("RGBA", (len(frames) * N, N))
            for k, pair in enumerate(frames):
                a.paste(pair[t], (k * N, 0))
            a.save(out / folder / (name + ".png"))

    html = (ASSETS / "player.html").read_text(encoding="utf8")
    for key, stem in [("BEFORE", "before"), ("AFTER", "worn")]:
        urls = [
            "data:image/png;base64,"
            + base64.b64encode((out / f"{stem}{j}.png").read_bytes()).decode()
            for j in [1, 2]
        ]
        html = html.replace("@@" + key + "@@", json.dumps(urls))
    total = sum(map(len, guides))
    html = (
        html.replace(
            "@@CLIPS@@", json.dumps(list(clips.values())).replace("</", "<\\/")
        )
        .replace("@@TOTAL@@", f"{len(actions)} 个动作，{total} 帧")
        .replace("@@SIZE@@", str(N))
    )
    (out / "compare.html").write_text(html, encoding="utf-8")
    print(N, len(actions), total, "joined", hits, "moved", moved)


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("stage", choices=["prepare", "render"])
    cli.add_argument("work", type=Path)
    cli.add_argument("--plugin", type=Path)
    cli.add_argument("--base", default="hero")
    cli.add_argument("--head", default="hero")
    cli.add_argument("--reference", type=Path)
    cli.add_argument("--palette", type=Path)
    cli.add_argument("--reviewed", action="store_true", help="仅在逐帧确认重心和底边提示后使用")
    cli.add_argument("--description", default="")
    args = cli.parse_args()
    root = args.plugin
    if root is None:
        paths = list(
            Path("game-archive/game_data/plugins/.projects").glob("*/outfit-preview")
        )
        if len(paths) != 1:
            cli.error("请用 --plugin 指定 outfit-preview 路径")
        root = paths[0]
    d = args.work
    if args.stage == "prepare":
        if not args.palette or not (args.reference or args.description):
            cli.error("需要 --palette 及 --description 或 --reference")
        return prepare(
            d, actor(root, args.base), args.reference, args.palette, args.description
        )
    P = np.array(
        [
            list(bytes.fromhex(x.strip().lstrip("#")))
            for x in (d / "palette.hex").read_text(encoding="utf-8-sig").splitlines()
            if x.strip()
        ],
        int,
    )
    if P.shape != (16, 3) or len(np.unique(P, axis=0)) != 16:
        cli.error("需要16个不同的RGB色值")
    guides = [read(d / f"guide{j}.json")["list"] for j in (1, 2)]
    records = guides[0] + guides[1]
    if not records or "base" not in records[0]:
        cli.error("旧版图集，请重新 prepare")
    base = actor(root, records[0]["base"])
    wearer = actor(root, args.head)
    if [{k: r.get(k) for k in expected} for r, expected in zip(records, base[0])] != base[0] or len(records) != len(base[0]):
        cli.error("底图与当前游戏的动作序列或锚点不一致，请重新 prepare")
    issues = {}
    for j in (1, 2):
        issues[j] = validate(
            Image.open(d / f"original{j}.png"),
            Image.open(d / f"guide{j}.png"),
            guides[j - 1],
        )
    write(d / "qa.json", issues)
    if any(not args.reviewed or why not in ("重心", "底边")
           for page in issues.values() for _, why in page):
        cli.error("请检查 qa.json 中的异常格（从0开始）")
    for size in (64, 170):
        render(d, base, wearer, P, guides, size)


if __name__ == "__main__":
    main()
