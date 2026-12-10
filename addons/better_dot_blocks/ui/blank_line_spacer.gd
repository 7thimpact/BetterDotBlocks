@tool
class_name BetterDotBlocksBlankLineSpacer
extends Control
## Empty source line between blocks. Keeps its blank-line node so the gutter can number it
## the way the text editor does, instead of the numbering silently skipping (1, 3, 5...).

const VERTICAL_CENTER_FRACTION: float = 0.5

## Nullable because palette previews and tests may build spacers without a document node.
var bound_node: BetterDotBlocksNode = null


func _init(blank_line_node: BetterDotBlocksNode = null, height_pixels: float = 0.0) -> void:
	bound_node = blank_line_node
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0.0, height_pixels)


func collect_line_marker(markers: Array[BetterDotBlocksBlockWidget.LineNumberMarker]) -> void:
	if bound_node == null or not is_visible_in_tree():
		return
	var vertical_center_global_pixels: float = global_position.y + (size.y * VERTICAL_CENTER_FRACTION)
	markers.append(
		BetterDotBlocksBlockWidget.LineNumberMarker.new(
			bound_node.structure.line_number,
			vertical_center_global_pixels
		)
	)
