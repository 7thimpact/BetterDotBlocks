@tool
class_name BetterDotBlocksCanvasErrorDisplay
extends RefCounted
## Shows the script editor's GDScript errors on the block canvas: a clickable strip in the
## status row and a red outline around each block whose line Godot marked as erroneous.
##
## The outline is an overlay drawn by the canvas from block snapshots rather than state
## inside each block widget, so widget rendering stays untouched.

signal error_strip_pressed(block_line_number: int)

const ERROR_STRIP_STRETCH_RATIO_FRACTION: float = 3.0
const ERROR_STRIP_LEFT_BAR_PIXELS: int = 4
const ERROR_STRIP_HORIZONTAL_PADDING_PIXELS: int = 10
const ERROR_STRIP_BORDER_WIDTH_PIXELS: int = 1
const WARNING_LABEL_HORIZONTAL_PADDING_PIXELS: int = 8
const OUTLINE_GROW_PIXELS: float = 2.0
const OUTLINE_CORNER_RADIUS_PIXELS: int = 4
const OUTLINE_FILL_ALPHA_FRACTION: float = 0.12
const MAXIMUM_SNAPSHOT_COUNT: int = 4096
const SNAPSHOT_KEY_LINE_NUMBER: String = "line_number"
const SNAPSHOT_KEY_GLOBAL_POSITION: String = "global_position"
const SNAPSHOT_KEY_BLOCK_SIZE: String = "block_size"
const LINE_PREFIX_FORMAT: String = "Line %d: "
const MORE_ERRORS_FORMAT: String = "  (+%d more)"
const SINGLE_WARNING_FORMAT: String = "%d warning"
const PLURAL_WARNING_FORMAT: String = "%d warnings"
const STRIP_TOOLTIP_SUFFIX: String = "\nClick to scroll to the block."


class ErrorHighlightOverlay extends Control:
	## Rects are local to this overlay, which scrolls with the blocks, so they stay valid.
	var highlight_rects: Array[Rect2] = []
	var outline_color: Color = Color.RED
	var scale_fraction: float = 1.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL

	func _draw() -> void:
		for highlight_rect: Rect2 in highlight_rects:
			draw_style_box(_build_outline_style(), highlight_rect)

	func _build_outline_style() -> StyleBoxFlat:
		var outline_style: StyleBoxFlat = StyleBoxFlat.new()
		outline_style.bg_color = Color(outline_color, OUTLINE_FILL_ALPHA_FRACTION)
		outline_style.border_color = outline_color
		outline_style.set_border_width_all(roundi(BetterDotBlocksPaletteTheme.scale_pixels(
			BetterDotBlocksPaletteTheme.ERROR_OUTLINE_WIDTH_PIXELS,
			scale_fraction
		)))
		outline_style.set_corner_radius_all(OUTLINE_CORNER_RADIUS_PIXELS)
		outline_style.anti_aliasing = true
		return outline_style


var error_button: Button = null
var warning_label: Label = null
var overlay: ErrorHighlightOverlay = null

var _report: BetterDotBlocksScriptErrorReport = BetterDotBlocksScriptErrorReport.new()
var _highlighted_block_line_numbers: Array[int] = []
var _is_dark_theme: bool = false
var _toolbar_scale_fraction: float = 1.0


func build_status_controls(status_row: HBoxContainer) -> void:
	error_button = Button.new()
	error_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	error_button.focus_mode = Control.FOCUS_NONE
	error_button.clip_text = true
	error_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	error_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	error_button.size_flags_stretch_ratio = ERROR_STRIP_STRETCH_RATIO_FRACTION
	error_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	error_button.visible = false
	error_button.pressed.connect(_handle_error_button_pressed)
	status_row.add_child(error_button)

	warning_label = Label.new()
	warning_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	warning_label.visible = false
	status_row.add_child(warning_label)


func attach_overlay(overlay_parent: Control) -> void:
	overlay = ErrorHighlightOverlay.new()
	overlay_parent.add_child(overlay)


func set_report(report: BetterDotBlocksScriptErrorReport) -> void:
	_report = report if report != null else BetterDotBlocksScriptErrorReport.new()
	_update_status_controls()


func get_report() -> BetterDotBlocksScriptErrorReport:
	return _report


func get_highlighted_block_line_numbers() -> Array[int]:
	return _highlighted_block_line_numbers


func get_highlight_rects_global() -> Array[Rect2]:
	var global_rects: Array[Rect2] = []
	if overlay == null:
		return global_rects
	for highlight_rect: Rect2 in overlay.highlight_rects:
		global_rects.append(Rect2(highlight_rect.position + overlay.global_position, highlight_rect.size))
	return global_rects


func apply_theme(is_dark_theme: bool, toolbar_scale_fraction: float, canvas_scale_fraction: float) -> void:
	_is_dark_theme = is_dark_theme
	_toolbar_scale_fraction = toolbar_scale_fraction
	if overlay != null:
		overlay.outline_color = BetterDotBlocksPaletteTheme.resolve_error_accent_color(is_dark_theme)
		overlay.scale_fraction = canvas_scale_fraction
		overlay.queue_redraw()
	_update_status_controls()


## Re-measures the outlined blocks; call whenever the block layout may have moved.
func refresh_highlight(root_widgets: Array[BetterDotBlocksBlockWidget]) -> void:
	_highlighted_block_line_numbers.clear()
	if overlay == null:
		return
	overlay.highlight_rects.clear()
	if _report.has_errors():
		_collect_highlights(_collect_block_snapshots(root_widgets))
	overlay.queue_redraw()


## The block line that best represents the primary error, for scrolling to it.
func resolve_primary_block_line_number(root_widgets: Array[BetterDotBlocksBlockWidget]) -> int:
	var owning_snapshot: Dictionary = find_snapshot_owning_line(
		_collect_block_snapshots(root_widgets),
		_report.resolve_primary_line_number()
	)
	if owning_snapshot.is_empty():
		return _report.resolve_primary_line_number()
	return int(owning_snapshot.get(SNAPSHOT_KEY_LINE_NUMBER, 0))


## A block owns every line from its own line up to the next block's line (multi-line raw
## blocks); snapshots arrive parent-first, so the last tie is the innermost nested block.
static func find_snapshot_owning_line(snapshots: Array[Dictionary], line_number: int) -> Dictionary:
	var owning_snapshot: Dictionary = {}
	var owning_line_number: int = 0
	for snapshot_entry: Dictionary in snapshots:
		var snapshot_line_number: int = int(snapshot_entry.get(SNAPSHOT_KEY_LINE_NUMBER, 0))
		if snapshot_line_number > line_number or snapshot_line_number < owning_line_number:
			continue
		owning_snapshot = snapshot_entry
		owning_line_number = snapshot_line_number
	return owning_snapshot


static func format_error_strip_text(report: BetterDotBlocksScriptErrorReport) -> String:
	var strip_text: String = report.first_error_message
	var primary_line_number: int = report.resolve_primary_line_number()
	if primary_line_number != BetterDotBlocksScriptErrorReport.NO_LINE_NUMBER:
		strip_text = (LINE_PREFIX_FORMAT % primary_line_number) + strip_text
	if report.error_count > 1:
		strip_text += MORE_ERRORS_FORMAT % (report.error_count - 1)
	return strip_text


static func format_warning_text(warning_count: int) -> String:
	var warning_format: String = SINGLE_WARNING_FORMAT if warning_count == 1 else PLURAL_WARNING_FORMAT
	return warning_format % warning_count


func _collect_highlights(snapshots: Array[Dictionary]) -> void:
	for error_line_number: int in _report.collect_highlight_line_numbers():
		var owning_snapshot: Dictionary = find_snapshot_owning_line(snapshots, error_line_number)
		if owning_snapshot.is_empty():
			continue
		var block_line_number: int = int(owning_snapshot.get(SNAPSHOT_KEY_LINE_NUMBER, 0))
		if _highlighted_block_line_numbers.has(block_line_number):
			continue
		_highlighted_block_line_numbers.append(block_line_number)
		overlay.highlight_rects.append(_compute_local_outline_rect(owning_snapshot))


func _compute_local_outline_rect(snapshot_entry: Dictionary) -> Rect2:
	var block_global_position: Vector2 = snapshot_entry.get(SNAPSHOT_KEY_GLOBAL_POSITION, Vector2.ZERO)
	var block_size: Vector2 = snapshot_entry.get(SNAPSHOT_KEY_BLOCK_SIZE, Vector2.ZERO)
	var local_rect: Rect2 = Rect2(block_global_position - overlay.global_position, block_size)
	return local_rect.grow(BetterDotBlocksPaletteTheme.scale_pixels(OUTLINE_GROW_PIXELS, overlay.scale_fraction))


func _collect_block_snapshots(root_widgets: Array[BetterDotBlocksBlockWidget]) -> Array[Dictionary]:
	var snapshots: Array[Dictionary] = []
	for root_widget: BetterDotBlocksBlockWidget in root_widgets:
		if is_instance_valid(root_widget):
			root_widget.collect_transition_snapshots(snapshots, Rect2(), false, MAXIMUM_SNAPSHOT_COUNT)
	return snapshots


func _update_status_controls() -> void:
	if error_button == null or warning_label == null:
		return
	var has_errors: bool = _report.has_errors()
	error_button.visible = has_errors
	error_button.text = format_error_strip_text(_report) if has_errors else ""
	error_button.tooltip_text = (_report.first_error_message + STRIP_TOOLTIP_SUFFIX) if has_errors else ""
	warning_label.visible = _report.has_warnings()
	warning_label.text = format_warning_text(_report.warning_count)
	_apply_error_button_style()
	_apply_warning_label_style()


func _apply_error_button_style() -> void:
	var strip_style: StyleBoxFlat = StyleBoxFlat.new()
	var padding_pixels: int = _scale_toolbar_pixels(ERROR_STRIP_HORIZONTAL_PADDING_PIXELS)
	strip_style.content_margin_left = padding_pixels
	strip_style.content_margin_right = padding_pixels
	strip_style.bg_color = BetterDotBlocksPaletteTheme.resolve_error_strip_background_color(_is_dark_theme)
	strip_style.border_color = BetterDotBlocksPaletteTheme.resolve_error_accent_color(_is_dark_theme)
	strip_style.border_width_left = _scale_toolbar_pixels(ERROR_STRIP_LEFT_BAR_PIXELS)
	strip_style.border_width_bottom = ERROR_STRIP_BORDER_WIDTH_PIXELS
	var text_color: Color = BetterDotBlocksPaletteTheme.resolve_error_strip_text_color(_is_dark_theme)
	for style_name: String in ["normal", "hover", "pressed"]:
		error_button.add_theme_stylebox_override(style_name, strip_style)
	for color_name: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		error_button.add_theme_color_override(color_name, text_color)
	error_button.add_theme_font_size_override("font_size", _scale_toolbar_pixels(BetterDotBlocksPaletteTheme.ACTION_BUTTON_FONT_SIZE_PIXELS))
	error_button.custom_minimum_size = Vector2(0.0, float(_scale_toolbar_pixels(BetterDotBlocksCanvasPanel.STATUS_BAR_HEIGHT_PIXELS)))


func _apply_warning_label_style() -> void:
	var label_style: StyleBoxFlat = StyleBoxFlat.new()
	var padding_pixels: int = _scale_toolbar_pixels(WARNING_LABEL_HORIZONTAL_PADDING_PIXELS)
	label_style.content_margin_left = padding_pixels
	label_style.content_margin_right = padding_pixels
	label_style.bg_color = BetterDotBlocksPaletteTheme.resolve_palette_hover_color(_is_dark_theme)
	label_style.border_color = BetterDotBlocksPaletteTheme.resolve_panel_border_color(_is_dark_theme)
	label_style.border_width_bottom = ERROR_STRIP_BORDER_WIDTH_PIXELS
	warning_label.add_theme_stylebox_override("normal", label_style)
	warning_label.add_theme_color_override("font_color", BetterDotBlocksPaletteTheme.resolve_warning_muted_text_color(_is_dark_theme))
	warning_label.add_theme_font_size_override("font_size", _scale_toolbar_pixels(BetterDotBlocksPaletteTheme.ACTION_BUTTON_FONT_SIZE_PIXELS))


func _scale_toolbar_pixels(base_pixels: int) -> int:
	return BetterDotBlocksPaletteTheme.scale_integer_pixels(base_pixels, _toolbar_scale_fraction)


func _handle_error_button_pressed() -> void:
	error_strip_pressed.emit(_report.resolve_primary_line_number())
