@tool
class_name BetterDotBlocksPaletteTheme
extends RefCounted
## Single source of truth for Droplet palette colors and block geometry dimensions.

const OUTPUT_COLOR: Color = Color("#81d4fa")
const VARIABLES_COLOR: Color = Color("#90caf9")
const FUNCTIONS_COLOR: Color = Color("#ce93d8")
const LOGIC_COLOR: Color = Color("#80cbc4")
const OPERATORS_COLOR: Color = Color("#a5d6a7")
const CONTROL_FLOW_COLOR: Color = Color("#ffcc80")
const STRUCTURE_OR_RAW_COLOR: Color = Color("#cfd8dc")

const SURFACE_WHITE_COLOR: Color = Color("#ffffff")
const PALETTE_HOVER_SURFACE_COLOR: Color = Color("#f3f6f9")
const PALETTE_UNSELECTED_TEXT_COLOR: Color = Color("#4a4a4a")
const PALETTE_SELECTED_TEXT_COLOR: Color = Color("#ffffff")
const PALETTE_DIVIDER_COLOR: Color = Color("#111111")
const PANEL_BORDER_COLOR: Color = Color("#c8ccd0")

const GUTTER_BACKGROUND_COLOR: Color = Color("#ebebeb")
const GUTTER_TEXT_COLOR: Color = Color("#707070")

const BLOCK_TEXT_COLOR: Color = Color("#1b1f23")
const SOCKET_BACKGROUND_COLOR: Color = Color("#ffffff")
const SOCKET_TEXT_COLOR: Color = Color("#111111")
const SOCKET_PLACEHOLDER_COLOR: Color = Color("#8a949e")
const SOCKET_BORDER_COLOR: Color = Color("#6b7c8c")
const ACTIVE_CONTAINER_HIGHLIGHT_COLOR: Color = Color("#1565c0")
const DROP_ZONE_HINT_BACKGROUND_COLOR: Color = Color(1.0, 1.0, 1.0, 0.55)

const PALETTE_DEFAULT_WIDTH_PIXELS: int = 300
const PALETTE_MINIMUM_WIDTH_PIXELS: int = 250
const CATEGORY_GRID_COLUMN_COUNT: int = 2
const CATEGORY_CELL_HEIGHT_PIXELS: int = 30
const CATEGORY_COLOR_BAR_WIDTH_PIXELS: int = 10
const CATEGORY_CELL_GAP_PIXELS: int = 3
const CATEGORY_DIVIDER_HEIGHT_PIXELS: int = 2

const GUTTER_MINIMUM_WIDTH_PIXELS: int = 42
const CANVAS_PADDING_PIXELS: int = 12
const PALETTE_DRAWER_PADDING_PIXELS: int = 10
const BLOCK_STACK_SPACING_PIXELS: int = 2
const PALETTE_BLOCK_SPACING_PIXELS: int = 8

const BEVEL_CLIP_PIXELS: float = 3.0
const PUZZLE_TAB_OFFSET_PIXELS: float = 12.0
const PUZZLE_TAB_WIDTH_PIXELS: float = 16.0
const PUZZLE_TAB_HEIGHT_PIXELS: float = 5.0
const PUZZLE_TAB_SLANT_PIXELS: float = 2.5

const INDENT_SPINE_WIDTH_PIXELS: float = 20.0
const INDENT_TONGUE_HEIGHT_PIXELS: float = 18.0
const INDENT_MINIMUM_BODY_HEIGHT_PIXELS: float = 28.0
const INDENT_MINIMUM_TONGUE_WIDTH_PIXELS: float = 120.0

const BLOCK_HORIZONTAL_PADDING_PIXELS: int = 10
const BLOCK_VERTICAL_PADDING_PIXELS: int = 6
const BLOCK_ELEMENT_GAP_PIXELS: int = 4
const BLOCK_OUTLINE_WIDTH_PIXELS: float = 1.25
const BLOCK_BORDER_DARKEN_FRACTION: float = 0.34
const SELECTED_OUTLINE_WIDTH_PIXELS: float = 2.25

const SOCKET_MINIMUM_WIDTH_PIXELS: int = 46
const SOCKET_HORIZONTAL_PADDING_PIXELS: int = 6
const SOCKET_VERTICAL_PADDING_PIXELS: int = 2
const SOCKET_CORNER_RADIUS_PIXELS: int = 3
const SOCKET_BORDER_WIDTH_PIXELS: int = 1
const APPROXIMATE_CHARACTER_WIDTH_PIXELS: int = 8

const CODE_FONT_SIZE_PIXELS: int = 13
const CATEGORY_FONT_SIZE_PIXELS: int = 13
const ACTION_BUTTON_FONT_SIZE_PIXELS: int = 11


static func resolve_category_color(category_id: String) -> Color:
	match category_id:
		"output":
			return OUTPUT_COLOR
		"variables":
			return VARIABLES_COLOR
		"functions":
			return FUNCTIONS_COLOR
		"logic":
			return LOGIC_COLOR
		"operators":
			return OPERATORS_COLOR
		"control_flow":
			return CONTROL_FLOW_COLOR
		_:
			return STRUCTURE_OR_RAW_COLOR


static func resolve_border_color(fill_color: Color) -> Color:
	return fill_color.darkened(BLOCK_BORDER_DARKEN_FRACTION)
