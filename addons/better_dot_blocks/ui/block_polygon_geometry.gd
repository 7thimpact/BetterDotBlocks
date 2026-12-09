@tool
class_name BetterDotBlocksPolygonGeometry
extends RefCounted
## Computes clockwise beveled Droplet polygons for statement, value, and compound blocks.


static func build_value_polygon(width_pixels: float, height_pixels: float) -> PackedVector2Array:
	var bevel_pixels: float = BetterDotBlocksPaletteTheme.BEVEL_CLIP_PIXELS
	var clamped_width: float = maxf(width_pixels, bevel_pixels * 4.0)
	var clamped_height: float = maxf(height_pixels, bevel_pixels * 4.0)

	var points: PackedVector2Array = PackedVector2Array([
		Vector2(bevel_pixels, 0.0),
		Vector2(clamped_width - bevel_pixels, 0.0),
		Vector2(clamped_width, bevel_pixels),
		Vector2(clamped_width, clamped_height - bevel_pixels),
		Vector2(clamped_width - bevel_pixels, clamped_height),
		Vector2(bevel_pixels, clamped_height),
		Vector2(0.0, clamped_height - bevel_pixels),
		Vector2(0.0, bevel_pixels),
	])
	return points


static func build_statement_polygon(
	width_pixels: float,
	body_height_pixels: float
) -> PackedVector2Array:
	var bevel_pixels: float = BetterDotBlocksPaletteTheme.BEVEL_CLIP_PIXELS
	var tab_offset: float = BetterDotBlocksPaletteTheme.PUZZLE_TAB_OFFSET_PIXELS
	var tab_width: float = BetterDotBlocksPaletteTheme.PUZZLE_TAB_WIDTH_PIXELS
	var minimum_width: float = tab_offset + tab_width + bevel_pixels * 3.0
	var clamped_width: float = maxf(width_pixels, minimum_width)
	var clamped_height: float = maxf(body_height_pixels, bevel_pixels * 4.0)

	var points: PackedVector2Array = PackedVector2Array()
	points.append(Vector2(bevel_pixels, 0.0))
	_append_top_notch_left_to_right(points, tab_offset, 0.0)
	points.append(Vector2(clamped_width - bevel_pixels, 0.0))
	points.append(Vector2(clamped_width, bevel_pixels))
	points.append(Vector2(clamped_width, clamped_height - bevel_pixels))
	points.append(Vector2(clamped_width - bevel_pixels, clamped_height))
	_append_bottom_tab_right_to_left(points, tab_offset, clamped_height)
	points.append(Vector2(bevel_pixels, clamped_height))
	points.append(Vector2(0.0, clamped_height - bevel_pixels))
	points.append(Vector2(0.0, bevel_pixels))
	return points


static func build_compound_polygon(
	header_width_pixels: float,
	header_height_pixels: float,
	inner_body_height_pixels: float,
	tongue_width_pixels: float
) -> PackedVector2Array:
	var bevel_pixels: float = BetterDotBlocksPaletteTheme.BEVEL_CLIP_PIXELS
	var spine_width: float = BetterDotBlocksPaletteTheme.INDENT_SPINE_WIDTH_PIXELS
	var tongue_height: float = BetterDotBlocksPaletteTheme.INDENT_TONGUE_HEIGHT_PIXELS
	var tab_offset: float = BetterDotBlocksPaletteTheme.PUZZLE_TAB_OFFSET_PIXELS
	var tab_width: float = BetterDotBlocksPaletteTheme.PUZZLE_TAB_WIDTH_PIXELS

	var minimum_header_width: float = spine_width + tab_offset + tab_width + bevel_pixels * 3.0
	var safe_header_width: float = maxf(header_width_pixels, minimum_header_width)
	var safe_header_height: float = maxf(header_height_pixels, bevel_pixels * 4.0)
	var safe_body_height: float = maxf(
		inner_body_height_pixels,
		BetterDotBlocksPaletteTheme.INDENT_MINIMUM_BODY_HEIGHT_PIXELS
	)
	var safe_tongue_width: float = maxf(
		tongue_width_pixels,
		BetterDotBlocksPaletteTheme.INDENT_MINIMUM_TONGUE_WIDTH_PIXELS
	)
	var floor_vertical: float = safe_header_height + safe_body_height
	var bottom_vertical: float = floor_vertical + tongue_height

	var points: PackedVector2Array = PackedVector2Array()
	points.append(Vector2(bevel_pixels, 0.0))
	_append_top_notch_left_to_right(points, tab_offset, 0.0)
	points.append(Vector2(safe_header_width - bevel_pixels, 0.0))
	points.append(Vector2(safe_header_width, bevel_pixels))
	points.append(Vector2(safe_header_width, safe_header_height - bevel_pixels))
	points.append(Vector2(safe_header_width - bevel_pixels, safe_header_height))
	_append_bottom_tab_right_to_left(points, spine_width + tab_offset, safe_header_height)
	points.append(Vector2(spine_width + bevel_pixels, safe_header_height))
	points.append(Vector2(spine_width, safe_header_height + bevel_pixels))
	points.append(Vector2(spine_width, floor_vertical - bevel_pixels))
	points.append(Vector2(spine_width + bevel_pixels, floor_vertical))
	points.append(Vector2(safe_tongue_width - bevel_pixels, floor_vertical))
	points.append(Vector2(safe_tongue_width, floor_vertical + bevel_pixels))
	points.append(Vector2(safe_tongue_width, bottom_vertical - bevel_pixels))
	points.append(Vector2(safe_tongue_width - bevel_pixels, bottom_vertical))
	_append_bottom_tab_right_to_left(points, tab_offset, bottom_vertical)
	points.append(Vector2(bevel_pixels, bottom_vertical))
	points.append(Vector2(0.0, bottom_vertical - bevel_pixels))
	points.append(Vector2(0.0, bevel_pixels))
	return points


static func build_closed_outline(polygon_points: PackedVector2Array) -> PackedVector2Array:
	var closed_points: PackedVector2Array = polygon_points.duplicate()
	if not closed_points.is_empty():
		closed_points.append(closed_points[0])
	return closed_points


static func _append_top_notch_left_to_right(
	points: PackedVector2Array,
	offset_horizontal: float,
	top_vertical: float
) -> void:
	var tab_width: float = BetterDotBlocksPaletteTheme.PUZZLE_TAB_WIDTH_PIXELS
	var tab_height: float = BetterDotBlocksPaletteTheme.PUZZLE_TAB_HEIGHT_PIXELS
	var tab_slant: float = BetterDotBlocksPaletteTheme.PUZZLE_TAB_SLANT_PIXELS

	points.append(Vector2(offset_horizontal, top_vertical))
	points.append(Vector2(offset_horizontal + tab_slant, top_vertical + tab_height))
	points.append(Vector2(offset_horizontal + tab_width - tab_slant, top_vertical + tab_height))
	points.append(Vector2(offset_horizontal + tab_width, top_vertical))


static func _append_bottom_tab_right_to_left(
	points: PackedVector2Array,
	offset_horizontal: float,
	bottom_vertical: float
) -> void:
	var tab_width: float = BetterDotBlocksPaletteTheme.PUZZLE_TAB_WIDTH_PIXELS
	var tab_height: float = BetterDotBlocksPaletteTheme.PUZZLE_TAB_HEIGHT_PIXELS
	var tab_slant: float = BetterDotBlocksPaletteTheme.PUZZLE_TAB_SLANT_PIXELS

	points.append(Vector2(offset_horizontal + tab_width, bottom_vertical))
	points.append(Vector2(offset_horizontal + tab_width - tab_slant, bottom_vertical + tab_height))
	points.append(Vector2(offset_horizontal + tab_slant, bottom_vertical + tab_height))
	points.append(Vector2(offset_horizontal, bottom_vertical))
