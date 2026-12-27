## 整备页和战棋画廊共用图集。前十格按属性顺序，后六格按评级顺序。
extends RefCounted

const LABELS := {
	"hp": "生命", "mp": "法力", "str": "力量", "mag": "魔力", "skl": "技巧",
	"spd": "速度", "luk": "幸运", "def": "防御", "res": "抗性", "mov": "移动",
}
const SHEET := preload("res://assets/ui/prep_stats.png")
const GRADES := ["E", "D", "C", "B", "A", "S"]


static func icon(index: int, size: int = 26) -> TextureRect:
	var tile := AtlasTexture.new()
	tile.atlas = SHEET
	tile.region = Rect2(index % 4 * 256, index / 4 * 256, 256, 256)
	tile.filter_clip = true
	# 画廊只对 SrpgArtwork 换色和翻转，评级保留原色和字母方向。
	var art: TextureRect = SrpgArtwork.new() if index < LABELS.size() else TextureRect.new()
	art.texture = tile
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	art.custom_minimum_size = Vector2.ONE * size
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return art
