@tool
class_name BetterDotBlocksPaletteDrawer
extends PanelContainer
## Scrollable Droplet block drawer displaying scaled template previews and accepting trash drops.

signal template_activated(template_id: String)
signal canvas_block_trashed(node_id: int)

const DRAWER_BORDER_WIDTH_PIXELS: int = 1
const TRASH_BORDER_WIDTH_PIXELS: float = 2.0
const TRASH_BADGE_VERTICAL_OFFSET_PIXELS: float = 14.0
const TRASH_BADGE_HORIZONTAL_PADDING_PIXELS: float = 10.0
const TRASH_BADGE_HEIGHT_PIXELS: float = 26.0
const TRASH_BADGE_BACKGROUND_ALPHA_FRACTION: float = 0.92
const HALF_EXTENT_FRACTION: float = 0.5
const TRASH_PROMPT_TEXT: String = "Drop here to remove block"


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


func show_templates(templates: Array[BetterDotBlocksTemplate]) -> void:
	_displayed_templates = templates.duplicate()
	_rebuild_preview_widgets(true)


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
	var dragged_node_id: int = BetterDotBlocksBlockWidget.extract_dragged_node_id(drag_data)
	if dragged_node_id > 0:
		canvas_block_trashed.emit(dragged_node_id)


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

	for template: BetterDotBlocksTemplate in _displayed_templates:
		if template == null:
			continue
		var preview_widget: BetterDotBlocksBlockWidget = _create_preview_widget(template)
		_template_stack.add_child(preview_widget)


func _create_preview_widget(template: BetterDotBlocksTemplate) -> BetterDotBlocksBlockWidget:
	var preview_widget: BetterDotBlocksBlockWidget = BetterDotBlocksBlockWidget.new()
	preview_widget.configure_for_palette_template(template, _is_dark_theme, _scale_fraction)
	preview_widget.bind_canvas_drop_delegate(self)
	preview_widget.palette_template_clicked.connect(_handle_template_clicked)
	return preview_widget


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
