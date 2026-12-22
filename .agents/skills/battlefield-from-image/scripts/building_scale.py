"""Check apparent height using the Godot building and unit projection rules."""
from math import ceil, isfinite

from footprints import resolved_base

# 40 visible rows of the standing swordsman, 1/36 world units per pixel.
PERSON_PX = 40 * 32 / 36
# Ranges are projected silhouette heights, including the visible top surface.
PROPS = {
    "lamp": (1.3, 1.8), "guide": (1.3, 1.8), "bench": (0.85, 1.45),
    "wagon": (1.4, 2.5), "cargo": (0.9, 1.9), "well": (1.4, 2.3),
    "stall": (1.6, 3.1), "booth": (1.6, 3.1), "trough": (0.8, 1.9),
}


def positive(value):
    return type(value) in (int, float) and isfinite(value) and value > 0


def measurements(sheet, rule):
    """Return frame number and measured source pixels. Hidden doors are skipped."""
    size = sheet.height
    if sheet.width != size * 4:
        raise ValueError("比例标定需要横排四向方形帧")
    if "door_px" in rule:
        values = rule["door_px"]
        if not isinstance(values, list) or len(values) != 4 or all(v is None for v in values):
            raise ValueError("door_px 需要四个朝向的门洞高度，至少一面可见")
        if any(not positive(v) or v > size for v in values if v is not None):
            raise ValueError("门洞高度须在帧高内，不可见的朝向填 null")
        return [(i, v) for i, v in enumerate(values) if v is not None]

    if "A" not in sheet.getbands():
        raise ValueError("设施高度测量需要透明图集")
    alpha = sheet.getchannel("A").point(lambda a: 255 if a >= 26 else 0)
    heights = []
    for i in range(4):
        bounds = alpha.crop((i * size, 0, (i + 1) * size, size)).getbbox()
        if not bounds:
            raise ValueError(f"朝向 {i} 没有可见像素")
        heights.append((i, bounds[3] - bounds[1]))
    return heights


def check_scale(definition, render, sheet, instances, person_px=PERSON_PX):
    """Evaluate all placements before footprint inference. Never change instance scales."""
    name = definition["name"]
    rule = definition.get("scale_check")
    if rule is None and name in PROPS:
        rule = {"people": PROPS[name]}
    auto = definition.get("scale") == "auto"
    if rule is None or rule is False:
        if auto:
            raise ValueError("自动定标需要 scale_check")
        return None
    if not isinstance(rule, dict) or set(rule) - {"door_px", "people"}:
        raise ValueError("scale_check 仅支持 door_px 和 people")
    limits = rule.get("people", (1.0, 1.7) if "door_px" in rule else None)
    if (not isinstance(limits, (list, tuple)) or len(limits) != 2
            or not all(map(positive, limits)) or limits[0] > limits[1]):
        raise ValueError("people 需要由小到大的两个正数")
    ground = render["ground_width_px"]
    if not positive(person_px) or not positive(ground):
        raise ValueError("人物身高和地基像素宽度必须为正数")
    fp = resolved_base(render)
    heights = measurements(sheet, rule)
    # Godot scales the cell rectangle first, then multiplies by the instance factor.
    samples = []
    for entry in instances or [{}]:
        factor = entry.get("scale", 1)
        if not positive(factor) or not .5 <= factor <= 4:
            raise ValueError("实例缩放必须在 0.5 到 4 之间")
        span = ceil(fp["w"] * factor) + ceil(fp["h"] * factor)
        for frame, pixels in heights:
            ratio = pixels * 16 * span * factor / ground / person_px
            samples.append((entry.get("instance_id"), frame, ratio))

    low, high = limits
    smallest, largest = min(s[2] for s in samples), max(s[2] for s in samples)
    # Intersect acceptable intervals rather than hiding outliers in an average.
    lower, upper = low / smallest, min(16, high / largest)
    suggested = (lower + upper) / 2 if lower <= upper else None
    if auto:
        if suggested is None:
            raise ValueError("所有实例和朝向没有共同的缩放范围，请按尺寸拆分素材或重新标定")
        render["scale"] = suggested
    scale = render["scale"]
    if not positive(scale) or scale > 16:
        raise ValueError("建筑绘制 scale 必须在 (0, 16] 内")
    failures = [{"instance": ident, "frame": frame, "people": round(value * scale, 3)}
                for ident, frame, value in samples
                if not low - 1e-9 <= value * scale <= high + 1e-9]
    return {"feature": "door" if "door_px" in rule else "silhouette",
            "instances": len(instances), "target": limits, "scale": scale,
            "measured": [round(x * scale, 3) for x in (smallest, largest)],
            "suggested_scale": suggested, "failures": failures}
