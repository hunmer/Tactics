## Web 的画布可能是设备像素的两三倍，断点按 CSS 视口计算。
extends RefCounted

const PHONE_SHORT_EDGE := 540
const LANDSCAPE_SCALE := 1.25


static func is_phone(pixels: Vector2i) -> bool:
	if OS.has_feature("mobile"):
		return true
	if OS.has_feature("web"):
		var browser := JavaScriptBridge.get_interface("window")
		pixels = Vector2i(browser.innerWidth, browser.innerHeight)
	return mini(pixels.x, pixels.y) <= PHONE_SHORT_EDGE


static func scale_for(window: Window) -> float:
	# 独立预览和嵌入工具指定了自己的逻辑尺寸，不叠加手机缩放。
	var pixels := window.size
	if pixels.x <= pixels.y or not is_phone(pixels):
		return 1.0
	var base := Vector2i(
		ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height")
	)
	if window.content_scale_mode != Window.CONTENT_SCALE_MODE_CANVAS_ITEMS or window.content_scale_size != base:
		return 1.0
	return LANDSCAPE_SCALE
