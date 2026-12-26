---
name: terrain-tile-3x3
description: 参照现有素材用 LibTV 生成 3×3 像素地形方块、地砖或图标，按原生大小与蒙版切图、减色。
---

# 等距地块

按[批次工具](../README.md)运行 `Terrain`，每批 9 行。选画布尺寸和轮廓一致的参照。第一行决定原生尺寸和轮廓。水晶等允许超出轮廓的素材切图时加 `-SizeOnly`。

先看原图九块是否同机位、互不跨格、无字、白底或透明底。切分后对照 preview.png 与参照，检查材质可辨、顶面最亮、右面最暗、轮廓干净。

自定义尺寸与色数见 [split_tiles.py](scripts/split_tiles.py) 的 `--help`。改做平面俯视图可直接向 [generate.ps1](scripts/generate.ps1) 传 `-PromptFile`。[模型实测](references/results.md)
