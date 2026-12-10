@tool
class_name BetterDotBlocksPaletteTheme
extends RefCounted
## Single source of truth for Droplet dark/light theme colors, compact block geometry, and zoom scaling.

const OUTPUT_COLOR: Color = Color("#81d4fa")
const VARIABLES_COLOR: Color = Color("#90caf9")
const FUNCTIONS_COLOR: Color = Color("#ce93d8")
const LOGIC_COLOR: Color = Color("#80cbc4")
const OPERATORS_COLOR: Color = Color("#a5d6a7")
const CONTROL_FLOW_COLOR: Color = Color("#ffcc80")
const STRUCTURE_OR_RAW_COLOR: Color = Color("#cfd8dc")
const CLASSES_COLOR: Color = Color("#b39ddb")
const COMMENT_BLOCK_COLOR: Color = Color("#d7dde2")
## Muted like comments in Godot's text editor, so a note beside a block reads as secondary.
const TRAILING_COMMENT_TEXT_COLOR: Color = Color("#6a7781")
const DARK_TRAILING_COMMENT_TEXT_COLOR: Color = Color("#8d9aa5")
const TRAILING_COMMENT_GAP_PIXELS: int = 10

const MOTION_CATEGORY_COLOR: Color = Color("#7cc0ff")
const LOOKS_CATEGORY_COLOR: Color = Color("#c39ef3")
const SOUND_CATEGORY_COLOR: Color = Color("#f49ac1")
const EVENTS_CATEGORY_COLOR: Color = Color("#ffe082")
const SENSING_CATEGORY_COLOR: Color = Color("#80deea")
const LISTS_CATEGORY_COLOR: Color = Color("#ffab91")
const PRESET_VARIABLES_COLOR: Color = Color("#ffb74d")
const PINNED_CATEGORY_COLOR: Color = Color("#ffd54f")

# Light-theme surfaces (kept as constants for backwards compatibility and light mode)
const SURFACE_WHITE_COLOR: Color = Color("#ffffff")
const PALETTE_HOVER_SURFACE_COLOR: Color = Color("#f3f6f9")
const PALETTE_UNSELECTED_TEXT_COLOR: Color = Color("#444b54")
const PALETTE_SELECTED_TEXT_COLOR: Color = Color("#ffffff")
const PALETTE_DIVIDER_COLOR: Color = Color("#22262c")
const PANEL_BORDER_COLOR: Color = Color("#c8ccd0")
const GUTTER_BACKGROUND_COLOR: Color = Color("#ebebeb")
const GUTTER_TEXT_COLOR: Color = Color("#6c737c")

# Dark-theme surfaces matching Godot 4's default dark ScriptEditor
const DARK_CANVAS_SURFACE_COLOR: Color = Color("#1d2229")
const DARK_PALETTE_SURFACE_COLOR: Color = Color("#232831")
const DARK_PALETTE_HOVER_SURFACE_COLOR: Color = Color("#2c333f")
const DARK_UNSELECTED_TEXT_COLOR: Color = Color("#d7dee8")
const DARK_DIVIDER_COLOR: Color = Color("#111419")
const DARK_PANEL_BORDER_COLOR: Color = Color("#373f4c")
const DARK_GUTTER_BACKGROUND_COLOR: Color = Color("#171b21")
const DARK_GUTTER_TEXT_COLOR: Color = Color("#7d8694")

const BLOCK_TEXT_COLOR: Color = Color("#15191e")
const DARK_MODE_BLOCK_DIM_FRACTION: float = 0.08
const DRAG_GHOST_GRAY_LIGHT_COLOR: Color = Color("#d5dade")
const DRAG_GHOST_GRAY_DARK_COLOR: Color = Color("#353c47")

const SOCKET_BACKGROUND_COLOR: Color = Color("#ffffff")
const DARK_SOCKET_BACKGROUND_COLOR: Color = Color("#161a20")
const SOCKET_TEXT_COLOR: Color = Color("#11151a")
const DARK_SOCKET_TEXT_COLOR: Color = Color("#eef3f8")
const SOCKET_PLACEHOLDER_COLOR: Color = Color("#7e8894")
const DARK_SOCKET_PLACEHOLDER_COLOR: Color = Color("#748091")
const SOCKET_BORDER_COLOR: Color = Color("#6c7d8e")
const DARK_SOCKET_BORDER_COLOR: Color = Color("#4a5668")

const ACTIVE_CONTAINER_HIGHLIGHT_COLOR: Color = Color("#2196f3")
const DROP_HIGHLIGHT_BAR_COLOR: Color = Color("#ff9800")
const DROP_SOCKET_HIGHLIGHT_COLOR: Color = Color("#ffab00")
const TRASH_OVERLAY_COLOR: Color = Color(0.85, 0.22, 0.22, 0.18)
const TRASH_BORDER_COLOR: Color = Color("#ef5350")
const DROP_ZONE_HINT_BACKGROUND_COLOR: Color = Color(1.0, 1.0, 1.0, 0.55)

# GDScript error feedback; dark variants are lighter so they keep contrast on dark surfaces.
const ERROR_ACCENT_COLOR: Color = Color("#d32f2f")
const DARK_ERROR_ACCENT_COLOR: Color = Color("#ff6b6b")
const ERROR_STRIP_BACKGROUND_COLOR: Color = Color("#fdecea")
const DARK_ERROR_STRIP_BACKGROUND_COLOR: Color = Color("#3d2428")
const ERROR_STRIP_TEXT_COLOR: Color = Color("#a31515")
const DARK_ERROR_STRIP_TEXT_COLOR: Color = Color("#ffb4ab")
const WARNING_MUTED_TEXT_COLOR: Color = Color("#8a6a14")
const DARK_WARNING_MUTED_TEXT_COLOR: Color = Color("#bfa46a")
const WARNING_DOT_COLOR: Color = Color("#e0a800")
const DARK_WARNING_DOT_COLOR: Color = Color("#ffcc33")
const ERROR_OUTLINE_WIDTH_PIXELS: float = 2.4

# Window-adjusted viewport and palette proportions (Issue #5)
const PALETTE_DEFAULT_WIDTH_PIXELS: int = 260
const PALETTE_MINIMUM_WIDTH_PIXELS: int = 220
const PALETTE_MAXIMUM_WIDTH_PIXELS: int = 340
const PALETTE_WIDTH_WINDOW_FRACTION: float = 0.23
## In narrow Script tabs the canvas keeps priority, even below the scaled minimum palette width.
const PALETTE_MAXIMUM_WINDOW_FRACTION: float = 0.4
const CATEGORY_GRID_COLUMN_COUNT: int = 2
const CATEGORY_CELL_HEIGHT_PIXELS: int = 28
const CATEGORY_COLOR_BAR_WIDTH_PIXELS: int = 9
const CATEGORY_CELL_GAP_PIXELS: int = 3
const CATEGORY_DIVIDER_HEIGHT_PIXELS: int = 2

# Compact Droplet geometry (Issue #4 & #8: tight text-height blocks without bulky chrome)
const GUTTER_MINIMUM_WIDTH_PIXELS: int = 44
const CANVAS_PADDING_PIXELS: int = 12
const PALETTE_DRAWER_PADDING_PIXELS: int = 8
const BLOCK_STACK_SPACING_PIXELS: int = 1
## Tall enough for a gutter line number, so runs of blank lines do not stack their numbers on top of each other.
const BLANK_LINE_HEIGHT_PIXELS: float = 18.0
const PALETTE_BLOCK_SPACING_PIXELS: int = 6

const BEVEL_CLIP_PIXELS: float = 3.0
const PUZZLE_TAB_OFFSET_PIXELS: float = 10.0
const PUZZLE_TAB_WIDTH_PIXELS: float = 14.0
const PUZZLE_TAB_HEIGHT_PIXELS: float = 4.0
const PUZZLE_TAB_SLANT_PIXELS: float = 2.2

const INDENT_SPINE_WIDTH_PIXELS: float = 18.0
const INDENT_TONGUE_HEIGHT_PIXELS: float = 9.0
const INDENT_MINIMUM_BODY_HEIGHT_PIXELS: float = 22.0
const INDENT_MINIMUM_TONGUE_WIDTH_PIXELS: float = 96.0

const BLOCK_HORIZONTAL_PADDING_PIXELS: int = 6
const BLOCK_VERTICAL_PADDING_PIXELS: int = 2
const BLOCK_ELEMENT_GAP_PIXELS: int = 1
const BLOCK_OUTLINE_WIDTH_PIXELS: float = 1.2
const BLOCK_BORDER_DARKEN_FRACTION: float = 0.36
const SELECTED_OUTLINE_WIDTH_PIXELS: float = 2.2

const SOCKET_MINIMUM_WIDTH_PIXELS: int = 22
const SOCKET_HORIZONTAL_PADDING_PIXELS: int = 4
const SOCKET_VERTICAL_PADDING_PIXELS: int = 1
const SOCKET_CORNER_RADIUS_PIXELS: int = 3
const SOCKET_BORDER_WIDTH_PIXELS: int = 1
const APPROXIMATE_CHARACTER_WIDTH_PIXELS: int = 8

const MAX_DROP_DISTANCE_PIXELS: float = 90.0
const DROP_HIGHLIGHT_THICKNESS_PIXELS: float = 4.0

const CODE_FONT_SIZE_PIXELS: int = 14
const CATEGORY_FONT_SIZE_PIXELS: int = 13
const ACTION_BUTTON_FONT_SIZE_PIXELS: int = 12


static func scale_pixels(base_pixels: float, scale_fraction: float) -> float:
	return base_pixels * maxf(0.5, scale_fraction)


static func scale_integer_pixels(base_pixels: int, scale_fraction: float) -> int:
	return maxi(1, int(roundf(float(base_pixels) * maxf(0.5, scale_fraction))))


static func compute_palette_width_pixels(
	workspace_width_pixels: float,
	scale_fraction: float
) -> float:
	var narrowest_width_pixels: float = compute_palette_minimum_width_pixels(
		workspace_width_pixels,
		scale_fraction
	)
	if workspace_width_pixels <= 0.0:
		return narrowest_width_pixels
	var widest_width_pixels: float = minf(
		scale_pixels(float(PALETTE_MAXIMUM_WIDTH_PIXELS), scale_fraction),
		workspace_width_pixels * PALETTE_MAXIMUM_WINDOW_FRACTION
	)
	return clampf(
		workspace_width_pixels * PALETTE_WIDTH_WINDOW_FRACTION,
		narrowest_width_pixels,
		maxf(narrowest_width_pixels, widest_width_pixels)
	)


static func compute_palette_minimum_width_pixels(
	workspace_width_pixels: float,
	scale_fraction: float
) -> float:
	var scaled_minimum_pixels: float = scale_pixels(
		float(PALETTE_MINIMUM_WIDTH_PIXELS),
		scale_fraction
	)
	if workspace_width_pixels <= 0.0:
		return scaled_minimum_pixels
	return minf(scaled_minimum_pixels, workspace_width_pixels * PALETTE_MAXIMUM_WINDOW_FRACTION)


static func resolve_canvas_surface_color(is_dark_theme: bool) -> Color:
	return DARK_CANVAS_SURFACE_COLOR if is_dark_theme else SURFACE_WHITE_COLOR


static func resolve_palette_surface_color(is_dark_theme: bool) -> Color:
	return DARK_PALETTE_SURFACE_COLOR if is_dark_theme else SURFACE_WHITE_COLOR


static func resolve_palette_hover_color(is_dark_theme: bool) -> Color:
	return DARK_PALETTE_HOVER_SURFACE_COLOR if is_dark_theme else PALETTE_HOVER_SURFACE_COLOR


static func resolve_unselected_category_text_color(is_dark_theme: bool) -> Color:
	return DARK_UNSELECTED_TEXT_COLOR if is_dark_theme else PALETTE_UNSELECTED_TEXT_COLOR


static func resolve_divider_color(is_dark_theme: bool) -> Color:
	return DARK_DIVIDER_COLOR if is_dark_theme else PALETTE_DIVIDER_COLOR


static func resolve_panel_border_color(is_dark_theme: bool) -> Color:
	return DARK_PANEL_BORDER_COLOR if is_dark_theme else PANEL_BORDER_COLOR


static func resolve_gutter_background_color(is_dark_theme: bool) -> Color:
	return DARK_GUTTER_BACKGROUND_COLOR if is_dark_theme else GUTTER_BACKGROUND_COLOR


static func resolve_gutter_text_color(is_dark_theme: bool) -> Color:
	return DARK_GUTTER_TEXT_COLOR if is_dark_theme else GUTTER_TEXT_COLOR


static func resolve_socket_background_color(is_dark_theme: bool) -> Color:
	return DARK_SOCKET_BACKGROUND_COLOR if is_dark_theme else SOCKET_BACKGROUND_COLOR


static func resolve_socket_text_color(is_dark_theme: bool) -> Color:
	return DARK_SOCKET_TEXT_COLOR if is_dark_theme else SOCKET_TEXT_COLOR


static func resolve_socket_placeholder_color(is_dark_theme: bool) -> Color:
	return DARK_SOCKET_PLACEHOLDER_COLOR if is_dark_theme else SOCKET_PLACEHOLDER_COLOR


static func resolve_socket_border_color(is_dark_theme: bool) -> Color:
	return DARK_SOCKET_BORDER_COLOR if is_dark_theme else SOCKET_BORDER_COLOR


static func resolve_error_accent_color(is_dark_theme: bool) -> Color:
	return DARK_ERROR_ACCENT_COLOR if is_dark_theme else ERROR_ACCENT_COLOR


static func resolve_error_strip_background_color(is_dark_theme: bool) -> Color:
	return DARK_ERROR_STRIP_BACKGROUND_COLOR if is_dark_theme else ERROR_STRIP_BACKGROUND_COLOR


static func resolve_error_strip_text_color(is_dark_theme: bool) -> Color:
	return DARK_ERROR_STRIP_TEXT_COLOR if is_dark_theme else ERROR_STRIP_TEXT_COLOR


static func resolve_trailing_comment_text_color(is_dark_theme: bool) -> Color:
	return DARK_TRAILING_COMMENT_TEXT_COLOR if is_dark_theme else TRAILING_COMMENT_TEXT_COLOR


static func resolve_warning_dot_color(is_dark_theme: bool) -> Color:
	return DARK_WARNING_DOT_COLOR if is_dark_theme else WARNING_DOT_COLOR


static func resolve_warning_muted_text_color(is_dark_theme: bool) -> Color:
	return DARK_WARNING_MUTED_TEXT_COLOR if is_dark_theme else WARNING_MUTED_TEXT_COLOR


static func resolve_drag_ghost_color(is_dark_theme: bool) -> Color:
	return DRAG_GHOST_GRAY_DARK_COLOR if is_dark_theme else DRAG_GHOST_GRAY_LIGHT_COLOR


static func resolve_block_fill_color(category_id: String, is_dark_theme: bool = false) -> Color:
	var base_color: Color = resolve_category_color(category_id)
	if is_dark_theme:
		return base_color.darkened(DARK_MODE_BLOCK_DIM_FRACTION)
	return base_color


static func resolve_category_color(category_id: String) -> Color:
	var normalized_id: String = category_id.to_lower()
	if normalized_id == "output":
		return OUTPUT_COLOR
	if normalized_id == "variables":
		return VARIABLES_COLOR
	if normalized_id == "functions":
		return FUNCTIONS_COLOR
	if normalized_id == "logic":
		return LOGIC_COLOR
	if normalized_id == "operators" or normalized_id.begins_with("operators_"):
		return OPERATORS_COLOR
	if normalized_id == "control_flow" or normalized_id.begins_with("control_"):
		return CONTROL_FLOW_COLOR
	if normalized_id == "comment":
		return COMMENT_BLOCK_COLOR
	if normalized_id == "classes":
		return CLASSES_COLOR
	return _resolve_preset_domain_color(normalized_id)


static func _resolve_preset_domain_color(normalized_id: String) -> Color:
	if normalized_id.begins_with("motion"):
		return MOTION_CATEGORY_COLOR
	if normalized_id.begins_with("looks"):
		return LOOKS_CATEGORY_COLOR
	if normalized_id.begins_with("sound"):
		return SOUND_CATEGORY_COLOR
	if normalized_id.begins_with("events"):
		return EVENTS_CATEGORY_COLOR
	if normalized_id.begins_with("sensing"):
		return SENSING_CATEGORY_COLOR
	if normalized_id.begins_with("lists"):
		return LISTS_CATEGORY_COLOR
	if normalized_id.begins_with("variables_"):
		return PRESET_VARIABLES_COLOR
	return STRUCTURE_OR_RAW_COLOR


static func resolve_border_color(fill_color: Color) -> Color:
	return fill_color.darkened(BLOCK_BORDER_DARKEN_FRACTION)
