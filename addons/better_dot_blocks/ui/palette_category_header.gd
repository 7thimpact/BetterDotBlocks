@tool
class_name BetterDotBlocksCategoryHeader
extends VBoxContainer
## Two-column Droplet category selector with Node Preset filter, compact scroll, dark mode, and trash drop.

signal category_selected(category_id: String)
signal node_filter_changed(filter_tag: String)
signal canvas_blocks_trashed(node_ids: Array[int])

const OUTER_MARGIN_PIXELS: int = 4
const LABEL_LEFT_PADDING_PIXELS: int = 6
const FILTER_ROW_GAP_PIXELS: int = 4
const FILTER_HORIZONTAL_PADDING_PIXELS: int = 6
const FILTER_VERTICAL_PADDING_PIXELS: int = 3
const FILTER_CORNER_RADIUS_PIXELS: int = 3
const FILTER_BORDER_WIDTH_PIXELS: int = 1
const TRASH_BORDER_WIDTH_PIXELS: int = 2
const SELECTED_ACCENT_DARKEN_FRACTION: float = 0.14
const COMPACT_UNSCROLLED_CATEGORY_LIMIT: int = 6
const MAXIMUM_CATEGORY_SCROLL_HEIGHT_PIXELS: int = 165

const FILTER_LABEL_AUTO: String = "Auto (Script Type)"
const FILTER_LABEL_CORE: String = "Core GDScript"
const FILTER_LABEL_NODE_2D: String = "Node2D"
const FILTER_LABEL_CHARACTER_BODY_2D: String = "CharacterBody2D"
const FILTER_LABEL_NODE_3D: String = "Node3D"
const FILTER_LABEL_CHARACTER_BODY_3D: String = "CharacterBody3D"
const FILTER_LABEL_ALL: String = "All Presets"

const FILTER_TAG_NODE_2D: String = "Node2D"
const FILTER_TAG_CHARACTER_BODY_2D: String = "CharacterBody2D"
const FILTER_TAG_NODE_3D: String = "Node3D"
const FILTER_TAG_CHARACTER_BODY_3D: String = "CharacterBody3D"


class HeaderControls extends RefCounted:
	var background_panel: PanelContainer = null
	var inner_stack: VBoxContainer = null
	var preset_filter_selector: OptionButton = null
	var category_scroll: ScrollContainer = null
	var category_grid: GridContainer = null
	var bottom_divider: ColorRect = null


var _controls: HeaderControls = HeaderControls.new()
var _buttons_by_category_id: Dictionary = {}
var _categories_by_id: Dictionary = {}
var _ordered_categories: Array[BetterDotBlocksPaletteCategory] = []
var _filter_tags: Array[String] = []
var _selected_category_id: String = ""
var _selected_filter_tag: String = BetterDotBlocksWorkspaceState.FILTER_AUTO_BY_SCRIPT
var _is_dark_theme: bool = false
var _scale_fraction: float = 1.0
var _is_trash_drop_hovered: bool = false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	add_theme_constant_override("separation", 0)
	mouse_exited.connect(_clear_trash_drop_highlight)
	_build_header_surface()
	_refresh_surface_and_filter_styles()


func configure_categories(
	categories: Array[BetterDotBlocksPaletteCategory],
	active_category_id: String
) -> void:
	_ordered_categories = categories.duplicate()
	_clear_existing_buttons()
	_selected_category_id = active_category_id
	var short_title_counts_by_title: Dictionary = _count_short_titles(categories)
	for category: BetterDotBlocksPaletteCategory in categories:
		if category == null:
			continue
		_categories_by_id[category.category_id] = category
		var is_short_title_unique: bool = short_title_counts_by_title[category.resolve_short_title()] == 1
		var cell_button: Button = _create_category_button(category, is_short_title_unique)
		_controls.category_grid.add_child(cell_button)
		_buttons_by_category_id[category.category_id] = cell_button
	_update_scroll_container_height()
	set_selected_category(active_category_id)


func set_selected_category(category_id: String) -> void:
	_selected_category_id = category_id
	for registered_key: Variant in _buttons_by_category_id.keys():
		var registered_id: String = str(registered_key)
		var cell_button: Button = _buttons_by_category_id[registered_id] as Button
		var category: BetterDotBlocksPaletteCategory = (
			_categories_by_id[registered_id] as BetterDotBlocksPaletteCategory
		)
		var is_selected: bool = registered_id == _selected_category_id
		_apply_cell_visual_state(cell_button, category, is_selected)


func set_selected_node_filter(filter_tag: String) -> void:
	_selected_filter_tag = filter_tag
	if _controls.preset_filter_selector == null:
		return
	var matching_index: int = _find_filter_option_index(filter_tag)
	if matching_index >= 0:
		_controls.preset_filter_selector.select(matching_index)


func get_node_filter_selector() -> OptionButton:
	return _controls.preset_filter_selector


func apply_visual_theme(is_dark_theme: bool, scale_fraction: float) -> void:
	_is_dark_theme = is_dark_theme
	_scale_fraction = maxf(0.5, scale_fraction)
	_refresh_surface_and_filter_styles()
	_refresh_grid_metrics_and_buttons()


func _notification(what_notification: int) -> void:
	if what_notification == NOTIFICATION_DRAG_END:
		_clear_trash_drop_highlight()


func _can_drop_data(_at_position: Vector2, drag_data: Variant) -> bool:
	var can_trash: bool = BetterDotBlocksBlockWidget.is_canvas_block_drag_data(drag_data)
	_set_trash_drop_highlighted(can_trash)
	return can_trash


func _drop_data(_at_position: Vector2, drag_data: Variant) -> void:
	var can_trash: bool = BetterDotBlocksBlockWidget.is_canvas_block_drag_data(drag_data)
	_clear_trash_drop_highlight()
	if not can_trash:
		return
	var dragged_group_node_ids: Array[int] = BetterDotBlocksBlockWidget.extract_dragged_group_node_ids(drag_data)
	if dragged_group_node_ids.min() > 0:
		canvas_blocks_trashed.emit(dragged_group_node_ids)


func _build_header_surface() -> void:
	var background_panel: PanelContainer = PanelContainer.new()
	background_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(background_panel)
	_controls.background_panel = background_panel

	var inner_stack: VBoxContainer = VBoxContainer.new()
	inner_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner_stack.mouse_filter = Control.MOUSE_FILTER_PASS
	background_panel.add_child(inner_stack)
	_controls.inner_stack = inner_stack

	var filter_selector: OptionButton = _create_preset_filter_selector()
	inner_stack.add_child(filter_selector)
	_controls.preset_filter_selector = filter_selector

	var category_scroll: ScrollContainer = ScrollContainer.new()
	category_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	category_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	category_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	category_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	inner_stack.add_child(category_scroll)
	_controls.category_scroll = category_scroll

	var category_grid: GridContainer = GridContainer.new()
	category_grid.columns = BetterDotBlocksPaletteTheme.CATEGORY_GRID_COLUMN_COUNT
	category_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	category_grid.mouse_filter = Control.MOUSE_FILTER_PASS
	category_scroll.add_child(category_grid)
	_controls.category_grid = category_grid

	var bottom_divider: ColorRect = ColorRect.new()
	bottom_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom_divider)
	_controls.bottom_divider = bottom_divider


func _create_preset_filter_selector() -> OptionButton:
	var selector: OptionButton = OptionButton.new()
	selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selector.clip_text = true
	selector.focus_mode = Control.FOCUS_NONE
	selector.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	selector.tooltip_text = "Filter block categories by Godot node preset"

	_filter_tags = [
		BetterDotBlocksWorkspaceState.FILTER_AUTO_BY_SCRIPT,
		BetterDotBlocksWorkspaceState.FILTER_CORE_ONLY,
		FILTER_TAG_NODE_2D,
		FILTER_TAG_CHARACTER_BODY_2D,
		FILTER_TAG_NODE_3D,
		FILTER_TAG_CHARACTER_BODY_3D,
		BetterDotBlocksWorkspaceState.FILTER_ALL_CATEGORIES,
	]
	var filter_labels: Array[String] = [
		FILTER_LABEL_AUTO,
		FILTER_LABEL_CORE,
		FILTER_LABEL_NODE_2D,
		FILTER_LABEL_CHARACTER_BODY_2D,
		FILTER_LABEL_NODE_3D,
		FILTER_LABEL_CHARACTER_BODY_3D,
		FILTER_LABEL_ALL,
	]
	for option_index: int in range(filter_labels.size()):
		selector.add_item(filter_labels[option_index], option_index)
	selector.select(0)
	selector.item_selected.connect(_handle_filter_option_selected)
	return selector


func _refresh_surface_and_filter_styles() -> void:
	if _controls.background_panel != null:
		_controls.background_panel.add_theme_stylebox_override("panel", _build_panel_stylebox())

	if _controls.inner_stack != null:
		var scaled_gap_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
			FILTER_ROW_GAP_PIXELS,
			_scale_fraction
		)
		_controls.inner_stack.add_theme_constant_override("separation", scaled_gap_pixels)

	if _controls.preset_filter_selector != null:
		_apply_filter_selector_styles(_controls.preset_filter_selector)

	if _controls.bottom_divider != null:
		var divider_height_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
			BetterDotBlocksPaletteTheme.CATEGORY_DIVIDER_HEIGHT_PIXELS,
			_scale_fraction
		)
		_controls.bottom_divider.color = BetterDotBlocksPaletteTheme.resolve_divider_color(
			_is_dark_theme
		)
		_controls.bottom_divider.custom_minimum_size = Vector2(0.0, float(divider_height_pixels))


func _build_panel_stylebox() -> StyleBoxFlat:
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	var margin_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		OUTER_MARGIN_PIXELS,
		_scale_fraction
	)
	var base_surface: Color = BetterDotBlocksPaletteTheme.resolve_palette_surface_color(
		_is_dark_theme
	)
	panel_style.bg_color = (
		base_surface.lerp(
			BetterDotBlocksPaletteTheme.TRASH_BORDER_COLOR,
			BetterDotBlocksPaletteTheme.TRASH_OVERLAY_COLOR.a
		)
		if _is_trash_drop_hovered
		else base_surface
	)
	if _is_trash_drop_hovered:
		panel_style.border_color = BetterDotBlocksPaletteTheme.TRASH_BORDER_COLOR
		panel_style.set_border_width_all(TRASH_BORDER_WIDTH_PIXELS)
	panel_style.content_margin_left = margin_pixels
	panel_style.content_margin_right = margin_pixels
	panel_style.content_margin_top = margin_pixels
	panel_style.content_margin_bottom = margin_pixels
	return panel_style


func _apply_filter_selector_styles(selector: OptionButton) -> void:
	var font_size_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BetterDotBlocksPaletteTheme.ACTION_BUTTON_FONT_SIZE_PIXELS,
		_scale_fraction
	)
	selector.add_theme_font_size_override("font_size", font_size_pixels)
	var text_color: Color = BetterDotBlocksPaletteTheme.resolve_unselected_category_text_color(
		_is_dark_theme
	)
	selector.add_theme_color_override("font_color", text_color)
	selector.add_theme_color_override("font_hover_color", text_color)
	selector.add_theme_color_override("font_pressed_color", text_color)
	selector.add_theme_color_override("font_focus_color", text_color)

	var normal_style: StyleBoxFlat = _build_filter_selector_stylebox(false)
	var hover_style: StyleBoxFlat = _build_filter_selector_stylebox(true)
	selector.add_theme_stylebox_override("normal", normal_style)
	selector.add_theme_stylebox_override("hover", hover_style)
	selector.add_theme_stylebox_override("pressed", hover_style)
	selector.add_theme_stylebox_override("focus", hover_style)


func _build_filter_selector_stylebox(is_hovered: bool) -> StyleBoxFlat:
	var selector_style: StyleBoxFlat = StyleBoxFlat.new()
	selector_style.bg_color = (
		BetterDotBlocksPaletteTheme.resolve_palette_hover_color(_is_dark_theme)
		if is_hovered
		else BetterDotBlocksPaletteTheme.resolve_palette_surface_color(_is_dark_theme)
	)
	selector_style.border_color = BetterDotBlocksPaletteTheme.resolve_panel_border_color(
		_is_dark_theme
	)
	var border_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		FILTER_BORDER_WIDTH_PIXELS,
		_scale_fraction
	)
	var radius_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		FILTER_CORNER_RADIUS_PIXELS,
		_scale_fraction
	)
	var horizontal_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		FILTER_HORIZONTAL_PADDING_PIXELS,
		_scale_fraction
	)
	var vertical_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		FILTER_VERTICAL_PADDING_PIXELS,
		_scale_fraction
	)
	selector_style.set_border_width_all(border_pixels)
	selector_style.set_corner_radius_all(radius_pixels)
	selector_style.content_margin_left = horizontal_pixels
	selector_style.content_margin_right = horizontal_pixels
	selector_style.content_margin_top = vertical_pixels
	selector_style.content_margin_bottom = vertical_pixels
	return selector_style


func _refresh_grid_metrics_and_buttons() -> void:
	if _controls.category_grid == null:
		return
	var gap_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BetterDotBlocksPaletteTheme.CATEGORY_CELL_GAP_PIXELS,
		_scale_fraction
	)
	_controls.category_grid.add_theme_constant_override("h_separation", gap_pixels)
	_controls.category_grid.add_theme_constant_override("v_separation", gap_pixels)

	var cell_height_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BetterDotBlocksPaletteTheme.CATEGORY_CELL_HEIGHT_PIXELS,
		_scale_fraction
	)
	var font_size_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BetterDotBlocksPaletteTheme.CATEGORY_FONT_SIZE_PIXELS,
		_scale_fraction
	)
	for registered_key: Variant in _buttons_by_category_id.keys():
		var registered_id: String = str(registered_key)
		var cell_button: Button = _buttons_by_category_id[registered_id] as Button
		cell_button.custom_minimum_size = Vector2(0.0, float(cell_height_pixels))
		cell_button.add_theme_font_size_override("font_size", font_size_pixels)
	_update_scroll_container_height()
	set_selected_category(_selected_category_id)


func _update_scroll_container_height() -> void:
	if _controls.category_scroll == null:
		return
	var category_count: int = _buttons_by_category_id.size()
	var column_count: int = maxi(1, BetterDotBlocksPaletteTheme.CATEGORY_GRID_COLUMN_COUNT)
	var row_count: int = maxi(1, int(ceili(float(category_count) / float(column_count))))
	var cell_height_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BetterDotBlocksPaletteTheme.CATEGORY_CELL_HEIGHT_PIXELS,
		_scale_fraction
	)
	var gap_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BetterDotBlocksPaletteTheme.CATEGORY_CELL_GAP_PIXELS,
		_scale_fraction
	)
	var natural_height_pixels: int = (
		(row_count * cell_height_pixels) + (maxi(0, row_count - 1) * gap_pixels)
	)
	var maximum_scroll_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		MAXIMUM_CATEGORY_SCROLL_HEIGHT_PIXELS,
		_scale_fraction
	)
	var target_height_pixels: int = (
		mini(natural_height_pixels, maximum_scroll_pixels)
		if category_count > COMPACT_UNSCROLLED_CATEGORY_LIMIT
		else natural_height_pixels
	)
	_controls.category_scroll.custom_minimum_size = Vector2(0.0, float(target_height_pixels))


# With the "All" filter several node types share a short title, so those keep their full title.
func _count_short_titles(categories: Array[BetterDotBlocksPaletteCategory]) -> Dictionary:
	var short_title_counts_by_title: Dictionary = {}
	for category: BetterDotBlocksPaletteCategory in categories:
		if category == null:
			continue
		var short_title: String = category.resolve_short_title()
		short_title_counts_by_title[short_title] = int(short_title_counts_by_title.get(short_title, 0)) + 1
	return short_title_counts_by_title


func _create_category_button(
	category: BetterDotBlocksPaletteCategory,
	is_short_title_unique: bool
) -> Button:
	var cell_button: Button = Button.new()
	cell_button.text = (
		category.resolve_short_title()
		if is_short_title_unique
		else category.resolve_abbreviated_title()
	)
	cell_button.tooltip_text = (
		category.display_title + " (" + category.source_preset_name + ")"
		if not category.source_preset_name.is_empty()
		else category.display_title
	)
	cell_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	cell_button.clip_text = true
	cell_button.focus_mode = Control.FOCUS_NONE
	cell_button.mouse_filter = Control.MOUSE_FILTER_PASS
	cell_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	cell_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cell_height_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BetterDotBlocksPaletteTheme.CATEGORY_CELL_HEIGHT_PIXELS,
		_scale_fraction
	)
	var font_size_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BetterDotBlocksPaletteTheme.CATEGORY_FONT_SIZE_PIXELS,
		_scale_fraction
	)
	cell_button.custom_minimum_size = Vector2(0.0, float(cell_height_pixels))
	cell_button.add_theme_font_size_override("font_size", font_size_pixels)
	var target_category_id: String = category.category_id
	cell_button.pressed.connect(func() -> void: _handle_category_pressed(target_category_id))
	return cell_button


func _apply_cell_visual_state(
	cell_button: Button,
	category: BetterDotBlocksPaletteCategory,
	is_selected: bool
) -> void:
	var normal_style: StyleBoxFlat = _build_cell_stylebox(category.accent_color, is_selected, false)
	var hover_style: StyleBoxFlat = _build_cell_stylebox(category.accent_color, is_selected, true)
	cell_button.add_theme_stylebox_override("normal", normal_style)
	cell_button.add_theme_stylebox_override("hover", hover_style)
	cell_button.add_theme_stylebox_override("pressed", normal_style)

	var text_color: Color = (
		BetterDotBlocksPaletteTheme.BLOCK_TEXT_COLOR
		if is_selected
		else BetterDotBlocksPaletteTheme.resolve_unselected_category_text_color(_is_dark_theme)
	)
	cell_button.add_theme_color_override("font_color", text_color)
	cell_button.add_theme_color_override("font_hover_color", text_color)
	cell_button.add_theme_color_override("font_pressed_color", text_color)


func _build_cell_stylebox(
	accent_color: Color,
	is_selected: bool,
	is_hovered: bool
) -> StyleBoxFlat:
	var cell_style: StyleBoxFlat = StyleBoxFlat.new()
	var color_bar_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BetterDotBlocksPaletteTheme.CATEGORY_COLOR_BAR_WIDTH_PIXELS,
		_scale_fraction
	)
	var label_left_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		LABEL_LEFT_PADDING_PIXELS,
		_scale_fraction
	)
	var right_margin_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		OUTER_MARGIN_PIXELS,
		_scale_fraction
	)
	cell_style.border_width_left = color_bar_pixels
	cell_style.border_color = accent_color
	cell_style.content_margin_left = color_bar_pixels + label_left_pixels
	cell_style.content_margin_right = right_margin_pixels
	if is_selected:
		cell_style.bg_color = (
			accent_color.darkened(SELECTED_ACCENT_DARKEN_FRACTION)
			if _is_dark_theme
			else accent_color
		)
		return cell_style
	cell_style.bg_color = (
		BetterDotBlocksPaletteTheme.resolve_palette_hover_color(_is_dark_theme)
		if is_hovered
		else BetterDotBlocksPaletteTheme.resolve_palette_surface_color(_is_dark_theme)
	)
	return cell_style


func _find_filter_option_index(filter_tag: String) -> int:
	var normalized_target: String = filter_tag.strip_edges().to_lower()
	for option_index: int in range(_filter_tags.size()):
		if _filter_tags[option_index].to_lower() == normalized_target:
			return option_index
	return -1


func _handle_filter_option_selected(option_index: int) -> void:
	if option_index < 0 or option_index >= _filter_tags.size():
		return
	var chosen_tag: String = _filter_tags[option_index]
	if chosen_tag == _selected_filter_tag:
		return
	_selected_filter_tag = chosen_tag
	node_filter_changed.emit(chosen_tag)


func _handle_category_pressed(category_id: String) -> void:
	set_selected_category(category_id)
	category_selected.emit(category_id)


func _set_trash_drop_highlighted(should_highlight: bool) -> void:
	if _is_trash_drop_hovered == should_highlight:
		return
	_is_trash_drop_hovered = should_highlight
	if _controls.background_panel != null:
		_controls.background_panel.add_theme_stylebox_override("panel", _build_panel_stylebox())


func _clear_trash_drop_highlight() -> void:
	_set_trash_drop_highlighted(false)


func _clear_existing_buttons() -> void:
	_buttons_by_category_id.clear()
	_categories_by_id.clear()
	if _controls.category_grid == null:
		return
	for existing_child: Node in _controls.category_grid.get_children():
		_controls.category_grid.remove_child(existing_child)
		existing_child.queue_free()
