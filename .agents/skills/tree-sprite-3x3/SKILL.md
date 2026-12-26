---
name: tree-sprite-3x3
description: 参照现有树木像素图，用 LibTV 生成透明树种或季节变体。支持 1×4 横排和 3×3 九宫格、原比例切图与树干底部对齐。
---

# 树木图集

按[批次工具](../README.md)运行 `Tree`。首选 4 行 CSV 做 21∶9 横排，便于保留树皮、果实和积雪。9 行自动改用方形九宫格。参考选同尺度的阔叶、针叶、枯树和垂枝，避开双倍大的樱花树。

检查原图有暗描边、无地面和文字，树冠之间留空。飘落花瓣会影响切分，可加 `-ExtraRules 'no falling petals or particles'`。找不到空隙时先核对相邻树是否相碰。对照原图和 preview.png 检查树干落点、侧边裁切及雪色。

自定义固定画布、缩放或限色见 [split_sprites.py](scripts/split_sprites.py) 的 `--help`。保留小色点时关闭减色，限色时建议 24–32 色。[模型实测](references/results.md)
