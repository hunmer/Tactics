class_name SrpgActionSlot
extends PixelButton


func set_skill(image: Texture2D, mp: int, cooldown: int = 0) -> void:
	_set_slot(image, "%d MP" % maxi(mp, 0), "%d 回合" % cooldown if cooldown > 0 else "")


func set_item(image: Texture2D, quantity: int) -> void:
	_set_slot(image, "×%d" % maxi(quantity, 0), "耗尽" if quantity <= 0 else "")


func _set_slot(image: Texture2D, amount: String, reason: String) -> void:
	$Artwork.texture = image
	$Amount.text = amount
	disabled = not reason.is_empty() or image == null
	$Shade.visible = disabled
	$Reason.text = reason if image != null else "缺图"
	$Reason.visible = disabled
	$Amount.visible = not disabled
