"""uv run --with pillow --with numpy tools/job_outfits.py [职业ID ...]
按 64px 动作层的领口及材质重绘职业装。无外部参考图，导出双页试穿和游戏图层。
"""
import sys
from pathlib import Path
from tempfile import TemporaryDirectory
import numpy as np
from PIL import Image, ImageDraw
from import_outfits import ROOT, SOURCE, OUTPUT, SIZE, read, cell, update_media

sys.path.insert(0, str(ROOT / ".agents/skills/outfit-atlas-transfer/scripts"))
import atlas

WORK = ROOT / "gen/mannequin/job_sets"
# 轮廓、主材质、辅材质、肩部材质、装饰色各自分组，留出靴子及深描边。
SETS = {
    "swordsman": ("best_friend", "剑士 · 海军蓝礼服、绯红斜绶带和银色肩章",
                  "18223c 293d67 456192 7792ba", "591e32 a12b41 e44b50", "495777 99a8c1 e6efff"),
    "knight": ("veteran_shieldbearer", "重骑士 · 金边层叠白钢大肩甲、红色十字战裙",
               "36374f 666781 a3abc1 e5edf5", "5f1a34 a42540 e55252", "535168 b1adc1 fff9f1"),
    "archer": ("mercenary", "猎手 · 森绿叠叶斗篷、棕色皮衣和黄铜扣带",
               "35222a 65402e 996345 c69769", "203d31 41613a 739949", "314e32 649044 abc96a"),
    "mage": ("elf_companion", "魔导师 · 紫色金边开衩礼袍、青绿宝石",
             "2d193f 553071 8552a4 c594da", "301747 63378b a06bc1", "122f48 19a6b7 9cfff4"),
    "berserker": ("ash_berserker", "狂战士 · 象牙白毛皮护肩、赤铜胸甲、破边红裙",
                  "482628 844330 bf7648 e9a664", "521d30 9b2934 db5042", "8e6552 d7b48a fff0ca"),
    "assassin": ("thief", "影刺客 · 炭黑夜行衣、朱红长围巾、交叉束带",
                 "171624 29283d 45455c 70718a", "711529 b82533 ff5244", "35334a 706880 b9b7c5"),
    "lancer": ("imperial_friend", "枪骑兵 · 钴蓝板甲、双层人字胸甲、青碧战袍",
               "15253e 294470 4979af 91bcdf", "103439 126367 3fa699", "414e70 a5c5dc f1fafc"),
    "priest": ("priest", "牧师 · 米白长袍、天蓝双垂带和金色圣徽",
               "82675a bca086 ead4af fff9e6", "22446e 427db0 8dcff1", "786149 d6aa64 fff3b2"),
    "recruitKnight": ("hero", "见习骑士 · 赭黄短衣、钢胸甲和青绿围巾",
                      "643423 a8622d e09c42 ffda81", "1e4139 377352 7eb978", "424558 939fb3 e5e8e7"),
    "soldier": ("knight_officer", "士兵 · 酒红绗缝衫、方形铜护胸和皮带",
                "511d2b 882336 bf3842 ef7261", "45272a 90553d dc925d", "653d36 b57952 f4c78a"),
    "pegasusKnight": ("pegasus", "天马骑士 · 银白羽翼肩甲、湖蓝百褶战裙",
                      "324871 497cae 69b6e1 b9eafa", "3a608e 519ed0 a8e7ff", "736d91 bdbed8 fffaff"),
    "bishop": ("hierarch", "主教 · 象牙金边大礼袍、绯红双圣带和红宝石",
               "8c6346 bf9666 f2d7a2 fff8dc", "66122b ad1934 ed4150", "722036 c43544 ff8c69"),
}


def palette(job):
    colors = "120f1d 271c27 493136 895b43 " + " ".join(SETS[job][2:]) + " d89a44 ffe39b"
    return np.array([list(bytes.fromhex(c)) for c in colors.split()], dtype=int)


def paint(tile, job, record, p):
    # 服装局部坐标随躯干倾斜，倒地以横轴为脊柱。保留手套、握点及足部的明暗轮廓。
    a = np.asarray(tile)
    opaque = a[:, :, 3] >= 128
    y, x = np.where(opaque)
    u, v = np.array(record["anchor"]) / 4
    action = record["action"]
    rear = action.endswith(("_back", "_up")) or "_ne_" in action
    side = action.endswith("_left") or action == "idle_breath"
    flat = action.endswith("downed") and (record["pose"] or record["frame"] in (3,4,5,6,10,11,12,13))
    if flat:
        dx, dy = y-v, x-u
    else:
        dx, dy = x-u, y-v
    waist = (dy >= 7) & (dy <= 13) & (np.abs(dx) <= 11)
    lean = np.clip(np.median(dx[waist]) / 10, -.6, .6) if waist.any() else 0
    xx = np.rint(dx - lean * np.clip(dy, 0, 13)).astype(int)
    yy = np.rint(dy).astype(int)
    # 斜向及侧向的衣襟偏向面朝侧。
    off = -4 if side else 2 if "_se_" in action else -2 if "attack" in record["folder"] else 0
    z = xx - (0 if rear else off)
    w = abs(z)
    r, g, b = a[y, x, :3].astype(int).T
    lum = (3*r+6*g+b)//10
    edge = np.pad(opaque, 1)
    border = ~(edge[y,x+1] & edge[y+2,x+1] & edge[y+1,x] & edge[y+1,x+2])
    shade = np.digitize(lum, [58, 113, 181])
    light = np.digitize(lum, [75, 160])
    ink = 4 + shade
    robe = job in ("priest", "bishop", "mage")
    if not robe:
        boots = yy >= 17
        ink[boots] = (1+light)[boots]
    def put(where, value):
        ink[where] = np.broadcast_to(value, ink.shape)[where]
    body = (yy >= 0) & (yy <= 17) & (abs(xx) <= 6)
    shoulders = (yy < 6) & (yy >= -2) & (abs(xx) >= 5) & (abs(xx) <= 11)
    hem = (yy >= 11) & (yy <= 17)
    # 披风反面及飞扬衣角保留原动作的动态折线。
    if not robe:
        put((rear & (yy < 16)) | (hem & (abs(xx) >= 5)), 8+light)
    if job in ("knight", "swordsman", "lancer", "pegasusKnight", "soldier", "recruitKnight"):
        put(shoulders, 11+light if job != "soldier" else 4+shade)
        put(shoulders & (yy == 5), 14)
    if job == "swordsman":
        put(body & (abs(z+yy-5) <= 1), 9+(z+yy==4))
        put((xx < -2) & (xx >= -6) & hem, 8+light)
    elif job == "knight":
        put(hem & (w <= 4), 8+light)
        put(hem & ((w == 4) | ((w == 0) & (yy < 16)) | ((w < 2) & (yy == 13))), 15)
        put(body & (yy == 8-w//2), 14)
    elif job in ("archer", "berserker"):
        collar = (yy >= -2) & (yy < 4+(abs(xx)*3 % 5)) & (abs(xx) < 12)
        put(collar, 11+light)
        put(collar & (yy == 3+(abs(xx)*3 % 5)), 8 if job == "archer" else 3)
        put(hem & (yy < 15+abs(xx)%4), 8+light)
        if job == "archer":
            put(body & (abs(z-yy+6) <= 1), 2+(z==yy-7))
    elif job == "mage":
        put((yy < 5) & (abs(xx) <= 10), 8+light)
        put((yy >= 3) & (w == 1+abs(yy-8)//4), 14)
        put((yy > 15) & (yy == 20-w//2), 15)
        put((w+abs(yy-5) <= 2) & ~np.bool_(rear), 11+light)
    elif job == "assassin":
        put(body & (abs(z) == abs(yy-6)), 12)
        put(((yy <= 3) & (abs(xx) < 9)) | ((abs(xx) > 5) & (yy >= 9)), 8+light)
    elif job == "lancer":
        put(body & ((yy == 5-w) | (yy == 8-w)), 12+light//2)
        put(hem & (w >= 1), 8+light)
        put(hem & (w == 1), 14)
    elif job in ("priest", "bishop"):
        band = 2+np.maximum(yy-4,0)//6
        put((yy < 21) & (abs(w-band) <= 1), 8+light)
        put((yy == 20) | ((yy < 20) & (w == band+2)), 14)
        put(((yy == 15) & (abs(w-band) <= 1)) | ((yy >= 14) & (yy < 18) & (w == band)), 15)
        put((w+abs(yy-4) <= 2), 11+light)
    elif job in ("recruitKnight", "soldier"):
        put(body & (w <= 4) & (yy <= 8), 11+light)
        put(body & (w <= 4) & (yy == 7), 12)
        if job == "recruitKnight":
            put((yy <= 2) & (abs(xx) < 9), 8+light)
        else:
            put(body & (w == 4) & (yy < 8), 2)
            put(hem & ((xx+yy)%4==0), 4)
    elif job == "pegasusKnight":
        put(body & (yy < 9), 11+light)
        put(hem, 8+light)
        put(hem & (w%4==2), 12+light//2)
    if not robe:
        put(body & ((yy==9) | (yy==10)), 2+light//2)
        put(body & (yy==9) & (w<=1), 14)
        put(body & (yy==10) & (w==1), 15)
    ink[(lum < 31) & (shade == 0)] = 1
    ink[border] = 0
    result = np.zeros_like(a)
    result[y,x,:3] = p[ink]
    result[y,x,3] = 255
    cloth = Image.fromarray(result)
    # 扩出各职业的外轮廓。主手与前臂保持在新增衣摆之前，横卧沿用姿势原边。
    if flat:
        return cloth
    extra = Image.new("RGBA", tile.size)
    pen = ImageDraw.Draw(extra)
    def polygon(points, color, sign=1):
        coords = [(round(u + sign*ix + lean*iy),round(v + iy)) for ix,iy in points]
        pen.polygon(coords, tuple(p[color]), tuple(p[0]))
    if job == "mage":
        polygon([(-8,0),(-4,-2),(4,-2),(8,0),(5,9),(0,11),(-5,9)], 9)
        polygon([(-6,2),(0,4),(6,2),(0,8)], 14)
    for sign in [-1,1]:
        if job in ("knight","pegasusKnight","berserker","archer"):
            if job == "knight":
                polygon([(3,0),(8,-1),(12,2),(13,6),(8,8),(4,6)], 14, sign)
                polygon([(4,0),(8,-1),(12,2),(12,5),(8,6),(4,5)], 12, sign)
            elif job == "pegasusKnight":
                polygon([(4,1),(12,-2),(11,1),(14,2),(11,4),(12,6),(5,6)], 13, sign)
            elif job == "berserker":
                polygon([(3,0),(7,-2),(8,0),(11,-1),(10,2),(13,4),(10,4),(11,7),(4,5)], 13, sign)
            else:
                polygon([(1,0),(8,0),(11,5),(9,4),(8,8),(4,6)], 12, sign)
        if job in ("mage","bishop","priest") and y.max()-v >= 19:
            end = min(21,round(y.max()-v)-2)
            width = 11 if job == "bishop" else 9
            polygon([(0,6),(5,7),(width,end-1),(3,end),(0,end-1)],14,sign)
            polygon([(0,6),(5,7),(width-1,end-2),(1,end-1)],5,sign)
        if job == "assassin" and sign == 1:
            polygon([(2,1),(9,2),(15,6),(17,6),(15,8),(12,8),(8,5),(2,4)],9)
    extra.alpha_composite(cloth)
    return extra


def build(job):
    base, description = SETS[job][:2]
    p = palette(job)
    assert len(np.unique(p, axis=0)) == 16
    work = WORK / job
    pal = WORK / (job + ".hex")
    pal.write_text("".join(bytes(row.tolist()).hex()+"\n" for row in p))
    root = atlas.actor(SOURCE, base)
    work.mkdir(exist_ok=True)
    with TemporaryDirectory(dir=work) as tmp:
        stage = Path(tmp) / "prepared"
        atlas.prepare(stage, root, None, pal, description)
        for file in stage.iterdir():
            file.replace(work / file.name)
    guides = [read(work / f"guide{j}.json")["list"] for j in (1,2)]
    masks = read(SOURCE/"masks.json")
    issues = {}
    last = None
    for j, records in enumerate(guides, 1):
        page = Image.new("RGBA", (1024,576))
        for i, rec in enumerate(records):
            if last != rec["folder"]:
                last = rec["folder"]
                meta = read(root/last/"layers.json")
                cols = meta["columns"]
                sheet = Image.open(root/last/"outfit.png").convert("RGBA")
            tile = sheet.crop(atlas.box(rec["frame"], cols, sheet.width//cols)).resize((64,64), Image.Resampling.NEAREST)
            page.paste(paint(tile, job, rec, p), cell(i))
        file = work / f"original{j}.png"
        page.save(file)
        issues[j] = atlas.validate(Image.open(file), Image.open(work/f"guide{j}.png"), records)
    atlas.write(work/"qa.json",issues)
    print(job, issues, flush=True)
    if any(issues.values()):
        return False
    for size in (64, 170):
        atlas.render(work, atlas.actor(SOURCE, "best_friend"), masks, p, guides, size)
    layers = {name:Image.new("RGBA",SIZE) for name in ["outfit","front"]}
    index = 0
    for j, records in enumerate(guides,1):
        page = Image.open(work/"64"/f"outfit{j}.png")
        for i,rec in enumerate(records):
            cloth = page.crop(atlas.box(i,16,64))
            rule = masks["frames"].get(rec["folder"],{}).get(str(rec["frame"]),{})
            if rule:
                mask = Image.new("1",(64,64))
                for poly in rule.get("front", masks["shapes"].get(rule.get("shape"),[])):
                    ImageDraw.Draw(mask).polygon([(v+rec["anchor"][k%2])/4 for k,v in enumerate(poly)],fill=1)
                layers["front"].paste(cloth,cell(index),mask)
                cloth.paste((0,0,0,0),(0,0,64,64),mask)
            layers["outfit"].paste(cloth,cell(index))
            index += 1
    assert index == 284
    for name, layer in layers.items():
        layer.save(OUTPUT/f"job_{job}_{name}.webp", lossless=True, method=3)
    return True


if __name__ == "__main__":
    WORK.mkdir(exist_ok=True,parents=True)
    results = [build(job) for job in (sys.argv[1:] or SETS)]
    if not all(results):
        raise SystemExit("请检查 qa.json")
    update_media()
