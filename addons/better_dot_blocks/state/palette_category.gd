@tool
class_name BetterDotBlocksPaletteCategory
extends RefCounted
## Metadata describing one category cell in the two-column Droplet palette header.

var category_id: String = ""
var display_title: String = ""
var accent_color: Color = Color.WHITE


func _init(
	initial_category_id: String = "",
	initial_display_title: String = "",
	initial_accent_color: Color = Color.WHITE
) -> void:
	category_id = initial_category_id
	display_title = initial_display_title
	accent_color = initial_accent_color
