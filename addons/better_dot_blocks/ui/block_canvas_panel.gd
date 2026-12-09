@tool
class_name BetterDotBlocksCanvasPanel
extends PanelContainer
## Line-numbered Droplet block canvas with synchronized left gutter, root drop zone, and target bar.

signal template_dropped(template_id: String, target_container_node_id: int)
signal socket_value_changed(node_id: int, socket_index: int, updated_text: String)
signal container_target_toggled(node_id: int)
signal target_reset_requested()
signal block_move_requested(node_id: int, direction_offset: int)
signal block_delete_requested(node_id: int)
signal zoom_step_requested(step_count: int)
signal zoom_reset_requested()

const STATUS_BAR_HEIGHT_PIXELS: int = 26
## The status strip expands to fill the row, so it needs no minimum width of its own.
const STATUS_BAR_MINIMUM_WIDTH_PIXELS: int = 0
const STATUS_BAR_HORIZONTAL_PADDING_PIXELS: int = 10
const STATUS_BAR_BORDER_WIDTH_PIXELS: int = 1
const STATUS_BAR_ACTIVE_LEFT_BAR_PIXELS: int = 4
const STATUS_BAR_ACTIVE_TINT_ALPHA_FRACTION: float = 0.10

const ZOOM_BUTTON_MINIMUM_WIDTH_PIXELS: int = 26
const ZOOM_PERCENT_BUTTON_MINIMUM_WIDTH_PIXELS: int = 52
const ZOOM_OUT_TEXT: String = "−"
const ZOOM_IN_TEXT: String = "+"
const ZOOM_OUT_TOOLTIP: String = "Zoom out (Ctrl/Cmd + mouse wheel down, Ctrl/Cmd + −, or pinch)"
const ZOOM_IN_TOOLTIP: String = "Zoom in (Ctrl/Cmd + mouse wheel up, Ctrl/Cmd + +, or pinch)"
const ZOOM_RESET_TOOLTIP: String = "Reset zoom to 100% (Ctrl/Cmd + 0)"
const PERCENT_PER_FRACTION: float = 100.0

const TOP_LEVEL_TARGET_TEXT: String = "Target: Top-level script"
const NESTED_TARGET_TEXT: String = "Target: Nested block (Click to reset to top-level)"

const FIRST_LINE_NUMBER_TEXT: String = "1"
const GUTTER_BORDER_WIDTH_PIXELS: float = 1.0
const GUTTER_HORIZONTAL_PADDING_PIXELS: float = 6.0
const MINIMUM_GUTTER_TEXT_WIDTH_PIXELS: float = 1.0
const EMPTY_GUTTER_HEADER_HALF_HEIGHT_PIXELS: float = 14.0
const BASELINE_CENTER_FRACTION: float = 0.5
const BLANK_LINE_SPACER_HEIGHT_PIXELS: float = 14.0


class LineNumberGutter extends Control:
	var _markers: Array[BetterDotBlocksBlockWidget.LineNumberMarker] = []
	var _code_font: SystemFont = BetterDotBlocksBlockWidget.create_monospace_font()

	var _is_dark_theme: bool = false
	var _scale_fraction: float = 1.0

	func set_dark_theme(is_dark_theme: bool) -> void:
		_is_dark_theme = is_dark_theme
		queue_redraw()

	func set_scale_fraction(scale_fraction: float) -> void:
		_scale_fraction = scale_fraction
		custom_minimum_size.x = BetterDotBlocksPaletteTheme.scale_pixels(
			float(BetterDotBlocksPaletteTheme.GUTTER_MINIMUM_WIDTH_PIXELS),
			scale_fraction
		)
		queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(
			float(BetterDotBlocksPaletteTheme.GUTTER_MINIMUM_WIDTH_PIXELS),
			0.0
		)
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_line_markers(
		updated_markers: Array[BetterDotBlocksBlockWidget.LineNumberMarker]
	) -> void:
		_markers = updated_markers
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), BetterDotBlocksPaletteTheme.resolve_gutter_background_color(_is_dark_theme))
		var divider_horizontal_pixels: float = size.x - (
			GUTTER_BORDER_WIDTH_PIXELS * BASELINE_CENTER_FRACTION
		)
		draw_line(
			Vector2(divider_horizontal_pixels, 0.0),
			Vector2(divider_horizontal_pixels, size.y),
			BetterDotBlocksPaletteTheme.resolve_panel_border_color(_is_dark_theme),
			GUTTER_BORDER_WIDTH_PIXELS
		)
		if _markers.is_empty():
			var first_center_pixels: float = (
				float(BetterDotBlocksPaletteTheme.CANVAS_PADDING_PIXELS)
				+ EMPTY_GUTTER_HEADER_HALF_HEIGHT_PIXELS
			)
			_draw_centered_line_label(FIRST_LINE_NUMBER_TEXT, first_center_pixels)
			return
		for marker: BetterDotBlocksBlockWidget.LineNumberMarker in _markers:
			var local_center_pixels: float = (
				marker.vertical_center_global_pixels - global_position.y
			)
			_draw_centered_line_label(str(marker.line_number), local_center_pixels)

	func _draw_centered_line_label(
		line_text: String,
		vertical_center_pixels: float
	) -> void:
		var font_size_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
			BetterDotBlocksPaletteTheme.CODE_FONT_SIZE_PIXELS,
			_scale_fraction
		)
		var ascent_pixels: float = _code_font.get_ascent(font_size_pixels)
		var descent_pixels: float = _code_font.get_descent(font_size_pixels)
		var baseline_vertical_pixels: float = (
			vertical_center_pixels
			+ ((ascent_pixels - descent_pixels) * BASELINE_CENTER_FRACTION)
		)
		var total_horizontal_padding_pixels: float = (
			GUTTER_HORIZONTAL_PADDING_PIXELS + GUTTER_HORIZONTAL_PADDING_PIXELS
		)
		var available_width_pixels: float = maxf(
			MINIMUM_GUTTER_TEXT_WIDTH_PIXELS,
			size.x - total_horizontal_padding_pixels
		)
		draw_string(
			_code_font,
			Vector2(GUTTER_HORIZONTAL_PADDING_PIXELS, baseline_vertical_pixels),
			line_text,
			HORIZONTAL_ALIGNMENT_RIGHT,
			available_width_pixels,
			font_size_pixels,
			BetterDotBlocksPaletteTheme.resolve_gutter_text_color(_is_dark_theme)
		)


class CanvasRootDropZone extends MarginContainer:
	signal root_template_dropped(template_id: String)

	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_PASS
		var padding_pixels: int = BetterDotBlocksPaletteTheme.CANVAS_PADDING_PIXELS
		add_theme_constant_override("margin_left", padding_pixels)
		add_theme_constant_override("margin_right", padding_pixels)
		add_theme_constant_override("margin_top", padding_pixels)
		add_theme_constant_override("margin_bottom", padding_pixels)

	func _can_drop_data(_at_position: Vector2, drag_data: Variant) -> bool:
		return BetterDotBlocksBlockWidget.is_palette_template_drag_data(drag_data)

	func _drop_data(at_position: Vector2, drag_data: Variant) -> void:
		if not _can_drop_data(at_position, drag_data):
			return
		var dropped_template_id: String = BetterDotBlocksBlockWidget.extract_dragged_template_id(
			drag_data
		)
		root_template_dropped.emit(dropped_template_id)


class CanvasLayoutControls extends RefCounted:
	var status_button: Button = null
	var zoom_buttons: Array[Button] = []
	var zoom_percent_button: Button = null
	var scroll_area: ScrollContainer = null
	var gutter: LineNumberGutter = null
	var root_drop_zone: CanvasRootDropZone = null
	var block_stack: VBoxContainer = null
	var root_widgets: Array[BetterDotBlocksBlockWidget] = []


var _layout: CanvasLayoutControls = CanvasLayoutControls.new()
var _serializer: BetterDotBlocksGdscriptSerializer = BetterDotBlocksGdscriptSerializer.new()
var _is_nested_target_active: bool = false
var _is_dark_theme: bool = false
var _scale_fraction: float = 1.0
var _toolbar_scale_fraction: float = 1.0
var _last_root_blocks: Array[BetterDotBlocksNode] = []
var _last_selected_container_node_id: int = BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID
var _zoom_input_interpreter: BetterDotBlocksZoomInputInterpreter = BetterDotBlocksZoomInputInterpreter.new()


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	_apply_canvas_surface_style()
	_build_canvas_layout()
	_update_target_status_strip(BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID)


func render_document_blocks(
	root_blocks: Array[BetterDotBlocksNode],
	selected_container_node_id: int
) -> void:
	_last_root_blocks = root_blocks
	_last_selected_container_node_id = selected_container_node_id
	_serializer.assign_line_numbers_only(root_blocks)
	_update_target_status_strip(selected_container_node_id)
	_clear_block_stack()

	if _layout.block_stack == null:
		return
	var block_stack: VBoxContainer = _layout.block_stack
	for block_node: BetterDotBlocksNode in root_blocks:
		if block_node.structure.is_blank_line:
			block_stack.add_child(_create_blank_line_spacer())
			continue
		var block_widget: BetterDotBlocksBlockWidget = _create_root_block_widget(
			block_node,
			selected_container_node_id
		)
		_layout.root_widgets.append(block_widget)
		block_stack.add_child(block_widget)

	_schedule_gutter_refresh()


func apply_visual_theme(is_dark_theme: bool, scale_fraction: float) -> void:
	_is_dark_theme = is_dark_theme
	_scale_fraction = maxf(0.5, scale_fraction)
	_apply_canvas_surface_style()
	_apply_zoom_bar_styles()
	if _layout.gutter != null:
		var gutter: LineNumberGutter = _layout.gutter
		gutter.set_dark_theme(is_dark_theme)
		gutter.set_scale_fraction(_scale_fraction)
	render_document_blocks(_last_root_blocks, _last_selected_container_node_id)


## The status strip and zoom bar follow the editor interface scale, not the canvas zoom,
## so the zoom controls stay put while the blocks grow or shrink.
func apply_toolbar_scale(interface_scale_fraction: float) -> void:
	_toolbar_scale_fraction = maxf(
		BetterDotBlocksWorkspaceState.MINIMUM_INTERFACE_SCALE_FRACTION,
		interface_scale_fraction
	)
	if _layout.status_button != null:
		_scale_toolbar_button(_layout.status_button, STATUS_BAR_MINIMUM_WIDTH_PIXELS)
	for zoom_button: Button in _layout.zoom_buttons:
		var base_width_pixels: int = (
			ZOOM_PERCENT_BUTTON_MINIMUM_WIDTH_PIXELS
			if zoom_button == _layout.zoom_percent_button
			else ZOOM_BUTTON_MINIMUM_WIDTH_PIXELS
		)
		_scale_toolbar_button(zoom_button, base_width_pixels)
	_apply_zoom_bar_styles()
	_update_target_status_strip(_last_selected_container_node_id)


func _scale_toolbar_button(toolbar_button: Button, base_width_pixels: int) -> void:
	toolbar_button.custom_minimum_size = Vector2(
		float(_scale_toolbar_pixels(base_width_pixels)),
		float(_scale_toolbar_pixels(STATUS_BAR_HEIGHT_PIXELS))
	)
	toolbar_button.add_theme_font_size_override(
		"font_size",
		_scale_toolbar_pixels(BetterDotBlocksPaletteTheme.ACTION_BUTTON_FONT_SIZE_PIXELS)
	)


func _scale_toolbar_pixels(base_pixels: int) -> int:
	if base_pixels <= 0:
		return 0
	return BetterDotBlocksPaletteTheme.scale_integer_pixels(base_pixels, _toolbar_scale_fraction)


# Zoom is read in _input rather than _gui_input because the scroll area consumes wheel events
# (and socket LineEdits stop them) before they can bubble up to this panel.
func _input(input_event: InputEvent) -> void:
	if not _is_zoom_input_target(input_event):
		return
	var zoom_request: BetterDotBlocksZoomInputInterpreter.ZoomRequest = (
		_zoom_input_interpreter.interpret_input_event(input_event)
	)
	if not zoom_request.is_zoom_request():
		return
	get_viewport().set_input_as_handled()
	if zoom_request.kind == BetterDotBlocksZoomInputInterpreter.RequestKind.RESET:
		zoom_reset_requested.emit()
		return
	if zoom_request.step_count != 0:
		zoom_step_requested.emit(zoom_request.step_count)


func set_zoom_display(zoom_fraction: float) -> void:
	if _layout.zoom_percent_button == null:
		return
	var zoom_percent_button: Button = _layout.zoom_percent_button
	zoom_percent_button.text = str(roundi(zoom_fraction * PERCENT_PER_FRACTION)) + "%"


func _is_zoom_input_target(input_event: InputEvent) -> bool:
	if not is_visible_in_tree():
		return false
	if input_event is InputEventMouse:
		return _is_point_over_canvas((input_event as InputEventMouse).position)
	if input_event is InputEventGesture:
		return _is_point_over_canvas((input_event as InputEventGesture).position)
	if input_event is InputEventKey:
		return _is_point_over_canvas(get_global_mouse_position()) or _has_focus_within_canvas()
	return false


func _is_point_over_canvas(viewport_point_pixels: Vector2) -> bool:
	return get_global_rect().has_point(viewport_point_pixels)


func _has_focus_within_canvas() -> bool:
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	if focus_owner == null:
		return false
	return focus_owner == self or is_ancestor_of(focus_owner)


func refresh_line_numbers(root_blocks: Array[BetterDotBlocksNode]) -> void:
	_serializer.assign_line_numbers_only(root_blocks)
	_schedule_gutter_refresh()


func get_root_block_widgets() -> Array[BetterDotBlocksBlockWidget]:
	return _layout.root_widgets


func _can_drop_data(_at_position: Vector2, drag_data: Variant) -> bool:
	return BetterDotBlocksBlockWidget.is_palette_template_drag_data(drag_data)


func _drop_data(at_position: Vector2, drag_data: Variant) -> void:
	if not _can_drop_data(at_position, drag_data):
		return
	var dropped_template_id: String = BetterDotBlocksBlockWidget.extract_dragged_template_id(
		drag_data
	)
	_handle_root_template_dropped(dropped_template_id)


func _apply_canvas_surface_style() -> void:
	var surface_style: StyleBoxFlat = StyleBoxFlat.new()
	surface_style.bg_color = BetterDotBlocksPaletteTheme.resolve_canvas_surface_color(_is_dark_theme)
	add_theme_stylebox_override("panel", surface_style)


func _build_canvas_layout() -> void:
	var outer_column: VBoxContainer = VBoxContainer.new()
	outer_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer_column.add_theme_constant_override("separation", 0)
	add_child(outer_column)

	var status_row: HBoxContainer = HBoxContainer.new()
	status_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_row.add_theme_constant_override("separation", 0)
	outer_column.add_child(status_row)

	var status_button: Button = _create_status_strip_button()
	status_row.add_child(status_button)
	_layout.status_button = status_button
	_append_zoom_bar(status_row)

	var scroll_area: ScrollContainer = ScrollContainer.new()
	scroll_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer_column.add_child(scroll_area)
	_layout.scroll_area = scroll_area

	var editor_columns: HBoxContainer = HBoxContainer.new()
	editor_columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	editor_columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	editor_columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	editor_columns.add_theme_constant_override("separation", 0)
	scroll_area.add_child(editor_columns)

	_populate_editor_columns(editor_columns)


func _populate_editor_columns(editor_columns: HBoxContainer) -> void:
	var gutter: LineNumberGutter = LineNumberGutter.new()
	editor_columns.add_child(gutter)
	_layout.gutter = gutter

	var root_drop_zone: CanvasRootDropZone = CanvasRootDropZone.new()
	root_drop_zone.root_template_dropped.connect(_handle_root_template_dropped)
	editor_columns.add_child(root_drop_zone)
	_layout.root_drop_zone = root_drop_zone

	var block_stack: VBoxContainer = VBoxContainer.new()
	block_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	block_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	block_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	block_stack.add_theme_constant_override(
		"separation",
		BetterDotBlocksPaletteTheme.BLOCK_STACK_SPACING_PIXELS
	)
	block_stack.sort_children.connect(_refresh_gutter_markers)
	root_drop_zone.add_child(block_stack)
	_layout.block_stack = block_stack


func _create_status_strip_button() -> Button:
	var status_button: Button = Button.new()
	status_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	status_button.focus_mode = Control.FOCUS_NONE
	status_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_button.custom_minimum_size = Vector2(0.0, float(STATUS_BAR_HEIGHT_PIXELS))
	status_button.add_theme_font_size_override(
		"font_size",
		BetterDotBlocksPaletteTheme.ACTION_BUTTON_FONT_SIZE_PIXELS
	)
	status_button.pressed.connect(_handle_status_strip_pressed)
	return status_button


func _append_zoom_bar(status_row: HBoxContainer) -> void:
	var zoom_out_button: Button = _create_zoom_bar_button(
		ZOOM_OUT_TEXT,
		ZOOM_OUT_TOOLTIP,
		ZOOM_BUTTON_MINIMUM_WIDTH_PIXELS
	)
	zoom_out_button.pressed.connect(_handle_zoom_out_pressed)
	status_row.add_child(zoom_out_button)

	var zoom_percent_button: Button = _create_zoom_bar_button(
		"100%",
		ZOOM_RESET_TOOLTIP,
		ZOOM_PERCENT_BUTTON_MINIMUM_WIDTH_PIXELS
	)
	zoom_percent_button.pressed.connect(_handle_zoom_reset_pressed)
	status_row.add_child(zoom_percent_button)
	_layout.zoom_percent_button = zoom_percent_button

	var zoom_in_button: Button = _create_zoom_bar_button(
		ZOOM_IN_TEXT,
		ZOOM_IN_TOOLTIP,
		ZOOM_BUTTON_MINIMUM_WIDTH_PIXELS
	)
	zoom_in_button.pressed.connect(_handle_zoom_in_pressed)
	status_row.add_child(zoom_in_button)

	_layout.zoom_buttons = [zoom_out_button, zoom_percent_button, zoom_in_button]
	_apply_zoom_bar_styles()


func _create_zoom_bar_button(
	button_text: String,
	tooltip: String,
	minimum_width_pixels: int
) -> Button:
	var zoom_button: Button = Button.new()
	zoom_button.text = button_text
	zoom_button.tooltip_text = tooltip
	zoom_button.focus_mode = Control.FOCUS_NONE
	zoom_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	zoom_button.custom_minimum_size = Vector2(
		float(minimum_width_pixels),
		float(STATUS_BAR_HEIGHT_PIXELS)
	)
	zoom_button.add_theme_font_size_override(
		"font_size",
		BetterDotBlocksPaletteTheme.ACTION_BUTTON_FONT_SIZE_PIXELS
	)
	return zoom_button


func _apply_zoom_bar_styles() -> void:
	var text_color: Color = BetterDotBlocksPaletteTheme.resolve_unselected_category_text_color(
		_is_dark_theme
	)
	var idle_style: StyleBoxFlat = _build_status_strip_stylebox(false)
	idle_style.content_margin_left = 0
	idle_style.content_margin_right = 0
	var hover_style: StyleBoxFlat = idle_style.duplicate() as StyleBoxFlat
	hover_style.bg_color = BetterDotBlocksPaletteTheme.resolve_canvas_surface_color(_is_dark_theme)
	for zoom_button: Button in _layout.zoom_buttons:
		zoom_button.add_theme_stylebox_override("normal", idle_style)
		zoom_button.add_theme_stylebox_override("hover", hover_style)
		zoom_button.add_theme_stylebox_override("pressed", hover_style)
		zoom_button.add_theme_color_override("font_color", text_color)
		zoom_button.add_theme_color_override("font_hover_color", text_color)
		zoom_button.add_theme_color_override("font_pressed_color", text_color)


func _handle_zoom_out_pressed() -> void:
	zoom_step_requested.emit(-1)


func _handle_zoom_in_pressed() -> void:
	zoom_step_requested.emit(1)


func _handle_zoom_reset_pressed() -> void:
	zoom_reset_requested.emit()


func _update_target_status_strip(selected_container_node_id: int) -> void:
	_is_nested_target_active = (
		selected_container_node_id != BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID
	)
	if _layout.status_button == null:
		return
	var status_button: Button = _layout.status_button
	status_button.text = (
		NESTED_TARGET_TEXT
		if _is_nested_target_active
		else TOP_LEVEL_TARGET_TEXT
	)
	status_button.mouse_default_cursor_shape = (
		Control.CURSOR_POINTING_HAND
		if _is_nested_target_active
		else Control.CURSOR_ARROW
	)
	_apply_status_strip_styles(status_button, _is_nested_target_active)


func _apply_status_strip_styles(status_button: Button, is_nested_active: bool) -> void:
	var strip_style: StyleBoxFlat = _build_status_strip_stylebox(is_nested_active)
	status_button.add_theme_stylebox_override("normal", strip_style)
	status_button.add_theme_stylebox_override("hover", strip_style)
	status_button.add_theme_stylebox_override("pressed", strip_style)

	var text_color: Color = (
		BetterDotBlocksPaletteTheme.ACTIVE_CONTAINER_HIGHLIGHT_COLOR
		if is_nested_active
		else BetterDotBlocksPaletteTheme.resolve_unselected_category_text_color(_is_dark_theme)
	)
	status_button.add_theme_color_override("font_color", text_color)
	status_button.add_theme_color_override("font_hover_color", text_color)
	status_button.add_theme_color_override("font_pressed_color", text_color)


func _build_status_strip_stylebox(is_nested_active: bool) -> StyleBoxFlat:
	var strip_style: StyleBoxFlat = StyleBoxFlat.new()
	var horizontal_padding_pixels: int = _scale_toolbar_pixels(STATUS_BAR_HORIZONTAL_PADDING_PIXELS)
	strip_style.content_margin_left = horizontal_padding_pixels
	strip_style.content_margin_right = horizontal_padding_pixels
	strip_style.border_width_bottom = STATUS_BAR_BORDER_WIDTH_PIXELS
	strip_style.border_color = BetterDotBlocksPaletteTheme.resolve_panel_border_color(_is_dark_theme)
	if is_nested_active:
		var highlight_color: Color = BetterDotBlocksPaletteTheme.ACTIVE_CONTAINER_HIGHLIGHT_COLOR
		strip_style.bg_color = BetterDotBlocksPaletteTheme.resolve_canvas_surface_color(_is_dark_theme).lerp(
			highlight_color,
			STATUS_BAR_ACTIVE_TINT_ALPHA_FRACTION
		)
		strip_style.border_width_left = STATUS_BAR_ACTIVE_LEFT_BAR_PIXELS
		strip_style.border_color = highlight_color
		return strip_style
	strip_style.bg_color = BetterDotBlocksPaletteTheme.resolve_palette_hover_color(_is_dark_theme)
	return strip_style


func _create_root_block_widget(
	block_node: BetterDotBlocksNode,
	selected_container_node_id: int
) -> BetterDotBlocksBlockWidget:
	var block_widget: BetterDotBlocksBlockWidget = BetterDotBlocksBlockWidget.new()
	block_widget.configure_for_canvas_node(
		block_node,
		selected_container_node_id,
		_is_dark_theme,
		_scale_fraction
	)
	block_widget.socket_edited.connect(_handle_widget_socket_edited)
	block_widget.container_target_toggled.connect(_handle_widget_target_toggled)
	block_widget.move_requested.connect(_handle_widget_move_requested)
	block_widget.delete_requested.connect(_handle_widget_delete_requested)
	block_widget.template_dropped_into_container.connect(_handle_container_template_dropped)
	block_widget.resized.connect(_schedule_gutter_refresh)
	return block_widget


func _create_blank_line_spacer() -> Control:
	var blank_spacer: Control = Control.new()
	blank_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blank_spacer.custom_minimum_size = Vector2(0.0, BLANK_LINE_SPACER_HEIGHT_PIXELS)
	return blank_spacer


func _schedule_gutter_refresh() -> void:
	_refresh_gutter_markers()
	if is_inside_tree():
		call_deferred("_refresh_gutter_markers")


func _refresh_gutter_markers() -> void:
	if _layout.gutter == null:
		return
	var collected_markers: Array[BetterDotBlocksBlockWidget.LineNumberMarker] = []
	for root_widget: BetterDotBlocksBlockWidget in _layout.root_widgets:
		if not is_instance_valid(root_widget):
			continue
		root_widget.collect_line_markers(collected_markers)
	var gutter: LineNumberGutter = _layout.gutter
	gutter.set_line_markers(collected_markers)


func _handle_status_strip_pressed() -> void:
	if _is_nested_target_active:
		target_reset_requested.emit()


func _handle_root_template_dropped(template_id: String) -> void:
	template_dropped.emit(
		template_id,
		BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID
	)


func _handle_container_template_dropped(template_id: String, container_node_id: int) -> void:
	template_dropped.emit(template_id, container_node_id)


func _handle_widget_socket_edited(node_id: int, socket_index: int, updated_text: String) -> void:
	socket_value_changed.emit(node_id, socket_index, updated_text)


func _handle_widget_target_toggled(node_id: int) -> void:
	container_target_toggled.emit(node_id)


func _handle_widget_move_requested(node_id: int, direction_offset: int) -> void:
	block_move_requested.emit(node_id, direction_offset)


func _handle_widget_delete_requested(node_id: int) -> void:
	block_delete_requested.emit(node_id)


func _clear_block_stack() -> void:
	_layout.root_widgets.clear()
	if _layout.block_stack == null:
		return
	var block_stack: VBoxContainer = _layout.block_stack
	for existing_child: Node in block_stack.get_children():
		block_stack.remove_child(existing_child)
		existing_child.queue_free()
