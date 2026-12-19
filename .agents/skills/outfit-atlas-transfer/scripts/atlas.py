"""Prepare two outfit guides or render the returned transparent sheets."""

import argparse, base64, json, shutil
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

ASSETS = Path(__file__).resolve().parents[1] / "assets"
FOLDERS = [
    "idle",
    "walk_run",
    "batch_02_diag_combat",
    "batch_03_downed_pose",
    "batch_04_combat_story",
    "batch_05_story_rest",
    "batch_06_attack_melee",
    "batch_07_attack_ranged_spec",
]


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def write(path, obj):
    path.write_text(json.dumps(obj, ensure_ascii=False, indent=2), encoding="utf-8")


def actor(root, name):
    path = root if name == "best_friend" else root / "cast" / name
    if not (path / "idle/layers.json").is_file():
        raise ValueError(path)
    return path


def prepare(d, base, ref, palette, desc):
    records = []
    for folder in FOLDERS:
        path = base / folder
        m = read(path / "layers.json")
        c = m["columns"]
        sheet = Image.open(
            path / next(l["file"] for l in m["layers"] if l["id"] == "outfit")
        ).convert("RGBA")
        for clip in m["actions"]:
            for n in clip["frames"]:
                tile = sheet.crop(box(n, c, sheet.width // c)).resize(
                    (64, 64), Image.NEAREST
                )
                records.append(
                    (
                        dict(
                            folder=folder,
                            action=clip["id"],
                            frame=n,
                            anchor=m["anchors"][str(n)]["outfit"],
                            pose=m.get("poses", {}).get(str(n)),
                        ),
                        tile,
                    )
                )
    cuts = [
        i
        for i in range(1, len(records))
        if max(i, len(records) - i) <= 144
        and records[i][0]["action"] != records[i - 1][0]["action"]
    ]
    if not cuts:
        raise ValueError("动作无法按完整片段装进两个 16×9 网格")
    cut = min(cuts, key=lambda i: abs(2 * i - len(records)))
    d.mkdir(parents=True, exist_ok=False)
    if ref:
        shutil.copyfile(ref, d / "equipment_ref.png")
    shutil.copyfile(palette, d / "palette.hex")
    for j, part in enumerate([records[:cut], records[cut:]], 1):
        guide = Image.new("RGBA", (3072, 1728))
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
        prompt = f"""原位编辑第一张游戏装备图集，生成一张最高分辨率16:9横版原生透明RGBA PNG。16列9行，行优先，前{len(part)}格有装备，末尾{144-len(part)}格留空。重复帧也必须保留。{style}{desc}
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
    if w * 9 != h * 16 or w % 16:
        raise ValueError("需要16×9等大方格")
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
    for i in range(144):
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


def render(d, root, M, P, guides, N):
    hits = moved = 0
    clips = {}
    out = d / str(N)
    out.mkdir(exist_ok=True)
    preview = Image.new("RGB", (4 * N, 4 * N), "#354356")
    picked = [0, 3, 8, 16, 22, 42, 60, 100, 129, 140, 145, 146, 177, 209, 225, 241]
    last = None
    actions = {}
    for j in [1, 2]:
        im = reduce16(
            Image.open(d / f"original{j}.png")
            .convert("RGBA")
            .resize((16 * N, 9 * N), Image.Resampling.BOX),
            P,
        )
        before = Image.new("RGBA", im.size)
        im.save(out / f"outfit{j}.png")

        sheet = Image.new("RGBA", im.size)
        for i, r in enumerate(guides[j - 1]):
            f, n = r["folder"], r["frame"]
            if last != f:
                last = f
                m = read(root / f / "layers.json")
                C = m["columns"]
                layers = [
                    Image.open(root / f / name).convert("RGBA")
                    for name in (m["face"], "hair.png")
                ]
            rule = M["frames"].get(f, {}).get(str(n), {})
            pose = r.get("pose")
            alternate = m.get("poses", {}).get(str(n))
            hf = rule.get("head", n)
            if pose and not alternate:
                hf = pose["reference"]
            elif alternate and not pose:
                hf = alternate["upright"]
            x, y = r["anchor"]
            hx, hy = m["anchors"][str(hf)]["head"]
            cloth = im.crop(box(i, 16, N))
            tile = Image.new("RGBA", cloth.size)
            for layer in layers:
                head = layer.crop(box(hf, C, layer.width // C)).resize(
                    (N, N), Image.NEAREST
                )
                tile.alpha_composite(
                    head, (round((x - hx) * N / 256), round((y - hy) * N / 256))
                )
            prior = Image.alpha_composite(cloth, tile)
            flat = f == "batch_03_downed_pose" and (
                pose or n in (3, 4, 5, 6, 10, 11, 12, 13)
            )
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
            mask = Image.new("L", (N, N))
            pen = ImageDraw.Draw(mask)
            for poly in rule.get("front", M["shapes"].get(rule.get("shape"), [])):
                pen.polygon(
                    [
                        ((x + a) * N / 256, (y + b) * N / 256)
                        for a, b in zip(poly[::2], poly[1::2])
                    ],
                    fill=255,
                )
            for surface in (prior, tile):
                surface.paste(Image.composite(cloth, surface, mask), (0, 0), cloth)
            before.paste(prior, box(i, 16, N))
            act = next(a for a in m["actions"] if a["id"] == r["action"])
            clips.setdefault(
                r["action"], dict(name=act["label"], fps=act.get("fps", 8), frames=[])
            )["frames"].append([j - 1, i])
            sheet.paste(tile, box(i, 16, N))
            actions.setdefault(r["action"], []).append((cloth, tile))
            t = i + len(guides[0]) * (j - 1)
            if t in picked:
                k = picked.index(t)
                preview.paste(tile, (k % 4 * N, k // 4 * N), tile)
        sheet.save(out / f"worn{j}.png")
        before.save(out / f"before{j}.png")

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
    cli.add_argument("--head", default="best_friend")
    cli.add_argument("--reference", type=Path)
    cli.add_argument("--palette", type=Path)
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
    issues = {}
    for j in (1, 2):
        issues[j] = validate(
            Image.open(d / f"original{j}.png"),
            Image.open(d / f"guide{j}.png"),
            guides[j - 1],
        )
    write(d / "qa.json", issues)
    if any(issues.values()):
        cli.error("请检查 qa.json 中的异常格（从0开始）")
    for size in (64, 170):
        render(d, actor(root, args.head), read(root / "masks.json"), P, guides, size)


if __name__ == "__main__":
    main()
