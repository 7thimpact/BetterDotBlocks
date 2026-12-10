@tool
class_name BetterDotBlocksPolygonGeometry
extends RefCounted
## Computes clockwise beveled Droplet polygons and drop-slot highlight polylines scaled by zoom.

const MINIMUM_BEVEL_SPAN_MULTIPLIER: float = 4.0
const HEADER_BEVEL_MARGIN_MULTIPLIER: float = 3.0
const VALUE_END_MAXIMUM_DEPTH_PIXELS: float = 8.0
const MINIMUM_VALUE_END_DEPTH_PIXELS: float = 1.0
const MINIMUM_VALUE_WIDTH_MULTIPLIER: float = 2.5
const ROUNDED_CORNER_SEGMENT_COUNT: int = 5
const HALF_PI_RADIANS: float = PI * 0.5
const HALF_FRACTION: float = 0.5


## Scratch-style reporter: a rounded value block whose ends curve like a capsule.
static func build_value_polygon(
	width_pixels: float,
	height_pixels: float,
	scale_fraction: float = 1.0
) -> PackedVector2Array:
	var corner_radius_pixels: float = _resolve_value_end_depth_pixels(height_pixels, scale_fraction)
	var clamped_width_pixels: float = maxf(width_pixels, corner_radius_pixels * MINIMUM_VALUE_WIDTH_MULTIPLIER)
	var corner_centers: Array[Vector2] = [
		Vector2(clamped_width_pixels - corner_radius_pixels, corner_radius_pixels),
		Vector2(clamped_width_pixels - corner_radius_pixels, height_pixels - corner_radius_pixels),
		Vector2(corner_radius_pixels, height_pixels - corner_radius_pixels),
		Vector2(corner_radius_pixels, corner_radius_pixels),
	]
	var polygon_points: PackedVector2Array = PackedVector2Array()
	for corner_index: int in range(corner_centers.size()):
		var start_angle_radians: float = -HALF_PI_RADIANS + (HALF_PI_RADIANS * float(corner_index))
		_append_corner_arc(polygon_points, corner_centers[corner_index], corner_radius_pixels, start_angle_radians)
	return _remove_repeated_points(polygon_points)


## Scratch-style boolean: a hexagon whose left and right ends come to a point.
static func build_boolean_polygon(
	width_pixels: float,
	height_pixels: float,
	scale_fraction: float = 1.0
) -> PackedVector2Array:
	var point_depth_pixels: float = _resolve_value_end_depth_pixels(height_pixels, scale_fraction)
	var clamped_width_pixels: float = maxf(width_pixels, point_depth_pixels * MINIMUM_VALUE_WIDTH_MULTIPLIER)
	var middle_height_pixels: float = height_pixels * HALF_FRACTION
	return PackedVector2Array([
		Vector2(point_depth_pixels, 0.0),
		Vector2(clamped_width_pixels - point_depth_pixels, 0.0),
		Vector2(clamped_width_pixels, middle_height_pixels),
		Vector2(clamped_width_pixels - point_depth_pixels, height_pixels),
		Vector2(point_depth_pixels, height_pixels),
		Vector2(0.0, middle_height_pixels),
	])


static func _resolve_value_end_depth_pixels(height_pixels: float, scale_fraction: float) -> float:
	var maximum_depth_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		VALUE_END_MAXIMUM_DEPTH_PIXELS,
		scale_fraction
	)
	return maxf(MINIMUM_VALUE_END_DEPTH_PIXELS, minf(height_pixels * HALF_FRACTION, maximum_depth_pixels))


static func _append_corner_arc(
	polygon_points: PackedVector2Array,
	corner_center: Vector2,
	corner_radius_pixels: float,
	start_angle_radians: float
) -> void:
	for segment_index: int in range(ROUNDED_CORNER_SEGMENT_COUNT + 1):
		var segment_fraction: float = float(segment_index) / float(ROUNDED_CORNER_SEGMENT_COUNT)
		var angle_radians: float = start_angle_radians + (HALF_PI_RADIANS * segment_fraction)
		polygon_points.append(corner_center + (Vector2.from_angle(angle_radians) * corner_radius_pixels))


# Fully rounded ends make neighbouring arcs meet at the same point, which triangulation rejects.
static func _remove_repeated_points(polygon_points: PackedVector2Array) -> PackedVector2Array:
	var unique_points: PackedVector2Array = PackedVector2Array()
	for polygon_point: Vector2 in polygon_points:
		if unique_points.is_empty() or not unique_points[unique_points.size() - 1].is_equal_approx(polygon_point):
			unique_points.append(polygon_point)
	if unique_points.size() > 1 and unique_points[0].is_equal_approx(unique_points[unique_points.size() - 1]):
		unique_points.remove_at(unique_points.size() - 1)
	return unique_points


static func build_statement_polygon(
	width_pixels: float,
	body_height_pixels: float,
	scale_fraction: float = 1.0
) -> PackedVector2Array:
	var bevel_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.BEVEL_CLIP_PIXELS,
		scale_fraction
	)
	var tab_offset_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.PUZZLE_TAB_OFFSET_PIXELS,
		scale_fraction
	)
	var tab_width_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.PUZZLE_TAB_WIDTH_PIXELS,
		scale_fraction
	)
	var minimum_width_pixels: float = (
		tab_offset_pixels + tab_width_pixels + (bevel_pixels * HEADER_BEVEL_MARGIN_MULTIPLIER)
	)
	var clamped_width_pixels: float = maxf(width_pixels, minimum_width_pixels)
	var clamped_height_pixels: float = maxf(
		body_height_pixels,
		bevel_pixels * MINIMUM_BEVEL_SPAN_MULTIPLIER
	)

	var points: PackedVector2Array = PackedVector2Array()
	points.append(Vector2(bevel_pixels, 0.0))
	_append_top_notch_left_to_right(points, tab_offset_pixels, 0.0, scale_fraction)
	points.append(Vector2(clamped_width_pixels - bevel_pixels, 0.0))
	points.append(Vector2(clamped_width_pixels, bevel_pixels))
	points.append(Vector2(clamped_width_pixels, clamped_height_pixels - bevel_pixels))
	points.append(Vector2(clamped_width_pixels - bevel_pixels, clamped_height_pixels))
	_append_bottom_tab_right_to_left(points, tab_offset_pixels, clamped_height_pixels, scale_fraction)
	points.append(Vector2(bevel_pixels, clamped_height_pixels))
	points.append(Vector2(0.0, clamped_height_pixels - bevel_pixels))
	points.append(Vector2(0.0, bevel_pixels))
	return points


static func build_compound_polygon(
	header_width_pixels: float,
	header_height_pixels: float,
	inner_body_height_pixels: float,
	tongue_width_pixels: float,
	scale_fraction: float = 1.0
) -> PackedVector2Array:
	var bevel_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.BEVEL_CLIP_PIXELS,
		scale_fraction
	)
	var spine_width_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.INDENT_SPINE_WIDTH_PIXELS,
		scale_fraction
	)
	var tongue_height_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.INDENT_TONGUE_HEIGHT_PIXELS,
		scale_fraction
	)
	var tab_offset_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.PUZZLE_TAB_OFFSET_PIXELS,
		scale_fraction
	)
	var tab_width_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.PUZZLE_TAB_WIDTH_PIXELS,
		scale_fraction
	)
	var minimum_body_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.INDENT_MINIMUM_BODY_HEIGHT_PIXELS,
		scale_fraction
	)
	var minimum_tongue_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.INDENT_MINIMUM_TONGUE_WIDTH_PIXELS,
		scale_fraction
	)

	var minimum_header_width_pixels: float = (
		spine_width_pixels + tab_offset_pixels + tab_width_pixels + (bevel_pixels * HEADER_BEVEL_MARGIN_MULTIPLIER)
	)
	var safe_header_width_pixels: float = maxf(header_width_pixels, minimum_header_width_pixels)
	var safe_header_height_pixels: float = maxf(
		header_height_pixels,
		bevel_pixels * MINIMUM_BEVEL_SPAN_MULTIPLIER
	)
	var safe_body_height_pixels: float = maxf(inner_body_height_pixels, minimum_body_pixels)
	var safe_tongue_width_pixels: float = maxf(tongue_width_pixels, minimum_tongue_pixels)
	var floor_vertical_pixels: float = safe_header_height_pixels + safe_body_height_pixels
	var bottom_vertical_pixels: float = floor_vertical_pixels + tongue_height_pixels

	var points: PackedVector2Array = PackedVector2Array()
	points.append(Vector2(bevel_pixels, 0.0))
	_append_top_notch_left_to_right(points, tab_offset_pixels, 0.0, scale_fraction)
	points.append(Vector2(safe_header_width_pixels - bevel_pixels, 0.0))
	points.append(Vector2(safe_header_width_pixels, bevel_pixels))
	points.append(Vector2(safe_header_width_pixels, safe_header_height_pixels - bevel_pixels))
	points.append(Vector2(safe_header_width_pixels - bevel_pixels, safe_header_height_pixels))
	_append_bottom_tab_right_to_left(
		points,
		spine_width_pixels + tab_offset_pixels,
		safe_header_height_pixels,
		scale_fraction
	)
	points.append(Vector2(spine_width_pixels + bevel_pixels, safe_header_height_pixels))
	points.append(Vector2(spine_width_pixels, safe_header_height_pixels + bevel_pixels))
	points.append(Vector2(spine_width_pixels, floor_vertical_pixels - bevel_pixels))
	points.append(Vector2(spine_width_pixels + bevel_pixels, floor_vertical_pixels))
	points.append(Vector2(safe_tongue_width_pixels - bevel_pixels, floor_vertical_pixels))
	points.append(Vector2(safe_tongue_width_pixels, floor_vertical_pixels + bevel_pixels))
	points.append(Vector2(safe_tongue_width_pixels, bottom_vertical_pixels - bevel_pixels))
	points.append(Vector2(safe_tongue_width_pixels - bevel_pixels, bottom_vertical_pixels))
	_append_bottom_tab_right_to_left(points, tab_offset_pixels, bottom_vertical_pixels, scale_fraction)
	points.append(Vector2(bevel_pixels, bottom_vertical_pixels))
	points.append(Vector2(0.0, bottom_vertical_pixels - bevel_pixels))
	points.append(Vector2(0.0, bevel_pixels))
	return points


static func build_drop_highlight_polyline(
	origin_point_pixels: Vector2,
	bar_width_pixels: float,
	scale_fraction: float = 1.0
) -> PackedVector2Array:
	var tab_offset_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.PUZZLE_TAB_OFFSET_PIXELS,
		scale_fraction
	)
	var tab_width_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.PUZZLE_TAB_WIDTH_PIXELS,
		scale_fraction
	)
	var minimum_span_pixels: float = tab_offset_pixels + tab_width_pixels + tab_offset_pixels
	var clamped_width_pixels: float = maxf(bar_width_pixels, minimum_span_pixels)

	var points: PackedVector2Array = PackedVector2Array()
	points.append(origin_point_pixels)
	_append_top_notch_left_to_right(
		points,
		origin_point_pixels.x + tab_offset_pixels,
		origin_point_pixels.y,
		scale_fraction
	)
	points.append(Vector2(origin_point_pixels.x + clamped_width_pixels, origin_point_pixels.y))
	return points


static func build_closed_outline(polygon_points: PackedVector2Array) -> PackedVector2Array:
	var closed_points: PackedVector2Array = polygon_points.duplicate()
	if not closed_points.is_empty():
		closed_points.append(closed_points[0])
	return closed_points


static func _append_top_notch_left_to_right(
	points: PackedVector2Array,
	offset_horizontal_pixels: float,
	top_vertical_pixels: float,
	scale_fraction: float
) -> void:
	var tab_width_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.PUZZLE_TAB_WIDTH_PIXELS,
		scale_fraction
	)
	var tab_height_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.PUZZLE_TAB_HEIGHT_PIXELS,
		scale_fraction
	)
	var tab_slant_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.PUZZLE_TAB_SLANT_PIXELS,
		scale_fraction
	)

	points.append(Vector2(offset_horizontal_pixels, top_vertical_pixels))
	points.append(
		Vector2(offset_horizontal_pixels + tab_slant_pixels, top_vertical_pixels + tab_height_pixels)
	)
	points.append(
		Vector2(
			offset_horizontal_pixels + tab_width_pixels - tab_slant_pixels,
			top_vertical_pixels + tab_height_pixels
		)
	)
	points.append(Vector2(offset_horizontal_pixels + tab_width_pixels, top_vertical_pixels))


static func _append_bottom_tab_right_to_left(
	points: PackedVector2Array,
	offset_horizontal_pixels: float,
	bottom_vertical_pixels: float,
	scale_fraction: float
) -> void:
	var tab_width_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.PUZZLE_TAB_WIDTH_PIXELS,
		scale_fraction
	)
	var tab_height_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.PUZZLE_TAB_HEIGHT_PIXELS,
		scale_fraction
	)
	var tab_slant_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.PUZZLE_TAB_SLANT_PIXELS,
		scale_fraction
	)

	points.append(Vector2(offset_horizontal_pixels + tab_width_pixels, bottom_vertical_pixels))
	points.append(
		Vector2(
			offset_horizontal_pixels + tab_width_pixels - tab_slant_pixels,
			bottom_vertical_pixels + tab_height_pixels
		)
	)
	points.append(
		Vector2(offset_horizontal_pixels + tab_slant_pixels, bottom_vertical_pixels + tab_height_pixels)
	)
	points.append(Vector2(offset_horizontal_pixels, bottom_vertical_pixels))
