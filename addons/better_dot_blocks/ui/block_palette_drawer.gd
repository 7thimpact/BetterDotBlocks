@tool
class_name BetterDotBlocksPaletteDrawer
extends PanelContainer
## Scrollable Droplet block drawer displaying scaled template previews and accepting trash drops.

signal template_activated(template_id: String)
signal canvas_blocks_trashed(node_ids: Array[int])
signal template_pin_toggled(template_id: String)

const DRAWER_BORDER_WIDTH_PIXELS: int = 1
const TRASH_BORDER_WIDTH_PIXELS: float = 2.0
const TRASH_BADGE_VERTICAL_OFFSET_PIXELS: float = 14.0
const TRASH_BADGE_HORIZONTAL_PADDING_PIXELS: float = 10.0
const TRASH_BADGE_HEIGHT_PIXELS: float = 26.0
const TRASH_BADGE_BACKGROUND_ALPHA_FRACTION: float = 0.92
const HALF_EXTENT_FRACTION: float = 0.5
const TRASH_PROMPT_TEXT: String = "Drop here to remove block"
const HEADING_ACCENT_WIDTH_PIXELS: int = 4
const HEADING_LEFT_PADDING_PIXELS: int = 6
const HEADING_TOP_PADDING_PIXELS: int = 4
const MESSAGE_FONT_SIZE_PIXELS: int = 12
const CONTEXT_ACTION_TOGGLE_PIN_ID: int = 0
const CONTEXT_ACTION_INSERT_ID: int = 1
const CONTEXT_LABEL_PIN: String = "Pin to Pinned"
const CONTEXT_LABEL_UNPIN: String = "Unpin"
const CONTEXT_LABEL_INSERT: String = "Insert block"


class PaletteTrashOverlay extends Control:
	var _is_active: bool = false
	var _scale_fraction: float = 1.0
	var _label_font: SystemFont = BetterDotBlocksBlockWidget.create_monospace_font()

	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false

	func set_overlay_state(is_active: bool, scale_fraction: float) -> void:
		_is_active = is_active
		_scale_fraction = maxf(0.5, scale_fraction)
		visible = is_active
		queue_redraw()

	func _draw() -> void:
		if not _is_active:
			return
		var full_bounds: Rect2 = Rect2(Vector2.ZERO, size)
		draw_rect(full_bounds, BetterDotBlocksPaletteTheme.TRASH_OVERLAY_COLOR, true)
		draw_rect(
			full_bounds,
			BetterDotBlocksPaletteTheme.TRASH_BORDER_COLOR,
			false,
			TRASH_BORDER_WIDTH_PIXELS
		)

		var font_size_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
			BetterDotBlocksPaletteTheme.ACTION_BUTTON_FONT_SIZE_PIXELS,
			_scale_fraction
		)
		var badge_height_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
			TRASH_BADGE_HEIGHT_PIXELS,
			_scale_fraction
		)
		var horizontal_padding_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
			TRASH_BADGE_HORIZONTAL_PADDING_PIXELS,
			_scale_fraction
		)
		var top_offset_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
			TRASH_BADGE_VERTICAL_OFFSET_PIXELS,
			_scale_fraction
		)
		var badge_width_pixels: float = maxf(
			horizontal_padding_pixels * 2.0,
			size.x - (horizontal_padding_pixels * 2.0)
		)
		var badge_bounds: Rect2 = Rect2(
			Vector2(horizontal_padding_pixels, top_offset_pixels),
			Vector2(badge_width_pixels, badge_height_pixels)
		)
		var badge_fill: Color = BetterDotBlocksPaletteTheme.TRASH_BORDER_COLOR
		badge_fill.a = TRASH_BADGE_BACKGROUND_ALPHA_FRACTION
		draw_rect(badge_bounds, badge_fill, true)

		var ascent_pixels: float = _label_font.get_ascent(font_size_pixels)
		var descent_pixels: float = _label_font.get_descent(font_size_pixels)
		var baseline_vertical_pixels: float = (
			badge_bounds.position.y
			+ (badge_height_pixels * HALF_EXTENT_FRACTION)
			+ ((ascent_pixels - descent_pixels) * HALF_EXTENT_FRACTION)
		)
		draw_string(
			_label_font,
			Vector2(badge_bounds.position.x, baseline_vertical_pixels),
			TRASH_PROMPT_TEXT,
			HORIZONTAL_ALIGNMENT_CENTER,
			badge_bounds.size.x,
			font_size_pixels,
			BetterDotBlocksPaletteTheme.PALETTE_SELECTED_TEXT_COLOR
		)


var _scroll_area: ScrollContainer = null
var _content_margin: MarginContainer = null
var _template_stack: VBoxContainer = null
var _trash_overlay: PaletteTrashOverlay = null
var _displayed_templates: Array[BetterDotBlocksTemplate] = []
## Non-empty only while showing search results, which get a heading per category.
var _heading_categories_by_id: Dictionary = {}
var _empty_message: String = ""
var _pinned_template_ids: Array[String] = []
var _context_popup: PopupMenu = null
var _context_template_id: String = ""
var _is_dark_theme: bool = false
var _scale_fraction: float = 1.0
var _is_trash_drop_hovered: bool = false


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_exited.connect(clear_trash_drop_highlight)
	_apply_surface_style()
	_build_scroll_hierarchy()


func show_templates(
	templates: Array[BetterDotBlocksTemplate],
	empty_message: String = ""
) -> void:
	_displayed_templates = templates.duplicate()
	_heading_categories_by_id = {}
	_empty_message = empty_message
	_rebuild_preview_widgets(true)


## Expects templates already grouped by category, as the catalog search returns them.
func show_search_results(
	templates: Array[BetterDotBlocksTemplate],
	categories_by_id: Dictionary,
	empty_message: String
) -> void:
	_displayed_templates = templates.duplicate()
	_heading_categories_by_id = categories_by_id
	_empty_message = empty_message
	_rebuild_preview_widgets(true)


func list_displayed_templates() -> Array[BetterDotBlocksTemplate]:
	return _displayed_templates.duplicate()


func set_pinned_template_ids(pinned_template_ids: Array[String]) -> void:
	_pinned_template_ids = pinned_template_ids.duplicate()


## Public so tests and keyboard paths can open the same menu a right-click opens.
func open_template_context_menu(template_id: String) -> PopupMenu:
	_context_template_id = template_id
	var context_popup: PopupMenu = _ensure_context_popup()
	context_popup.clear()
	var is_pinned: bool = _pinned_template_ids.has(template_id)
	context_popup.add_item(
		CONTEXT_LABEL_UNPIN if is_pinned else CONTEXT_LABEL_PIN,
		CONTEXT_ACTION_TOGGLE_PIN_ID
	)
	context_popup.add_item(CONTEXT_LABEL_INSERT, CONTEXT_ACTION_INSERT_ID)
	if is_inside_tree():
		context_popup.position = DisplayServer.mouse_get_position()
		context_popup.popup()
	return context_popup


func choose_context_action(action_id: int) -> void:
	if _context_template_id.is_empty():
		return
	if action_id == CONTEXT_ACTION_TOGGLE_PIN_ID:
		template_pin_toggled.emit(_context_template_id)
		return
	if action_id == CONTEXT_ACTION_INSERT_ID:
		template_activated.emit(_context_template_id)


func apply_visual_theme(is_dark_theme: bool, scale_fraction: float) -> void:
	_is_dark_theme = is_dark_theme
	_scale_fraction = maxf(0.5, scale_fraction)
	_apply_surface_style()
	_apply_layout_spacing()
	if _trash_overlay != null:
		_trash_overlay.set_overlay_state(_is_trash_drop_hovered, _scale_fraction)
	_rebuild_preview_widgets(false)


func evaluate_trash_drop(drag_data: Variant) -> bool:
	var can_trash: bool = BetterDotBlocksBlockWidget.is_canvas_block_drag_data(drag_data)
	_set_trash_drop_highlighted(can_trash)
	return can_trash


func perform_trash_drop(drag_data: Variant) -> void:
	var can_trash: bool = BetterDotBlocksBlockWidget.is_canvas_block_drag_data(drag_data)
	clear_trash_drop_highlight()
	if not can_trash:
		return
	var dragged_group_node_ids: Array[int] = BetterDotBlocksBlockWidget.extract_dragged_group_node_ids(drag_data)
	if dragged_group_node_ids.min() > 0:
		canvas_blocks_trashed.emit(dragged_group_node_ids)


func clear_trash_drop_highlight() -> void:
	_set_trash_drop_highlighted(false)


func _notification(what_notification: int) -> void:
	if what_notification == NOTIFICATION_DRAG_END:
		clear_trash_drop_highlight()


func _can_drop_data(_at_position: Vector2, drag_data: Variant) -> bool:
	return evaluate_trash_drop(drag_data)


func _drop_data(_at_position: Vector2, drag_data: Variant) -> void:
	perform_trash_drop(drag_data)


func _apply_surface_style() -> void:
	var surface_style: StyleBoxFlat = StyleBoxFlat.new()
	surface_style.bg_color = BetterDotBlocksPaletteTheme.resolve_palette_surface_color(
		_is_dark_theme
	)
	var border_width_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		DRAWER_BORDER_WIDTH_PIXELS,
		_scale_fraction
	)
	surface_style.border_width_right = border_width_pixels
	surface_style.border_color = BetterDotBlocksPaletteTheme.resolve_panel_border_color(
		_is_dark_theme
	)
	add_theme_stylebox_override("panel", surface_style)


func _build_scroll_hierarchy() -> void:
	_scroll_area = ScrollContainer.new()
	_scroll_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll_area.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll_area.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_scroll_area)

	_content_margin = MarginContainer.new()
	_content_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll_area.add_child(_content_margin)

	_template_stack = VBoxContainer.new()
	_template_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_template_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content_margin.add_child(_template_stack)

	_trash_overlay = PaletteTrashOverlay.new()
	add_child(_trash_overlay)

	_apply_layout_spacing()


func _apply_layout_spacing() -> void:
	if _content_margin != null:
		var padding_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
			BetterDotBlocksPaletteTheme.PALETTE_DRAWER_PADDING_PIXELS,
			_scale_fraction
		)
		_content_margin.add_theme_constant_override("margin_left", padding_pixels)
		_content_margin.add_theme_constant_override("margin_right", padding_pixels)
		_content_margin.add_theme_constant_override("margin_top", padding_pixels)
		_content_margin.add_theme_constant_override("margin_bottom", padding_pixels)

	if _template_stack != null:
		var spacing_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
			BetterDotBlocksPaletteTheme.PALETTE_BLOCK_SPACING_PIXELS,
			_scale_fraction
		)
		_template_stack.add_theme_constant_override("separation", spacing_pixels)


func _rebuild_preview_widgets(should_reset_scroll: bool) -> void:
	if _template_stack == null:
		return
	_clear_template_widgets()
	if should_reset_scroll and _scroll_area != null:
		_scroll_area.scroll_vertical = 0

	if _displayed_templates.is_empty() and not _empty_message.is_empty():
		_template_stack.add_child(_create_message_label(_empty_message))
		return
	var previous_category_id: String = ""
	for template: BetterDotBlocksTemplate in _displayed_templates:
		if template == null:
			continue
		var category_id: String = template.identity.category_id
		if _heading_categories_by_id.has(category_id) and category_id != previous_category_id:
			var heading_category: BetterDotBlocksPaletteCategory = _heading_categories_by_id[category_id]
			_template_stack.add_child(_create_category_heading(heading_category))
		previous_category_id = category_id
		_template_stack.add_child(_create_preview_widget(template))


func _create_preview_widget(template: BetterDotBlocksTemplate) -> BetterDotBlocksBlockWidget:
	var preview_widget: BetterDotBlocksBlockWidget = BetterDotBlocksBlockWidget.new()
	preview_widget.configure_for_palette_template(template, _is_dark_theme, _scale_fraction)
	preview_widget.palette_template_clicked.connect(_handle_template_clicked)
	preview_widget.palette_template_context_requested.connect(open_template_context_menu)
	return preview_widget


func _create_category_heading(category: BetterDotBlocksPaletteCategory) -> PanelContainer:
	var heading_panel: PanelContainer = PanelContainer.new()
	heading_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var heading_style: StyleBoxFlat = StyleBoxFlat.new()
	heading_style.bg_color = Color.TRANSPARENT
	heading_style.border_color = category.accent_color
	heading_style.border_width_left = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		HEADING_ACCENT_WIDTH_PIXELS,
		_scale_fraction
	)
	heading_style.content_margin_left = BetterDotBlocksPaletteTheme.scale_pixels(
		float(HEADING_LEFT_PADDING_PIXELS),
		_scale_fraction
	)
	heading_style.content_margin_top = BetterDotBlocksPaletteTheme.scale_pixels(
		float(HEADING_TOP_PADDING_PIXELS),
		_scale_fraction
	)
	heading_panel.add_theme_stylebox_override("panel", heading_style)
	var heading_label: Label = _create_message_label(category.display_title)
	heading_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	heading_panel.add_child(heading_label)
	return heading_panel


func _create_message_label(message_text: String) -> Label:
	var message_label: Label = Label.new()
	message_label.text = message_text
	message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	message_label.add_theme_font_size_override(
		"font_size",
		BetterDotBlocksPaletteTheme.scale_integer_pixels(MESSAGE_FONT_SIZE_PIXELS, _scale_fraction)
	)
	message_label.add_theme_color_override(
		"font_color",
		BetterDotBlocksPaletteTheme.resolve_unselected_category_text_color(_is_dark_theme)
	)
	return message_label


func _ensure_context_popup() -> PopupMenu:
	if _context_popup != null:
		return _context_popup
	_context_popup = PopupMenu.new()
	_context_popup.id_pressed.connect(choose_context_action)
	add_child(_context_popup)
	return _context_popup


func _set_trash_drop_highlighted(should_highlight: bool) -> void:
	if _is_trash_drop_hovered == should_highlight:
		return
	_is_trash_drop_hovered = should_highlight
	if _trash_overlay != null:
		_trash_overlay.set_overlay_state(should_highlight, _scale_fraction)


func _handle_template_clicked(template_id: String) -> void:
	template_activated.emit(template_id)


func _clear_template_widgets() -> void:
	if _template_stack == null:
		return
	for existing_child: Node in _template_stack.get_children():
		_template_stack.remove_child(existing_child)
		existing_child.queue_free()
