---
name: plant-sprite-3x3
description: 参照现有花草、灌木、仙人掌、蘑菇、水生植物或装饰性植被，用 LibTV 生成 3×3 透明像素植物，按原比例切分并底部对齐。
---

# 小型植被

按[批次工具](../README.md)运行 `Plant`，每批 9 行。参照选中等尺寸的不同花草和灌木，极高的仙人掌会压缩其他植株。

检查原图九株独立，不跨格，无文字。植株可填满格子，脚本按参照的中位尺寸缩回。将 preview.png 和参照等比例对照，检查描边、果实和花心是否保留，清点孤立像素。

固定画布、缩放或限色见 [split_sprites.py](scripts/split_sprites.py) 的 `--help`。保留小色点时关闭减色，限色时建议 24–32 色。[模型实测](references/results.md)
