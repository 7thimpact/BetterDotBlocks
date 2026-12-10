@tool
class_name BetterDotBlocksPaletteSearchBar
extends PanelContainer
## Block search field for the palette, with one-click chips for the most recent searches.

signal search_query_changed(query: String)
## Enter in the field: the workspace inserts the best result, like clicking it.
signal search_submitted(query: String)
signal recent_searches_clear_requested()

const OUTER_PADDING_PIXELS: int = 6
const ROW_GAP_PIXELS: int = 4
const CHIP_GAP_PIXELS: int = 3
const FIELD_FONT_SIZE_PIXELS: int = 13
const CHIP_FONT_SIZE_PIXELS: int = 11
const CHIP_HORIZONTAL_PADDING_PIXELS: int = 6
const CHIP_VERTICAL_PADDING_PIXELS: int = 1
const CHIP_CORNER_RADIUS_PIXELS: int = 9
const BORDER_WIDTH_PIXELS: int = 1
const MAXIMUM_CHIP_CHARACTER_COUNT: int = 18
const PLACEHOLDER_TEXT_FORMAT: String = "Search blocks (%s+F)"
const SHORTCUT_MODIFIER_MAC: String = "Cmd"
const SHORTCUT_MODIFIER_OTHER: String = "Ctrl"
const RECENT_LABEL_TEXT: String = "Recent:"
const CLEAR_RECENT_TEXT: String = "Clear"
const CLEAR_RECENT_TOOLTIP: String = "Forget recent searches"
const TRUNCATION_SUFFIX: String = "…"


class SearchBarControls extends RefCounted:
	var search_field: LineEdit = null
	var recent_row: HFlowContainer = null
	var recent_label: Label = null
	var clear_recent_button: Button = null


var _controls: SearchBarControls = SearchBarControls.new()
var _recent_searches: Array[String] = []
var _is_dark_theme: bool = false
var _scale_fraction: float = 1.0


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	_build_controls()
	_apply_styles()


func get_search_field() -> LineEdit:
	return _controls.search_field


func get_query_text() -> String:
	return _controls.search_field.text


## Emits search_query_changed so the drawer follows, exactly as if the user had typed it.
func set_query_text(query: String) -> void:
	if _controls.search_field.text == query:
		return
	_controls.search_field.text = query
	_controls.search_field.caret_column = query.length()
	_handle_field_text_changed(query)


func focus_search_field() -> void:
	_controls.search_field.grab_focus()
	_controls.search_field.select_all()


func set_recent_searches(recent_searches: Array[String]) -> void:
	_recent_searches = recent_searches.duplicate()
	_rebuild_recent_chips()


func list_recent_chip_buttons() -> Array[Button]:
	var chip_buttons: Array[Button] = []
	for row_child: Node in _controls.recent_row.get_children():
		if row_child is Button and row_child != _controls.clear_recent_button:
			chip_buttons.append(row_child as Button)
	return chip_buttons


func apply_visual_theme(is_dark_theme: bool, scale_fraction: float) -> void:
	_is_dark_theme = is_dark_theme
	_scale_fraction = maxf(0.5, scale_fraction)
	_apply_styles()
	_rebuild_recent_chips()


static func resolve_shortcut_modifier_text() -> String:
	if OS.get_name() == "macOS":
		return SHORTCUT_MODIFIER_MAC
	return SHORTCUT_MODIFIER_OTHER


func _build_controls() -> void:
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)

	var search_field: LineEdit = LineEdit.new()
	search_field.placeholder_text = PLACEHOLDER_TEXT_FORMAT % resolve_shortcut_modifier_text()
	search_field.clear_button_enabled = true
	search_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search_field.text_changed.connect(_handle_field_text_changed)
	search_field.text_submitted.connect(_handle_field_text_submitted)
	search_field.gui_input.connect(_handle_field_gui_input)
	column.add_child(search_field)
	_controls.search_field = search_field

	var recent_row: HFlowContainer = HFlowContainer.new()
	recent_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(recent_row)
	_controls.recent_row = recent_row

	var recent_label: Label = Label.new()
	recent_label.text = RECENT_LABEL_TEXT
	recent_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	recent_row.add_child(recent_label)
	_controls.recent_label = recent_label

	var clear_recent_button: Button = Button.new()
	clear_recent_button.text = CLEAR_RECENT_TEXT
	clear_recent_button.tooltip_text = CLEAR_RECENT_TOOLTIP
	clear_recent_button.flat = true
	clear_recent_button.focus_mode = Control.FOCUS_NONE
	clear_recent_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	clear_recent_button.pressed.connect(recent_searches_clear_requested.emit)
	recent_row.add_child(clear_recent_button)
	_controls.clear_recent_button = clear_recent_button
	_rebuild_recent_chips()


func _rebuild_recent_chips() -> void:
	for chip_button: Button in list_recent_chip_buttons():
		_controls.recent_row.remove_child(chip_button)
		chip_button.queue_free()
	for recent_query: String in _recent_searches:
		var chip_button: Button = _create_recent_chip(recent_query)
		_controls.recent_row.add_child(chip_button)
		_controls.recent_row.move_child(chip_button, _controls.clear_recent_button.get_index())
	_update_recent_row_visibility()


func _create_recent_chip(recent_query: String) -> Button:
	var chip_button: Button = Button.new()
	chip_button.text = _truncate_chip_text(recent_query)
	chip_button.tooltip_text = recent_query
	chip_button.focus_mode = Control.FOCUS_NONE
	chip_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	chip_button.add_theme_font_size_override(
		"font_size",
		BetterDotBlocksPaletteTheme.scale_integer_pixels(CHIP_FONT_SIZE_PIXELS, _scale_fraction)
	)
	for style_name: String in ["normal", "hover", "pressed"]:
		chip_button.add_theme_stylebox_override(style_name, _build_chip_stylebox(style_name == "hover"))
	chip_button.add_theme_color_override("font_color", _resolve_text_color())
	chip_button.add_theme_color_override("font_hover_color", _resolve_text_color())
	chip_button.pressed.connect(func() -> void: set_query_text(recent_query))
	return chip_button


static func _truncate_chip_text(recent_query: String) -> String:
	if recent_query.length() <= MAXIMUM_CHIP_CHARACTER_COUNT:
		return recent_query
	return recent_query.left(MAXIMUM_CHIP_CHARACTER_COUNT - 1) + TRUNCATION_SUFFIX


## Chips only help before typing; once a query is in the field they would just take space.
func _update_recent_row_visibility() -> void:
	var has_query: bool = not _controls.search_field.text.strip_edges().is_empty()
	_controls.recent_row.visible = not _recent_searches.is_empty() and not has_query


func _apply_styles() -> void:
	add_theme_stylebox_override("panel", _build_panel_stylebox())
	var padding_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(ROW_GAP_PIXELS, _scale_fraction)
	var column: VBoxContainer = _controls.search_field.get_parent() as VBoxContainer
	column.add_theme_constant_override("separation", padding_pixels)
	var chip_gap_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(CHIP_GAP_PIXELS, _scale_fraction)
	_controls.recent_row.add_theme_constant_override("h_separation", chip_gap_pixels)
	_controls.recent_row.add_theme_constant_override("v_separation", chip_gap_pixels)
	_controls.search_field.add_theme_font_size_override(
		"font_size",
		BetterDotBlocksPaletteTheme.scale_integer_pixels(FIELD_FONT_SIZE_PIXELS, _scale_fraction)
	)
	var chip_font_size_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		CHIP_FONT_SIZE_PIXELS,
		_scale_fraction
	)
	for small_control: Control in [_controls.recent_label, _controls.clear_recent_button]:
		small_control.add_theme_font_size_override("font_size", chip_font_size_pixels)
	_controls.recent_label.add_theme_color_override("font_color", _resolve_text_color())


func _build_panel_stylebox() -> StyleBoxFlat:
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = BetterDotBlocksPaletteTheme.resolve_palette_surface_color(_is_dark_theme)
	panel_style.border_color = BetterDotBlocksPaletteTheme.resolve_panel_border_color(_is_dark_theme)
	var border_width_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BORDER_WIDTH_PIXELS,
		_scale_fraction
	)
	panel_style.border_width_right = border_width_pixels
	panel_style.border_width_bottom = border_width_pixels
	var padding_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		float(OUTER_PADDING_PIXELS),
		_scale_fraction
	)
	panel_style.set_content_margin_all(padding_pixels)
	return panel_style


func _build_chip_stylebox(is_hovered: bool) -> StyleBoxFlat:
	var chip_style: StyleBoxFlat = StyleBoxFlat.new()
	chip_style.bg_color = (
		BetterDotBlocksPaletteTheme.resolve_palette_hover_color(_is_dark_theme)
		if is_hovered
		else BetterDotBlocksPaletteTheme.resolve_palette_surface_color(_is_dark_theme)
	)
	chip_style.border_color = BetterDotBlocksPaletteTheme.resolve_panel_border_color(_is_dark_theme)
	chip_style.set_border_width_all(
		BetterDotBlocksPaletteTheme.scale_integer_pixels(BORDER_WIDTH_PIXELS, _scale_fraction)
	)
	chip_style.set_corner_radius_all(
		BetterDotBlocksPaletteTheme.scale_integer_pixels(CHIP_CORNER_RADIUS_PIXELS, _scale_fraction)
	)
	chip_style.content_margin_left = BetterDotBlocksPaletteTheme.scale_pixels(
		float(CHIP_HORIZONTAL_PADDING_PIXELS),
		_scale_fraction
	)
	chip_style.content_margin_right = chip_style.content_margin_left
	chip_style.content_margin_top = BetterDotBlocksPaletteTheme.scale_pixels(
		float(CHIP_VERTICAL_PADDING_PIXELS),
		_scale_fraction
	)
	chip_style.content_margin_bottom = chip_style.content_margin_top
	return chip_style


func _resolve_text_color() -> Color:
	return BetterDotBlocksPaletteTheme.resolve_unselected_category_text_color(_is_dark_theme)


func _handle_field_text_changed(updated_text: String) -> void:
	_update_recent_row_visibility()
	search_query_changed.emit(updated_text)


func _handle_field_text_submitted(submitted_text: String) -> void:
	if submitted_text.strip_edges().is_empty():
		return
	search_submitted.emit(submitted_text)


## Esc clears a query first and only leaves the field when it is already empty.
func _handle_field_gui_input(input_event: InputEvent) -> void:
	var key_event: InputEventKey = input_event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.keycode != KEY_ESCAPE:
		return
	_controls.search_field.accept_event()
	if _controls.search_field.text.is_empty():
		_controls.search_field.release_focus()
		return
	set_query_text("")
