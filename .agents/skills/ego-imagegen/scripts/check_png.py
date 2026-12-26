"""Check downloaded PNGs offline. Grid coordinates start at one in reading order."""
import argparse
from pathlib import Path

from PIL import Image


def check(path, cols=1, rows=1, empty=()):
    with Image.open(path) as image:
        if image.format != "PNG" or "A" not in image.getbands():
            raise ValueError("expected a PNG with an alpha channel")
        w, h = image.size
        if not (1 <= cols <= w and 1 <= rows <= h and all(1 <= n <= cols*rows for n in empty)):
            raise ValueError("invalid grid or empty cell number")
        alpha = image.getchannel("A")
        if alpha.getextrema()[0] != 0 or not alpha.getbbox():
            raise ValueError("expected visible content and fully transparent pixels")
        for i in range(cols * rows):
            y, x = divmod(i, cols)
            cell = alpha.crop((round(x*w/cols), round(y*h/rows), round((x+1)*w/cols), round((y+1)*h/rows)))
            if bool(cell.getbbox()) == (i+1 in empty):
                raise ValueError(f"unexpected occupancy in cell {i+1}")
        return w, h


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("files", type=Path, nargs="+")
    parser.add_argument("--grid", nargs=2, type=int, default=(1, 1), metavar=("COLS", "ROWS"))
    parser.add_argument("--empty", nargs="+", type=int, default=[])
    args = parser.parse_args()
    for path in args.files:
        try:
            print(path, check(path, *args.grid, args.empty))
        except (ValueError, OSError) as exc:
            parser.error(f"{path}: {exc}")
