---
name: item-icon-sheet
description: 用 D1 中世纪复古手绘参考和 Lib Image 2.6 Pro 批量生成透明物品图标，每行 9 件，两行参考，最多填 3 行。适用于物品图集、背包道具和替换现有物品图标。
---

# D1 物品图标

从仓库根运行。每批新建目录 B，准备 UTF-8 的 items.txt，每行一件，1–27 件。写清轮廓、材质和主色。首行固定九个参考，后四行按名单从左至右填入，余格留空。需要多套同类候选时在 prompt.txt 明确每行重复的列及变化。

## 生成与切分

使用 Pillow。先检查 libtv account info 和工作目录的 libtv project，沿用指定画布或为当前任务单独绑定。下列命令在已绑定的目录环境中使用，未绑定仓库根时给 upload 和 node 传入 -p 指定画布 UUID。

```sh
S=".agents/skills/item-icon-sheet"
B="gen/items/batch01"
python3 "$S/scripts/item_sheet.py" "$B/items.txt" --d1 "$S/references/D1.webp"
libtv upload "D1 填空模板" -f "$B/guide.png"
# 将上传结果中的 nodeKey 赋给 REF
libtv node create "D1 物品图标" -t image --left "$REF" \
  -s "model=Lib Image 2.6 Pro" -s modeType=image2image -s ratio=16:9 \
  -s count=1 -s resolution=4K -s quality=high -s background=transparent \
  -s output_format=png --prompt "$(cat "$B/prompt.txt")" --run > "$B/result.json"
# 保存生成结果的原始 PNG 为 generated.png
python3 "$S/scripts/item_sheet.py" "$B/items.txt" --input "$B/generated.png"
```

提交前对照 guide.png 与 prompt.txt。切分时跳过前两行参照，按透明间隙分行分列。列数异常时先查看原图，确认多画后可追加 --skip-slot 3:2 跳过原图第三行第二件（含参考行，从 1 开始，按实际位置调整）。检查 preview.png 与 slots 下的独立 PNG。空格、触边或串格时先检查原图格位，只补画失败项。深色预览底不进入素材。

## 替换已有资源

仅在要求接入时操作。按 game/data/items.json 的 iconId 和 game/scripts/core/item_icons.gd 确认绑定。在当前工作台项目 content/ui/items 下备份到批次目录后原位更新同名 64×64 透明 WebP，保持资源 ID 和尺寸，更新 content/media_manifest.json 对应文件的 sha256 与 bytes。核对小尺寸辨识度，执行 python3 tools/run_contracts.py --test item_icons 。装备另有目录。
