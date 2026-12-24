set -e
p=e5903eb3d4624c4c9f36728dc9a698c9
mkdir -p "$1"
libtv node --x 500 --y "$2" create "$1" -p "$p" -t image -s "model=General Image 3" -s ratio=4:3 -s resolution=2K --prompt "日式RPG像素游戏精灵图，一只$3。8帧完整交替迈腿行走周期。严格4列2行等宽等高隐形网格，每格正中一只大小完全相同的鸟，全部朝右下方，略俯视，完整全身，留足空白。黑豆眼，深棕单像素轮廓，清晰像素块，简洁色阶。纯白色背景，无文字无边框无阴影无地面无水。" -r > "$1/job.json"
libtv download -p "$p" -n "$1" --watermark false -o "$1"
