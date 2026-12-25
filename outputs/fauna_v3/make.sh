set -e
p=e5903eb3d4624c4c9f36728dc9a698c9
id=$1; y=$2; action=$3; prompt=$4; shift 4
"../fauna_v1/env/bin/python" "../../../sprite-action-studio/scripts/build_quad_semantic.py" --out-dir "$id" "$@" > "$id.log"
magick "$id/cards/ref2_${action}_SE_2x4.png" -sample 1536x1152 "$id.png"
libtv upload "${id}骨架" --y "$y" -p "$p" -f "$id.png" > "$id/upload.json"
libtv node --x 500 --y "$y" create "$id" -p "$p" -t image --left "${id}骨架" -s "model=General Image 3" -s modeType=image2image -s ratio=4:3 -s resolution=2K --prompt "${prompt}。必须改变头尾轮廓，参考输入像素四足骨架，逐帧重绘一只可爱的日式RPG像素动物。严格保留原图4列2行共8只的坐标、大小、方向和每帧四腿不同的动作姿态。全部朝右下，${prompt}。8帧同一只，黑豆眼，深棕单像素轮廓，清晰像素块，简洁色阶。去掉所有骨架颜色。纯白色背景，无文字无边框无阴影无地面。" -r > "$id/job.json"
libtv download -p "$p" -n "$id" --watermark false -o "$id"
