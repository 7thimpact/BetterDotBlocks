@tool
class_name BetterDotBlocksTransitionLayout
extends RefCounted
## Captures block-view and CodeEdit line geometry and pairs them into per-line Melt/Freeze items.

const MAXIMUM_ANIMATED_LINE_COUNT: int = 160
const MAXIMUM_VISIBLE_SNAPSHOT_COUNT: int = 160
const EXTRA_PARTIALLY_VISIBLE_LINE_COUNT: int = 2
const SPACES_PER_INDENT_LEVEL: int = 4
const HALF_EXTENT_FRACTION: float = 0.5
const MINIMUM_MEASURABLE_PIXELS: float = 1.0
const MINIMUM_OPAQUE_ALPHA_FRACTION: float = 0.05
const NESTED_INDENT_EXTRA_PIXELS: float = 4.0
const NESTED_SHELL_MINIMUM_OFFSET_PIXELS: float = 1.0
const DIGIT_ZERO_CODEPOINT: int = 48

const SNAPSHOT_KEY_LINE_NUMBER: String = "line_number"
const SNAPSHOT_KEY_CODE_TEXT: String = "code_text"
const SNAPSHOT_KEY_GLOBAL_POSITION: String = "global_position"
const SNAPSHOT_KEY_FILL_COLOR: String = "fill_color"
const SNAPSHOT_KEY_BLOCK_SIZE: String = "block_size"

const CODE_EDIT_FONT_NAME: String = "font"
const CODE_EDIT_FONT_SIZE_NAME: String = "font_size"
const CODE_EDIT_FONT_COLOR_NAME: String = "font_color"
const CODE_EDIT_LINE_NUMBER_COLOR_NAME: String = "line_number_color"
const CODE_EDIT_BACKGROUND_COLOR_NAME: String = "background_color"
const CODE_EDIT_NORMAL_STYLE_NAME: String = "normal"
const LINE_NUMBERS_GUTTER_NAME: String = "line_numbers"


class BlockLineCapture extends RefCounted:
	var line_number: int = 1
	var code_text: String = ""
	var has_block_shell: bool = true
	var fill_color: Color = BetterDotBlocksPaletteTheme.OUTPUT_COLOR
	var shell_position_pixels: Vector2 = Vector2.ZERO
	var shell_size_pixels: Vector2 = Vector2.ZERO
	var text_baseline_pixels: Vector2 = Vector2.ZERO


class CodeLineCapture extends RefCounted:
	var line_number: int = 1
	var text_baseline_pixels: Vector2 = Vector2.ZERO


class BlockViewCapture extends RefCounted:
	var lines_by_number: Dictionary = {}
	var is_dark_theme: bool = true
	var scale_fraction: float = 1.0
	var font_size_pixels: int = BetterDotBlocksPaletteTheme.CODE_FONT_SIZE_PIXELS
	var line_pitch_pixels: float = 0.0
	var text_left_pixels: float = 0.0
	var indent_width_pixels: float = 0.0
	var palette_bounds_pixels: Rect2 = Rect2()
	var gutter_bounds_pixels: Rect2 = Rect2()


class CodeViewCapture extends RefCounted:
	var lines_by_number: Dictionary = {}
	var line_texts: PackedStringArray = PackedStringArray()
	var first_visible_line_number: int = 1
	var first_line_baseline_pixels: Vector2 = Vector2.ZERO
	var line_pitch_pixels: float = 0.0
	var indent_width_pixels: float = 0.0
	var gutter_right_pixels: float = 0.0
	var font_size_pixels: int = BetterDotBlocksPaletteTheme.CODE_FONT_SIZE_PIXELS
	var text_color: Color = Color.WHITE
	var line_number_color: Color = Color.GRAY
	var background_color: Color = BetterDotBlocksPaletteTheme.DARK_CANVAS_SURFACE_COLOR


class TransitionLineItem extends RefCounted:
	var line_number: int = 1
	var code_text: String = ""
	var has_block_shell: bool = false
	var fill_color: Color = BetterDotBlocksPaletteTheme.OUTPUT_COLOR
	var shell_position_pixels: Vector2 = Vector2.ZERO
	var shell_size_pixels: Vector2 = Vector2.ZERO
	## Zero for plain statements; the C-shaped body height for blocks with nested children.
	var compound_body_height_pixels: float = 0.0
	var block_baseline_pixels: Vector2 = Vector2.ZERO
	var code_baseline_pixels: Vector2 = Vector2.ZERO


static func resolve_code_edit_font(code_edit: CodeEdit, fallback_font: Font) -> Font:
	if not is_instance_valid(code_edit):
		return fallback_font
	var code_font: Font = code_edit.get_theme_font(CODE_EDIT_FONT_NAME)
	return code_font if code_font != null else fallback_font


static func compute_centered_baseline_pixels(
	line_top_pixels: float,
	line_height_pixels: float,
	font: Font,
	font_size_pixels: int
) -> float:
	var text_height_pixels: float = font.get_height(font_size_pixels)
	var centering_offset_pixels: float = (
		(line_height_pixels - text_height_pixels) * HALF_EXTENT_FRACTION
	)
	return line_top_pixels + centering_offset_pixels + font.get_ascent(font_size_pixels)


static func count_leading_indent_levels(line_text: String) -> int:
	var leading_whitespace: String = line_text.substr(0, count_leading_whitespace_characters(line_text))
	var tab_count: int = leading_whitespace.count("\t")
	var space_count: int = leading_whitespace.count(" ")
	return tab_count + int(space_count / SPACES_PER_INDENT_LEVEL)


static func count_leading_whitespace_characters(line_text: String) -> int:
	return line_text.length() - line_text.lstrip(" \t").length()


static func capture_code_view(
	code_edit: CodeEdit,
	overlay_origin_pixels: Vector2,
	font: Font
) -> CodeViewCapture:
	var capture: CodeViewCapture = CodeViewCapture.new()
	if not is_instance_valid(code_edit):
		return capture
	capture.line_texts = code_edit.text.split("\n")
	capture.font_size_pixels = code_edit.get_theme_font_size(CODE_EDIT_FONT_SIZE_NAME)
	capture.text_color = code_edit.get_theme_color(CODE_EDIT_FONT_COLOR_NAME)
	capture.line_number_color = code_edit.get_theme_color(CODE_EDIT_LINE_NUMBER_COLOR_NAME)
	capture.background_color = resolve_code_edit_background_color(code_edit)
	capture.line_pitch_pixels = float(code_edit.get_line_height())
	capture.first_visible_line_number = code_edit.get_first_visible_line() + 1
	capture.indent_width_pixels = _measure_indent_width_pixels(code_edit, font, capture.font_size_pixels)
	_capture_code_text_origin(capture, code_edit, overlay_origin_pixels, font)
	_capture_visible_code_lines(capture, code_edit, overlay_origin_pixels, font)
	return capture


static func resolve_code_edit_background_color(code_edit: CodeEdit) -> Color:
	var background_color: Color = code_edit.get_theme_color(CODE_EDIT_BACKGROUND_COLOR_NAME)
	if background_color.a > MINIMUM_OPAQUE_ALPHA_FRACTION:
		return background_color
	var normal_style: StyleBoxFlat = code_edit.get_theme_stylebox(CODE_EDIT_NORMAL_STYLE_NAME) as StyleBoxFlat
	if normal_style != null and normal_style.bg_color.a > MINIMUM_OPAQUE_ALPHA_FRACTION:
		return normal_style.bg_color
	return BetterDotBlocksPaletteTheme.DARK_CANVAS_SURFACE_COLOR


static func _measure_indent_width_pixels(code_edit: CodeEdit, font: Font, font_size_pixels: int) -> float:
	var space_width_pixels: float = font.get_string_size(
		" ",
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		font_size_pixels
	).x
	return space_width_pixels * float(maxi(1, code_edit.indent_size))


static func _capture_code_text_origin(
	capture: CodeViewCapture,
	code_edit: CodeEdit,
	overlay_origin_pixels: Vector2,
	font: Font
) -> void:
	var first_line_index: int = capture.first_visible_line_number - 1
	var origin_rect: Rect2i = code_edit.get_rect_at_line_column(first_line_index, 0)
	var style_left_pixels: float = code_edit.get_theme_stylebox(CODE_EDIT_NORMAL_STYLE_NAME).get_margin(SIDE_LEFT)
	var local_origin: Vector2 = Vector2(
		style_left_pixels + float(code_edit.get_total_gutter_width()),
		0.0
	)
	if origin_rect.position.x >= 0:
		local_origin = Vector2(origin_rect.position)
	var baseline_pixels: float = compute_centered_baseline_pixels(
		local_origin.y,
		capture.line_pitch_pixels,
		font,
		capture.font_size_pixels
	)
	var code_edit_origin: Vector2 = code_edit.get_global_rect().position - overlay_origin_pixels
	capture.first_line_baseline_pixels = code_edit_origin + Vector2(local_origin.x, baseline_pixels)
	var digit_width_pixels: float = font.get_char_size(DIGIT_ZERO_CODEPOINT, capture.font_size_pixels).x
	capture.gutter_right_pixels = code_edit_origin.x + _measure_line_number_gutter_right_pixels(
		code_edit,
		style_left_pixels,
		digit_width_pixels
	)


## CodeEdit sizes its line-number gutter one digit wider than the widest number
## and right-aligns numbers inside the remaining width.
static func _measure_line_number_gutter_right_pixels(
	code_edit: CodeEdit,
	style_left_pixels: float,
	digit_width_pixels: float
) -> float:
	var accumulated_width_pixels: float = style_left_pixels
	for gutter_index: int in range(code_edit.get_gutter_count()):
		if not code_edit.is_gutter_drawn(gutter_index):
			continue
		accumulated_width_pixels += float(code_edit.get_gutter_width(gutter_index))
		if code_edit.get_gutter_name(gutter_index) == LINE_NUMBERS_GUTTER_NAME:
			return accumulated_width_pixels - digit_width_pixels
	return style_left_pixels


static func _capture_visible_code_lines(
	capture: CodeViewCapture,
	code_edit: CodeEdit,
	overlay_origin_pixels: Vector2,
	font: Font
) -> void:
	var first_line_index: int = capture.first_visible_line_number - 1
	var last_line_index: int = mini(
		code_edit.get_line_count() - 1,
		first_line_index + code_edit.get_visible_line_count() + EXTRA_PARTIALLY_VISIBLE_LINE_COUNT
	)
	var code_edit_origin: Vector2 = code_edit.get_global_rect().position - overlay_origin_pixels
	for line_index: int in range(first_line_index, last_line_index + 1):
		var line_capture: CodeLineCapture = _capture_single_code_line(
			code_edit,
			line_index,
			code_edit_origin,
			font,
			capture
		)
		if line_capture != null:
			capture.lines_by_number[line_capture.line_number] = line_capture


static func _capture_single_code_line(
	code_edit: CodeEdit,
	line_index: int,
	code_edit_origin: Vector2,
	font: Font,
	capture: CodeViewCapture
) -> CodeLineCapture:
	var line_text: String = code_edit.get_line(line_index)
	if line_text.strip_edges().is_empty():
		return null
	var first_character_index: int = count_leading_whitespace_characters(line_text)
	# TextEdit reports the glyph that ends at the requested caret column, so the
	# glyph starting at first_character_index is reached through the next column.
	var character_rect: Rect2i = code_edit.get_rect_at_line_column(line_index, first_character_index + 1)
	if character_rect.position.x < 0 or character_rect.position.y < 0:
		return null
	var baseline_pixels: float = compute_centered_baseline_pixels(
		float(character_rect.position.y),
		capture.line_pitch_pixels,
		font,
		capture.font_size_pixels
	)
	var line_capture: CodeLineCapture = CodeLineCapture.new()
	line_capture.line_number = line_index + 1
	line_capture.text_baseline_pixels = code_edit_origin + Vector2(
		float(character_rect.position.x),
		baseline_pixels
	)
	return line_capture


static func capture_block_view(
	workspace_view: BetterDotBlocksWorkspaceView,
	workspace_state: BetterDotBlocksWorkspaceState,
	overlay_origin_pixels: Vector2,
	font: Font
) -> BlockViewCapture:
	var capture: BlockViewCapture = BlockViewCapture.new()
	if workspace_state != null:
		capture.is_dark_theme = workspace_state.mode.is_dark_theme
		capture.scale_fraction = workspace_state.compute_effective_scale_fraction()
	capture.font_size_pixels = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BetterDotBlocksPaletteTheme.CODE_FONT_SIZE_PIXELS,
		capture.scale_fraction
	)
	if not is_instance_valid(workspace_view):
		return capture
	capture.palette_bounds_pixels = _offset_rect(workspace_view.get_palette_column_global_rect(), overlay_origin_pixels)
	capture.gutter_bounds_pixels = _offset_rect(workspace_view.get_canvas_gutter_global_rect(), overlay_origin_pixels)
	_configure_block_estimation_metrics(capture)
	var snapshots: Array[Dictionary] = workspace_view.collect_visible_transition_snapshots(
		MAXIMUM_VISIBLE_SNAPSHOT_COUNT
	)
	for snapshot_entry: Dictionary in snapshots:
		_capture_block_snapshot(capture, snapshot_entry, overlay_origin_pixels, font)
	capture.line_pitch_pixels = _measure_average_block_line_pitch(capture)
	return capture


static func _offset_rect(global_rect: Rect2, overlay_origin_pixels: Vector2) -> Rect2:
	return Rect2(global_rect.position - overlay_origin_pixels, global_rect.size)


static func _configure_block_estimation_metrics(capture: BlockViewCapture) -> void:
	var leading_offset_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		float(BetterDotBlocksPaletteTheme.CANVAS_PADDING_PIXELS + BetterDotBlocksPaletteTheme.BLOCK_HORIZONTAL_PADDING_PIXELS),
		capture.scale_fraction
	)
	capture.text_left_pixels = capture.gutter_bounds_pixels.end.x + leading_offset_pixels
	capture.indent_width_pixels = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.INDENT_SPINE_WIDTH_PIXELS + NESTED_INDENT_EXTRA_PIXELS,
		capture.scale_fraction
	)
	capture.line_pitch_pixels = BetterDotBlocksPaletteTheme.scale_pixels(
		float(BetterDotBlocksPaletteTheme.CODE_FONT_SIZE_PIXELS * 2),
		capture.scale_fraction
	)


static func _capture_block_snapshot(
	capture: BlockViewCapture,
	snapshot_entry: Dictionary,
	overlay_origin_pixels: Vector2,
	font: Font
) -> void:
	var global_point: Vector2 = snapshot_entry.get(SNAPSHOT_KEY_GLOBAL_POSITION, Vector2.ZERO)
	var code_lines: PackedStringArray = String(snapshot_entry.get(SNAPSHOT_KEY_CODE_TEXT, "")).split("\n")
	var template_capture: BlockLineCapture = BlockLineCapture.new()
	template_capture.line_number = int(snapshot_entry.get(SNAPSHOT_KEY_LINE_NUMBER, 1))
	template_capture.fill_color = snapshot_entry.get(SNAPSHOT_KEY_FILL_COLOR, BetterDotBlocksPaletteTheme.OUTPUT_COLOR)
	template_capture.shell_position_pixels = global_point - overlay_origin_pixels
	template_capture.shell_size_pixels = snapshot_entry.get(SNAPSHOT_KEY_BLOCK_SIZE, Vector2.ZERO)
	var horizontal_padding_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		float(BetterDotBlocksPaletteTheme.BLOCK_HORIZONTAL_PADDING_PIXELS),
		capture.scale_fraction
	)
	template_capture.text_baseline_pixels = Vector2(
		template_capture.shell_position_pixels.x + horizontal_padding_pixels,
		_compute_first_block_baseline_pixels(
			capture,
			template_capture.shell_position_pixels.y,
			template_capture.shell_size_pixels.y,
			code_lines.size(),
			font
		)
	)
	var text_line_height_pixels: float = font.get_height(capture.font_size_pixels)
	for subline_index: int in range(code_lines.size()):
		var line_capture: BlockLineCapture = _create_block_subline_capture(
			template_capture,
			code_lines[subline_index],
			subline_index,
			text_line_height_pixels
		)
		capture.lines_by_number[line_capture.line_number] = line_capture


## Multi-line raw blocks render every source line inside one shell, so only the
## first line owns the shell and later lines sit one text row lower each.
static func _create_block_subline_capture(
	template_capture: BlockLineCapture,
	subline_text: String,
	subline_index: int,
	text_line_height_pixels: float
) -> BlockLineCapture:
	var line_capture: BlockLineCapture = BlockLineCapture.new()
	line_capture.line_number = template_capture.line_number + subline_index
	line_capture.code_text = subline_text.strip_edges()
	line_capture.has_block_shell = subline_index == 0
	line_capture.fill_color = template_capture.fill_color
	line_capture.shell_position_pixels = template_capture.shell_position_pixels
	line_capture.shell_size_pixels = template_capture.shell_size_pixels
	line_capture.text_baseline_pixels = template_capture.text_baseline_pixels + Vector2(
		0.0,
		text_line_height_pixels * float(subline_index)
	)
	return line_capture


static func _compute_first_block_baseline_pixels(
	capture: BlockViewCapture,
	shell_top_pixels: float,
	shell_height_pixels: float,
	code_line_count: int,
	font: Font
) -> float:
	if code_line_count <= 1:
		return compute_centered_baseline_pixels(shell_top_pixels, shell_height_pixels, font, capture.font_size_pixels)
	var vertical_padding_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		float(BetterDotBlocksPaletteTheme.BLOCK_VERTICAL_PADDING_PIXELS),
		capture.scale_fraction
	)
	return shell_top_pixels + vertical_padding_pixels + font.get_ascent(capture.font_size_pixels)


static func _measure_average_block_line_pitch(capture: BlockViewCapture) -> float:
	var line_numbers: Array = capture.lines_by_number.keys()
	if line_numbers.size() < 2:
		return capture.line_pitch_pixels
	line_numbers.sort()
	var first_capture: BlockLineCapture = capture.lines_by_number[line_numbers[0]]
	var last_capture: BlockLineCapture = capture.lines_by_number[line_numbers[line_numbers.size() - 1]]
	var line_span: int = last_capture.line_number - first_capture.line_number
	var vertical_span_pixels: float = last_capture.text_baseline_pixels.y - first_capture.text_baseline_pixels.y
	if line_span <= 0 or vertical_span_pixels <= MINIMUM_MEASURABLE_PIXELS:
		return capture.line_pitch_pixels
	return vertical_span_pixels / float(line_span)


static func pair_line_items(
	block_capture: BlockViewCapture,
	code_capture: CodeViewCapture
) -> Array[TransitionLineItem]:
	var paired_items: Array[TransitionLineItem] = []
	var line_numbers: Array[int] = _collect_sorted_line_numbers(block_capture, code_capture)
	for line_number: int in line_numbers:
		if paired_items.size() >= MAXIMUM_ANIMATED_LINE_COUNT:
			break
		var line_item: TransitionLineItem = _build_line_item(line_number, block_capture, code_capture)
		if not line_item.code_text.is_empty():
			paired_items.append(line_item)
	_assign_compound_body_heights(paired_items)
	return paired_items


## Snapshots only carry a compound block's header, so its C-shaped body is
## rebuilt from the following shells that sit further right (its children).
static func _assign_compound_body_heights(items: Array[TransitionLineItem]) -> void:
	var shell_items: Array[TransitionLineItem] = []
	for line_item: TransitionLineItem in items:
		if line_item.has_block_shell:
			shell_items.append(line_item)
	for shell_index: int in range(shell_items.size()):
		var children_bottom_pixels: float = _measure_nested_children_bottom(shell_items, shell_index)
		var header_item: TransitionLineItem = shell_items[shell_index]
		var header_bottom_pixels: float = header_item.shell_position_pixels.y + header_item.shell_size_pixels.y
		header_item.compound_body_height_pixels = maxf(0.0, children_bottom_pixels - header_bottom_pixels)


static func _measure_nested_children_bottom(shell_items: Array[TransitionLineItem], header_index: int) -> float:
	var header_item: TransitionLineItem = shell_items[header_index]
	var children_bottom_pixels: float = 0.0
	for child_index: int in range(header_index + 1, shell_items.size()):
		var child_item: TransitionLineItem = shell_items[child_index]
		var nested_offset_pixels: float = child_item.shell_position_pixels.x - header_item.shell_position_pixels.x
		if nested_offset_pixels < NESTED_SHELL_MINIMUM_OFFSET_PIXELS:
			break
		children_bottom_pixels = maxf(children_bottom_pixels, child_item.shell_position_pixels.y + child_item.shell_size_pixels.y)
	return children_bottom_pixels


static func _collect_sorted_line_numbers(
	block_capture: BlockViewCapture,
	code_capture: CodeViewCapture
) -> Array[int]:
	var unique_line_numbers: Dictionary = {}
	if block_capture != null:
		unique_line_numbers.merge(block_capture.lines_by_number)
	if code_capture != null:
		unique_line_numbers.merge(code_capture.lines_by_number)
	var sorted_line_numbers: Array[int] = []
	for line_number: Variant in unique_line_numbers.keys():
		sorted_line_numbers.append(int(line_number))
	sorted_line_numbers.sort()
	return sorted_line_numbers


static func _build_line_item(
	line_number: int,
	block_capture: BlockViewCapture,
	code_capture: CodeViewCapture
) -> TransitionLineItem:
	var line_item: TransitionLineItem = TransitionLineItem.new()
	line_item.line_number = line_number
	var block_line: BlockLineCapture = _find_block_line(block_capture, line_number)
	line_item.code_text = _resolve_line_text(line_number, block_line, code_capture)
	var indent_level: int = _resolve_indent_level(line_number, code_capture)
	if block_line != null:
		line_item.has_block_shell = block_line.has_block_shell
		line_item.fill_color = block_line.fill_color
		line_item.shell_position_pixels = block_line.shell_position_pixels
		line_item.shell_size_pixels = block_line.shell_size_pixels
	line_item.block_baseline_pixels = _resolve_block_baseline(line_number, indent_level, block_line, block_capture)
	line_item.code_baseline_pixels = _resolve_code_baseline(line_number, indent_level, code_capture)
	_mirror_missing_side(line_item, block_capture, code_capture)
	return line_item


static func _find_block_line(block_capture: BlockViewCapture, line_number: int) -> BlockLineCapture:
	if block_capture == null:
		return null
	return block_capture.lines_by_number.get(line_number, null)


static func _resolve_line_text(
	line_number: int,
	block_line: BlockLineCapture,
	code_capture: CodeViewCapture
) -> String:
	var line_index: int = line_number - 1
	if code_capture != null and line_index >= 0 and line_index < code_capture.line_texts.size():
		return code_capture.line_texts[line_index].strip_edges()
	if block_line != null:
		return block_line.code_text
	return ""


static func _resolve_indent_level(line_number: int, code_capture: CodeViewCapture) -> int:
	var line_index: int = line_number - 1
	if code_capture == null or line_index < 0 or line_index >= code_capture.line_texts.size():
		return 0
	return count_leading_indent_levels(code_capture.line_texts[line_index])


static func _resolve_block_baseline(
	line_number: int,
	indent_level: int,
	block_line: BlockLineCapture,
	block_capture: BlockViewCapture
) -> Vector2:
	if block_line != null:
		return block_line.text_baseline_pixels
	if block_capture == null:
		return Vector2.ZERO
	var nearest_line: BlockLineCapture = _find_nearest_block_line(block_capture, line_number)
	var horizontal_pixels: float = block_capture.text_left_pixels + (float(indent_level) * block_capture.indent_width_pixels)
	if nearest_line == null:
		return Vector2(horizontal_pixels, block_capture.line_pitch_pixels * float(line_number))
	var line_offset: int = line_number - nearest_line.line_number
	var vertical_pixels: float = nearest_line.text_baseline_pixels.y + (float(line_offset) * block_capture.line_pitch_pixels)
	return Vector2(horizontal_pixels, vertical_pixels)


static func _find_nearest_block_line(block_capture: BlockViewCapture, line_number: int) -> BlockLineCapture:
	var nearest_line: BlockLineCapture = null
	var nearest_distance: int = -1
	for candidate: BlockLineCapture in block_capture.lines_by_number.values():
		var candidate_distance: int = absi(candidate.line_number - line_number)
		if nearest_distance >= 0 and candidate_distance >= nearest_distance:
			continue
		nearest_line = candidate
		nearest_distance = candidate_distance
	return nearest_line


static func _resolve_code_baseline(
	line_number: int,
	indent_level: int,
	code_capture: CodeViewCapture
) -> Vector2:
	if code_capture == null:
		return Vector2.ZERO
	var code_line: CodeLineCapture = code_capture.lines_by_number.get(line_number, null)
	if code_line != null:
		return code_line.text_baseline_pixels
	var line_offset: int = line_number - code_capture.first_visible_line_number
	return code_capture.first_line_baseline_pixels + Vector2(
		float(indent_level) * code_capture.indent_width_pixels,
		float(line_offset) * code_capture.line_pitch_pixels
	)


static func _mirror_missing_side(
	line_item: TransitionLineItem,
	block_capture: BlockViewCapture,
	code_capture: CodeViewCapture
) -> void:
	if block_capture == null:
		line_item.block_baseline_pixels = line_item.code_baseline_pixels
	if code_capture == null:
		line_item.code_baseline_pixels = line_item.block_baseline_pixels
