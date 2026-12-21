"""Build one-shot mounted combat strips from the approved riders and in-game skins."""
import hashlib
import json
from PIL import Image, ImageDraw
from import_riding import OUTPUT, SOURCE, DEST, CATALOG, read

# Left-facing, 64 px, 16 columns. The return half of each loop stays in the source.
ACTIONS = ["ride_horse_rear_w", "ride_horse_mount_w", "ride_horse_dismount_w", "ride_horse_fall_w",
           "ride_wyvern_roar_w", "ride_wyvern_mount_w", "ride_wyvern_dismount_w", "ride_wyvern_fall_w"]
ATTACK = (0, 0, .12, .55, .9, 1, 1, 1, .92, .57, .24, .1, 0, 0, 0, 0)
ROAR = (0, 0, .05, .3, .74, .9, 1, 1, .9, .94, 1, .92, .6, .2, 0, 0)
FALL = (0, 0, .04, .18, .46, .8, 1, 1, 1, 1, 1, 1, 1, .85, .38, 0)


def split(image, points):
    mask = Image.new("L", image.size)
    ImageDraw.Draw(mask).polygon(points, fill=255)
    part = Image.new("RGBA", image.size)
    part.paste(image, mask=mask)
    rest = image.copy()
    rest.paste((0, 0, 0, 0), mask=mask)
    return part, rest


def pose(skin, dragon, action, i):
    # Keep support feet fixed. Only articulate the neck, wings or forequarters.
    if action == 3:
        t = FALL[i]
        if t:
            # Bend the neck toward the ground and fold the feet under the body.
            feet, trunk = split(skin, [(0, 49), (41, 49), (47, 63), (0, 63)])
            neck, back = split(trunk, [(0, 0), (26, 0), (26, 35), (19, 46), (0, 46)])
            body = Image.new("RGBA", (88, 88))
            if t < .75:
                body.alpha_composite(feet.rotate(-54*t, center=(32, 49)), (12, 12))
            body.alpha_composite(back, (12, 12))
            body.alpha_composite(neck.rotate(46*t, center=(23, 39)), (12, 12))
            body = body.rotate(7*t, center=(44, 54))
            result = Image.new("RGBA", skin.size)
            # As the knees fold the chest takes the weight, without a sliding root.
            result.alpha_composite(body, (-12, min(63-body.getbbox()[3], -12+round(12*t))))
            return result
    if action != 0:
        return skin
    t = (ROAR if dragon else ATTACK)[i]
    if not t:
        return skin
    if dragon:
        neck, body = split(skin, [(0, 0), (26, 0), (26, 37), (31, 43), (19, 48), (0, 48)])
        wing, body = split(body, [(0, 0), (63, 0), (63, 34), (47, 44), (38, 49), (0, 54)])
        jaw, neck = split(neck, [(0, 34), (14, 32), (16, 36), (0, 39)])
        neck.alpha_composite(jaw.rotate(18*t, center=(15, 34)))
        body.alpha_composite(neck.rotate(-36*t, center=(24, 42)))
        body.alpha_composite(wing.rotate(24*t, center=(34, 44)))
        return body
    front, base = split(skin, [(0, 0), (42, 0), (42, 41), (34, 47), (29, 63), (0, 63)])
    legs, torso = split(front, [(0, 47), (31, 47), (31, 63), (0, 63)])
    torso.alpha_composite(legs.rotate(-33*t, center=(25, 47)))
    base.alpha_composite(torso.rotate(-29*t, center=(39, 46)))
    return base


# The job sets share hero's skeleton. Use the west saddle, climbing, stepping,
# and prone poses from their existing wardrobe sheets, aligned to his collar.
SEATED = -1
MOUNT = [0, 16, 96, 97, 98, 99, 193, 194] + [SEATED]*8
DISMOUNT = [SEATED, SEATED, 193, 194, 195, 0, 1, 2, 3, 4, 16, 96, 97, 98, 99, 193]
DRAGON_OFF = [SEATED]*5 + [193, 194, 0, 483, 0, 1, 2, 16, 96, 97, 193]
DOWN = [SEATED]*4 + [418, 419] + [421]*8 + [418, SEATED]


def job_strip(path):
    armor = Image.open(OUTPUT / path.name).convert("RGBA")
    riding = Image.open(path).convert("RGBA")
    guide = Image.open(SOURCE / "cast/hero/riding_special/outfit.png")
    out = Image.new("RGBA", guide.size)
    for row, sequence in enumerate([[SEATED]*16, MOUNT, DISMOUNT, DOWN,
                                    [SEATED]*16, MOUNT, DRAGON_OFF, DOWN]):
        for i, index in enumerate(sequence):
            if index == SEATED:
                y = (6 if row < 4 else 22)*64
                cell = riding.crop((0, y, 64, y+64))
            else:
                x, y = index % 16 * 64, index // 16 * 64
                cell = armor.crop((x, y, x+64, y+64))
            x, y = i*64, row*64
            mask = guide.crop((x, y, x+64, y+64)).getchannel("A")
            left, top, right, bottom = mask.point(lambda a: 255 if a > 100 else 0).getbbox()
            part = cell.crop(cell.getbbox())
            height = bottom-top+2
            width = min(round(part.width*height/part.height), right-left+6)
            if index == 421:
                width = right-left
            part = part.resize((width, height), 0)
            out.alpha_composite(part, ((left+right-width)//2+x, top-2+y))
    return out


def main():
    meta = read(SOURCE / "riding_special.json")
    assert [a["id"] for a in meta["actions"]] == ACTIONS
    media = read(CATALOG)
    records = {item["path"]: item for item in media["files"]}

    def save(key, image):
        path = DEST / ("special_" + key + ".webp")
        image.save(path, lossless=True, method=4)
        name = path.relative_to(CATALOG.parent).as_posix()
        raw = path.read_bytes()
        records[name] = dict(path=name, sha256=hashlib.sha256(raw).hexdigest(), bytes=len(raw))

    for actor in meta["actors"]:
        folder = SOURCE / "cast" / actor / "riding_special"
        assert [a["id"] for a in read(folder / "atlas.json")["actions"]] == ACTIONS
        for part in ("head", "outfit"):
            layer = Image.open(folder / (part + ".png")).convert("RGBA")
            assert layer.size == (1024, 512)
            save(actor + "_" + part, layer)
    for path in sorted(DEST.glob("job_*_outfit.webp")):
        save(path.stem, job_strip(path))
    for kind in ("horse", "wyvern"):
        for path in sorted(DEST.glob(kind + "*.webp")):
            # Facing west, first walk/idle frame, excluding the occlusion rows.
            skin = Image.open(path).convert("RGBA").crop((0, 1152, 64, 1216))
            atlas = Image.new("RGBA", (1024, 256))
            for row in range(4):
                for i in range(16):
                    atlas.paste(pose(skin, kind == "wyvern", row, i), (i*64, row*64))
            save(path.stem, atlas)
    media["files"] = list(records.values())
    CATALOG.write_text(json.dumps(media, ensure_ascii=False, indent=2) + "\n", encoding="utf8")


if __name__ == "__main__":
    main()
