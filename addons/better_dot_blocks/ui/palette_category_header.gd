@tool
class_name BetterDotBlocksCategoryHeader
extends VBoxContainer
## Two-column Droplet category selector header with 10px color bars and a 2px bottom divider.

signal category_selected(category_id: String)

const OUTER_MARGIN_PIXELS: int = 4
const LABEL_LEFT_PADDING_PIXELS: int = 8

var _category_grid: GridContainer = null
var _buttons_by_category_id: Dictionary = {}
var _categories_by_id: Dictionary = {}
var _selected_category_id: String = ""


func _init() -> void:
	add_theme_constant_override("separation", 0)
	_build_header_surface()


func configure_categories(
	categories: Array[BetterDotBlocksPaletteCategory],
	active_category_id: String
) -> void:
	_clear_existing_buttons()
	_selected_category_id = active_category_id
	for category in categories:
		_categories_by_id[category.category_id] = category
		var cell_button: Button = _create_category_button(category)
		_category_grid.add_child(cell_button)
		_buttons_by_category_id[category.category_id] = cell_button
	set_selected_category(active_category_id)


func set_selected_category(category_id: String) -> void:
	_selected_category_id = category_id
	for registered_id in _buttons_by_category_id.keys():
		var button_control: Button = _buttons_by_category_id[registered_id] as Button
		var category: BetterDotBlocksPaletteCategory = _categories_by_id[registered_id] as BetterDotBlocksPaletteCategory
		var is_selected: bool = str(registered_id) == _selected_category_id
		_apply_button_visual_state(button_control, category, is_selected)


func _build_header_surface() -> void:
	var background_panel: PanelContainer = PanelContainer.new()
	var surface_style: StyleBoxFlat = StyleBoxFlat.new()
	surface_style.bg_color = BetterDotBlocksPaletteTheme.SURFACE_WHITE_COLOR
	surface_style.content_margin_left = OUTER_MARGIN_PIXELS
	surface_style.content_margin_right = OUTER_MARGIN_PIXELS
	surface_style.content_margin_top = OUTER_MARGIN_PIXELS
	surface_style.content_margin_bottom = OUTER_MARGIN_PIXELS
	background_panel.add_theme_stylebox_override("panel", surface_style)
	add_child(background_panel)

	_category_grid = GridContainer.new()
	_category_grid.columns = BetterDotBlocksPaletteTheme.CATEGORY_GRID_COLUMN_COUNT
	_category_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_category_grid.add_theme_constant_override(
		"h_separation",
		BetterDotBlocksPaletteTheme.CATEGORY_CELL_GAP_PIXELS
	)
	_category_grid.add_theme_constant_override(
		"v_separation",
		BetterDotBlocksPaletteTheme.CATEGORY_CELL_GAP_PIXELS
	)
	background_panel.add_child(_category_grid)

	var bottom_divider: ColorRect = ColorRect.new()
	bottom_divider.color = BetterDotBlocksPaletteTheme.PALETTE_DIVIDER_COLOR
	bottom_divider.custom_minimum_size = Vector2(
		0.0,
		float(BetterDotBlocksPaletteTheme.CATEGORY_DIVIDER_HEIGHT_PIXELS)
	)
	add_child(bottom_divider)


func _create_category_button(category: BetterDotBlocksPaletteCategory) -> Button:
	var cell_button: Button = Button.new()
	cell_button.text = category.display_title
	cell_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	cell_button.clip_text = true
	cell_button.focus_mode = Control.FOCUS_NONE
	cell_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	cell_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell_button.custom_minimum_size = Vector2(
		0.0,
		float(BetterDotBlocksPaletteTheme.CATEGORY_CELL_HEIGHT_PIXELS)
	)
	cell_button.add_theme_font_size_override(
		"font_size",
		BetterDotBlocksPaletteTheme.CATEGORY_FONT_SIZE_PIXELS
	)
	var target_category_id: String = category.category_id
	cell_button.pressed.connect(func() -> void: _handle_category_pressed(target_category_id))
	return cell_button


func _apply_button_visual_state(
	button_control: Button,
	category: BetterDotBlocksPaletteCategory,
	is_selected: bool
) -> void:
	var normal_style: StyleBoxFlat = _build_cell_stylebox(category.accent_color, is_selected, false)
	var hover_style: StyleBoxFlat = _build_cell_stylebox(category.accent_color, is_selected, true)
	button_control.add_theme_stylebox_override("normal", normal_style)
	button_control.add_theme_stylebox_override("hover", hover_style)
	button_control.add_theme_stylebox_override("pressed", normal_style)

	var text_color: Color = (
		BetterDotBlocksPaletteTheme.PALETTE_SELECTED_TEXT_COLOR
		if is_selected
		else BetterDotBlocksPaletteTheme.PALETTE_UNSELECTED_TEXT_COLOR
	)
	button_control.add_theme_color_override("font_color", text_color)
	button_control.add_theme_color_override("font_hover_color", text_color)
	button_control.add_theme_color_override("font_pressed_color", text_color)


func _build_cell_stylebox(
	accent_color: Color,
	is_selected: bool,
	is_hovered: bool
) -> StyleBoxFlat:
	var cell_style: StyleBoxFlat = StyleBoxFlat.new()
	cell_style.border_width_left = BetterDotBlocksPaletteTheme.CATEGORY_COLOR_BAR_WIDTH_PIXELS
	cell_style.border_color = accent_color
	cell_style.content_margin_left = (
		BetterDotBlocksPaletteTheme.CATEGORY_COLOR_BAR_WIDTH_PIXELS + LABEL_LEFT_PADDING_PIXELS
	)
	cell_style.content_margin_right = OUTER_MARGIN_PIXELS
	if is_selected:
		cell_style.bg_color = accent_color.darkened(0.08)
		return cell_style
	cell_style.bg_color = (
		BetterDotBlocksPaletteTheme.PALETTE_HOVER_SURFACE_COLOR
		if is_hovered
		else BetterDotBlocksPaletteTheme.SURFACE_WHITE_COLOR
	)
	return cell_style


func _handle_category_pressed(category_id: String) -> void:
	set_selected_category(category_id)
	category_selected.emit(category_id)


func _clear_existing_buttons() -> void:
	_buttons_by_category_id.clear()
	_categories_by_id.clear()
	if _category_grid == null:
		return
	for existing_child in _category_grid.get_children():
		_category_grid.remove_child(existing_child)
		existing_child.queue_free()
