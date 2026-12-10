@tool
class_name BetterDotBlocksPaletteCategory
extends RefCounted
## Metadata describing one category cell in the two-column Droplet palette header.

const FILTER_TAG_CORE: String = "core"
const FILTER_TAG_CUSTOM: String = "custom"
const DEFAULT_PRESET_SOURCE_NAME: String = "Core GDScript"
## Same prefixes the bundled preset block labels use (e.g. "CB2D move () steps").
const NODE_TAG_ABBREVIATIONS_BY_TAG: Dictionary = {
	"Node2D": "N2D",
	"CharacterBody2D": "CB2D",
	"Node3D": "N3D",
	"CharacterBody3D": "CB3D",
}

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


## Drops a trailing node-type tag (e.g. "Motion CharacterBody2D" -> "Motion"), which the palette
## filter already conveys and which otherwise gets clipped in the narrow two-column grid.
func resolve_short_title() -> String:
	if node_filter_tag == FILTER_TAG_CORE or node_filter_tag == FILTER_TAG_CUSTOM:
		return display_title
	var node_tag_suffix: String = " " + node_filter_tag
	if not display_title.ends_with(node_tag_suffix):
		return display_title
	return display_title.trim_suffix(node_tag_suffix)


## Short title plus a compact node-type tag, for when the short title alone would be ambiguous.
func resolve_abbreviated_title() -> String:
	var short_title: String = resolve_short_title()
	if short_title == display_title:
		return display_title
	var abbreviation: String = str(NODE_TAG_ABBREVIATIONS_BY_TAG.get(node_filter_tag, node_filter_tag))
	return short_title + " " + abbreviation
