@tool
class_name BetterDotBlocksSocketCodeArea
extends TextEdit
## A socket for code that spans several lines (a dictionary literal, a `\` continuation, a
## triple-quoted string). It shows and edits the lines as written, Enter and Tab included, and
## grows to fit them instead of squeezing everything onto one line.

signal code_changed(updated_text: String)

## Matches Godot's script editor, so tab-indented continuation lines line up as they do there.
const TAB_WIDTH_CHARACTERS: int = 4
## Room for the caret past the longest line, so typing never scrolls the text sideways.
const CARET_ALLOWANCE_CHARACTERS: int = 2

var _measuring_font: Font = null
var _font_size_pixels: int = 0


func configure(code_text: String, code_font: Font, font_size_pixels: int, is_interactive: bool) -> void:
	_measuring_font = code_font
	_font_size_pixels = font_size_pixels
	add_theme_font_override("font", code_font)
	add_theme_font_size_override("font_size", font_size_pixels)
	text = code_text
	indent_wrapped_lines = false
	wrap_mode = TextEdit.LINE_WRAPPING_NONE
	scroll_fit_content_height = true
	set_tab_size(TAB_WIDTH_CHARACTERS)
	editable = is_interactive
	if not is_interactive:
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fit_width_to_lines()
	text_changed.connect(_handle_text_changed)


func apply_colors(text_color: Color, styles_by_state: Dictionary) -> void:
	add_theme_color_override("font_color", text_color)
	add_theme_color_override("font_readonly_color", text_color)
	add_theme_color_override("caret_color", text_color)
	for state_name: String in styles_by_state:
		add_theme_stylebox_override(state_name, styles_by_state[state_name])
	_fit_width_to_lines()


## One gutter number per line, beside the line it numbers, starting at the statement's first line.
func collect_line_markers(first_line_number: int, markers: Array[BetterDotBlocksBlockWidget.LineNumberMarker]) -> void:
	var normal_style: StyleBox = get_theme_stylebox("normal")
	var top_padding_pixels: float = normal_style.get_margin(SIDE_TOP) if normal_style != null else 0.0
	var line_height_pixels: float = float(get_line_height())
	for line_index: int in range(get_line_count()):
		var line_center_pixels: float = global_position.y + top_padding_pixels + line_height_pixels * (float(line_index) + 0.5)
		markers.append(BetterDotBlocksBlockWidget.LineNumberMarker.new(first_line_number + line_index, line_center_pixels))


func _handle_text_changed() -> void:
	_fit_width_to_lines()
	code_changed.emit(text)


func _fit_width_to_lines() -> void:
	if _measuring_font == null:
		return
	var widest_line_pixels: float = 0.0
	var tab_as_spaces: String = " ".repeat(TAB_WIDTH_CHARACTERS)
	for line_text: String in text.split("\n"):
		var measured_text: String = line_text.replace("\t", tab_as_spaces) + " ".repeat(CARET_ALLOWANCE_CHARACTERS)
		var line_pixels: float = _measuring_font.get_string_size(measured_text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size_pixels).x
		widest_line_pixels = maxf(widest_line_pixels, line_pixels)
	var normal_style: StyleBox = get_theme_stylebox("normal")
	var padding_pixels: float = normal_style.get_margin(SIDE_LEFT) + normal_style.get_margin(SIDE_RIGHT) if normal_style != null else 0.0
	custom_minimum_size.x = ceilf(widest_line_pixels + padding_pixels)
