@tool
class_name BetterDotBlocksPaletteCategory
extends RefCounted
## Metadata describing one category cell in the two-column Droplet palette header.

const FILTER_TAG_CORE: String = "core"
const FILTER_TAG_CUSTOM: String = "custom"
const DEFAULT_PRESET_SOURCE_NAME: String = "Core GDScript"

var category_id: String = ""
var display_title: String = ""
var accent_color: Color = Color.WHITE
var node_filter_tag: String = FILTER_TAG_CORE
var source_preset_name: String = DEFAULT_PRESET_SOURCE_NAME


func _init(
	initial_category_id: String = "",
	initial_display_title: String = "",
	initial_accent_color: Color = Color.WHITE,
	initial_node_filter_tag: String = FILTER_TAG_CORE,
	initial_source_preset_name: String = DEFAULT_PRESET_SOURCE_NAME
) -> void:
	category_id = initial_category_id
	display_title = initial_display_title
	accent_color = initial_accent_color
	node_filter_tag = initial_node_filter_tag
	source_preset_name = initial_source_preset_name
