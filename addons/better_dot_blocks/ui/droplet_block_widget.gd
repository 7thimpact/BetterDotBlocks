@tool
class_name BetterDotBlocksBlockWidget
extends VBoxContainer
## Procedural Droplet block widget supporting palette preview mode and interactive canvas mode.

signal palette_template_clicked(template_id: String)
signal socket_edited(node_id: int, socket_index: int, new_text: String)
signal container_target_toggled(node_id: int)
signal move_requested(node_id: int, direction_offset: int)
signal delete_requested(node_id: int)
signal template_dropped_into_container(template_id: String, container_node_id: int)

const DRAG_KIND_KEY: String = "drag_kind"
const DRAG_KIND_PALETTE_TEMPLATE: String = "palette_template"
const DRAG_TEMPLATE_ID_KEY: String = "template_id"

const MINIMUM_POLYGON_VERTEX_COUNT: int = 3
const INDENT_BODY_EXTRA_OFFSET_PIXELS: int = 4
const BLANK_LINE_SPACER_HEIGHT_PIXELS: float = 12.0
const HALF_EXTENT_FRACTION: float = 0.5
const DRAG_PREVIEW_OPACITY_FRACTION: float = 0.85

const ACTION_BUTTON_HORIZONTAL_PADDING_PIXELS: int = 5
const ACTION_BUTTON_VERTICAL_PADDING_PIXELS: int = 1
const ACTION_BUTTON_CORNER_RADIUS_PIXELS: int = 3
const ACTION_BUTTON_BACKGROUND_ALPHA_FRACTION: float = 0.14
const ACTION_BUTTON_HOVER_ALPHA_FRACTION: float = 0.26
const ACTION_BUTTON_HIGHLIGHT_LIGHTEN_FRACTION: float = 0.12

const MOVE_UP_DIRECTION_OFFSET: int = -1
const MOVE_DOWN_DIRECTION_OFFSET: int = 1

const TARGET_UNSELECTED_LABEL: String = "+ Inside"
const TARGET_SELECTED_LABEL: String = "✓ Target"
const MOVE_UP_LABEL: String = "↑"
const MOVE_DOWN_LABEL: String = "↓"
const DELETE_LABEL: String = "×"


class LineNumberMarker extends RefCounted:
	var line_number: int = 1
	var vertical_center_global_pixels: float = 0.0

	func _init(
		initial_line_number: int = 1,
		initial_vertical_center_global_pixels: float = 0.0
	) -> void:
		line_number = initial_line_number
		vertical_center_global_pixels = initial_vertical_center_global_pixels


class WidgetModelState extends RefCounted:
	var is_palette_preview: bool = false
	var has_pending_press: bool = false
	var node_id: int = 0
	var template_id: String = ""
	var category_id: String = ""
	var shape_kind: int = BetterDotBlocksTemplate.ShapeKind.STATEMENT
	var has_indent_body: bool = false
	var is_selected_container: bool = false
	## Nullable because canvas blocks have no palette template and preview blocks have no live node.
	var preview_template: BetterDotBlocksTemplate = null
	var bound_node: BetterDotBlocksNode = null


class WidgetLayoutControls extends RefCounted:
	var header_margin: MarginContainer = null
	var header_row: HBoxContainer = null
	var body_margin: MarginContainer = null
	var child_stack: VBoxContainer = null
	var tongue_spacer: Control = null
	var child_widgets: Array[BetterDotBlocksBlockWidget] = []


var _model: WidgetModelState = WidgetModelState.new()
var _layout: WidgetLayoutControls = WidgetLayoutControls.new()
var _monospace_font: SystemFont = create_monospace_font()


func _init() -> void:
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_theme_constant_override("separation", 0)
	resized.connect(queue_redraw)


func configure_for_palette_template(template: BetterDotBlocksTemplate) -> void:
	if template == null:
		return
	_clear_widget_children()
	_bind_palette_template_model(template)
	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var template_format: BetterDotBlocksTemplate.TemplateFormat = template.format
	var preview_sockets: Array[BetterDotBlocksSocketData] = _build_preview_sockets(template_format)
	_build_header_section(template_format.label_segments, preview_sockets)
	if _model.has_indent_body:
		var empty_children: Array[BetterDotBlocksNode] = []
		_build_compound_section(
			empty_children,
			BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID
		)
	queue_redraw()


func configure_for_canvas_node(
	block_node: BetterDotBlocksNode,
	selected_container_node_id: int
) -> void:
	if block_node == null:
		return
	_clear_widget_children()
	_bind_canvas_node_model(block_node, selected_container_node_id)
	mouse_filter = (
		Control.MOUSE_FILTER_PASS
		if _model.has_indent_body
		else Control.MOUSE_FILTER_IGNORE
	)
	mouse_default_cursor_shape = Control.CURSOR_ARROW

	var node_content: BetterDotBlocksNode.BlockNodeContent = block_node.content
	var node_structure: BetterDotBlocksNode.BlockNodeStructure = block_node.structure
	_build_header_section(node_content.label_segments, node_content.sockets)
	_append_canvas_action_buttons()
	if _model.has_indent_body:
		_build_compound_section(node_structure.child_blocks, selected_container_node_id)
	queue_redraw()


func _bind_palette_template_model(template: BetterDotBlocksTemplate) -> void:
	var template_identity: BetterDotBlocksTemplate.TemplateIdentity = template.identity
	var template_structure: BetterDotBlocksTemplate.TemplateStructure = template.structure
	_model.is_palette_preview = true
	_model.has_pending_press = false
	_model.preview_template = template
	_model.bound_node = null
	_model.node_id = 0
	_model.template_id = template_identity.template_id
	_model.category_id = template_identity.category_id
	_model.shape_kind = template_identity.shape_kind
	_model.has_indent_body = template_structure.has_indent_body
	_model.is_selected_container = false


func _bind_canvas_node_model(
	block_node: BetterDotBlocksNode,
	selected_container_node_id: int
) -> void:
	var node_identity: BetterDotBlocksNode.BlockNodeIdentity = block_node.identity
	var node_content: BetterDotBlocksNode.BlockNodeContent = block_node.content
	var node_structure: BetterDotBlocksNode.BlockNodeStructure = block_node.structure
	_model.is_palette_preview = false
	_model.has_pending_press = false
	_model.preview_template = null
	_model.bound_node = block_node
	_model.node_id = node_identity.node_id
	_model.template_id = node_identity.template_id
	_model.category_id = node_identity.category_id
	_model.shape_kind = node_content.shape_kind
	_model.has_indent_body = node_structure.has_indent_body
	_model.is_selected_container = (
		node_structure.has_indent_body and node_identity.node_id == selected_container_node_id
	)


func get_header_vertical_center_global() -> float:
	if _layout.header_margin == null:
		return global_position.y + (size.y * HALF_EXTENT_FRACTION)
	var header_position: Vector2 = _layout.header_margin.global_position
	var header_size: Vector2 = _layout.header_margin.size
	return header_position.y + (header_size.y * HALF_EXTENT_FRACTION)


func collect_line_markers(markers: Array[LineNumberMarker]) -> void:
	if _model.bound_node == null:
		return
	var node_structure: BetterDotBlocksNode.BlockNodeStructure = _model.bound_node.structure
	if node_structure.is_blank_line:
		return
	var marker: LineNumberMarker = LineNumberMarker.new(
		node_structure.line_number,
		get_header_vertical_center_global()
	)
	markers.append(marker)
	for child_widget: BetterDotBlocksBlockWidget in _layout.child_widgets:
		child_widget.collect_line_markers(markers)


static func is_palette_template_drag_data(drag_data: Variant) -> bool:
	if typeof(drag_data) != TYPE_DICTIONARY:
		return false
	var drag_payload: Dictionary = drag_data as Dictionary
	if str(drag_payload.get(DRAG_KIND_KEY, "")) != DRAG_KIND_PALETTE_TEMPLATE:
		return false
	var dragged_template_id: String = str(drag_payload.get(DRAG_TEMPLATE_ID_KEY, ""))
	return not dragged_template_id.is_empty()


static func extract_dragged_template_id(drag_data: Variant) -> String:
	if not is_palette_template_drag_data(drag_data):
		return ""
	var drag_payload: Dictionary = drag_data as Dictionary
	return str(drag_payload.get(DRAG_TEMPLATE_ID_KEY, ""))


func _draw() -> void:
	var polygon_points: PackedVector2Array = _compute_block_polygon()
	if polygon_points.size() < MINIMUM_POLYGON_VERTEX_COUNT:
		return
	var fill_color: Color = BetterDotBlocksPaletteTheme.resolve_category_color(_model.category_id)
	var outline_color: Color = _resolve_outline_color(fill_color)
	var outline_width_pixels: float = _resolve_outline_width_pixels()
	var closed_outline: PackedVector2Array = BetterDotBlocksPolygonGeometry.build_closed_outline(
		polygon_points
	)
	draw_colored_polygon(polygon_points, fill_color)
	draw_polyline(closed_outline, outline_color, outline_width_pixels, true)


func _gui_input(input_event: InputEvent) -> void:
	if not _model.is_palette_preview:
		return
	if not (input_event is InputEventMouseButton):
		return
	var mouse_button_event: InputEventMouseButton = input_event as InputEventMouseButton
	if mouse_button_event.button_index != MOUSE_BUTTON_LEFT:
		return
	if mouse_button_event.pressed:
		_model.has_pending_press = true
		return
	if not _model.has_pending_press:
		return
	_model.has_pending_press = false
	if Rect2(Vector2.ZERO, size).has_point(mouse_button_event.position):
		palette_template_clicked.emit(_model.template_id)


func _get_drag_data(_at_position: Vector2) -> Variant:
	if not _model.is_palette_preview:
		return null
	if _model.template_id.is_empty():
		return null
	_model.has_pending_press = false
	if is_inside_tree() and _model.preview_template != null:
		set_drag_preview(_create_drag_preview(_model.preview_template))
	return {
		DRAG_KIND_KEY: DRAG_KIND_PALETTE_TEMPLATE,
		DRAG_TEMPLATE_ID_KEY: _model.template_id,
	}


func _can_drop_data(_at_position: Vector2, drag_data: Variant) -> bool:
	if _model.is_palette_preview:
		return false
	if not _model.has_indent_body:
		return false
	return is_palette_template_drag_data(drag_data)


func _drop_data(at_position: Vector2, drag_data: Variant) -> void:
	if not _can_drop_data(at_position, drag_data):
		return
	var dropped_template_id: String = extract_dragged_template_id(drag_data)
	template_dropped_into_container.emit(dropped_template_id, _model.node_id)


func _compute_block_polygon() -> PackedVector2Array:
	if _model.shape_kind == BetterDotBlocksTemplate.ShapeKind.VALUE_EXPRESSION:
		return BetterDotBlocksPolygonGeometry.build_value_polygon(size.x, size.y)
	if _model.has_indent_body:
		return _compute_compound_polygon()
	return BetterDotBlocksPolygonGeometry.build_statement_polygon(size.x, size.y)


func _compute_compound_polygon() -> PackedVector2Array:
	if _layout.header_margin == null or _layout.body_margin == null or _layout.tongue_spacer == null:
		return BetterDotBlocksPolygonGeometry.build_statement_polygon(size.x, size.y)
	var header_size: Vector2 = _layout.header_margin.size
	var body_size: Vector2 = _layout.body_margin.size
	var tongue_size: Vector2 = _layout.tongue_spacer.size
	return BetterDotBlocksPolygonGeometry.build_compound_polygon(
		header_size.x,
		header_size.y,
		body_size.y,
		tongue_size.x
	)


func _resolve_outline_color(fill_color: Color) -> Color:
	if _model.has_indent_body and _model.is_selected_container:
		return BetterDotBlocksPaletteTheme.ACTIVE_CONTAINER_HIGHLIGHT_COLOR
	return BetterDotBlocksPaletteTheme.resolve_border_color(fill_color)


func _resolve_outline_width_pixels() -> float:
	if _model.has_indent_body and _model.is_selected_container:
		return BetterDotBlocksPaletteTheme.SELECTED_OUTLINE_WIDTH_PIXELS
	return BetterDotBlocksPaletteTheme.BLOCK_OUTLINE_WIDTH_PIXELS


func _build_header_section(
	label_segments: Array[String],
	sockets: Array[BetterDotBlocksSocketData]
) -> void:
	var header_margin: MarginContainer = MarginContainer.new()
	header_margin.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	header_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_header_padding(header_margin)
	header_margin.resized.connect(queue_redraw)
	add_child(header_margin)
	_layout.header_margin = header_margin

	var header_row: HBoxContainer = HBoxContainer.new()
	header_row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.alignment = BoxContainer.ALIGNMENT_CENTER
	header_row.add_theme_constant_override(
		"separation",
		BetterDotBlocksPaletteTheme.BLOCK_ELEMENT_GAP_PIXELS
	)
	header_margin.add_child(header_row)
	_layout.header_row = header_row

	_populate_interleaved_segments_and_sockets(header_row, label_segments, sockets)


func _apply_header_padding(header_margin: MarginContainer) -> void:
	var horizontal_padding_pixels: int = BetterDotBlocksPaletteTheme.BLOCK_HORIZONTAL_PADDING_PIXELS
	var vertical_padding_pixels: int = BetterDotBlocksPaletteTheme.BLOCK_VERTICAL_PADDING_PIXELS
	header_margin.add_theme_constant_override("margin_left", horizontal_padding_pixels)
	header_margin.add_theme_constant_override("margin_right", horizontal_padding_pixels)
	header_margin.add_theme_constant_override("margin_top", vertical_padding_pixels)
	header_margin.add_theme_constant_override("margin_bottom", vertical_padding_pixels)


func _populate_interleaved_segments_and_sockets(
	header_row: HBoxContainer,
	label_segments: Array[String],
	sockets: Array[BetterDotBlocksSocketData]
) -> void:
	var step_count: int = maxi(label_segments.size(), sockets.size())
	for step_index: int in range(step_count):
		_append_segment_if_present(header_row, label_segments, step_index)
		_append_socket_if_present(header_row, sockets, step_index)


func _append_segment_if_present(
	header_row: HBoxContainer,
	label_segments: Array[String],
	step_index: int
) -> void:
	if step_index >= label_segments.size():
		return
	var segment_text: String = label_segments[step_index]
	if segment_text.is_empty():
		return
	header_row.add_child(_create_code_label(segment_text))


func _append_socket_if_present(
	header_row: HBoxContainer,
	sockets: Array[BetterDotBlocksSocketData],
	step_index: int
) -> void:
	if step_index >= sockets.size():
		return
	var socket_data: BetterDotBlocksSocketData = sockets[step_index]
	header_row.add_child(_create_socket_line_edit(socket_data, step_index))


func _create_code_label(segment_text: String) -> Label:
	var segment_label: Label = Label.new()
	segment_label.text = segment_text
	segment_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	segment_label.add_theme_font_override("font", _monospace_font)
	segment_label.add_theme_font_size_override(
		"font_size",
		BetterDotBlocksPaletteTheme.CODE_FONT_SIZE_PIXELS
	)
	segment_label.add_theme_color_override(
		"font_color",
		BetterDotBlocksPaletteTheme.BLOCK_TEXT_COLOR
	)
	return segment_label


func _create_socket_line_edit(
	socket_data: BetterDotBlocksSocketData,
	socket_index: int
) -> LineEdit:
	var socket_input: LineEdit = LineEdit.new()
	socket_input.text = socket_data.current_text
	socket_input.placeholder_text = socket_data.placeholder_text
	socket_input.expand_to_text_length = true
	socket_input.custom_minimum_size = Vector2(
		float(BetterDotBlocksPaletteTheme.SOCKET_MINIMUM_WIDTH_PIXELS),
		0.0
	)
	_apply_socket_typography_and_styles(socket_input)
	if _model.is_palette_preview:
		_configure_preview_socket_interaction(socket_input)
		return socket_input
	var captured_index: int = socket_index
	socket_input.text_changed.connect(
		func(updated_text: String) -> void:
			_handle_socket_text_changed(captured_index, updated_text)
	)
	return socket_input


func _apply_socket_typography_and_styles(socket_input: LineEdit) -> void:
	socket_input.add_theme_font_override("font", _monospace_font)
	socket_input.add_theme_font_size_override(
		"font_size",
		BetterDotBlocksPaletteTheme.CODE_FONT_SIZE_PIXELS
	)
	socket_input.add_theme_color_override("font_color", BetterDotBlocksPaletteTheme.SOCKET_TEXT_COLOR)
	socket_input.add_theme_color_override(
		"font_uneditable_color",
		BetterDotBlocksPaletteTheme.SOCKET_TEXT_COLOR
	)
	socket_input.add_theme_color_override(
		"font_placeholder_color",
		BetterDotBlocksPaletteTheme.SOCKET_PLACEHOLDER_COLOR
	)
	socket_input.add_theme_color_override("caret_color", BetterDotBlocksPaletteTheme.SOCKET_TEXT_COLOR)

	var normal_style: StyleBoxFlat = _build_socket_stylebox(
		BetterDotBlocksPaletteTheme.SOCKET_BORDER_COLOR
	)
	var focus_style: StyleBoxFlat = _build_socket_stylebox(
		BetterDotBlocksPaletteTheme.ACTIVE_CONTAINER_HIGHLIGHT_COLOR
	)
	socket_input.add_theme_stylebox_override("normal", normal_style)
	socket_input.add_theme_stylebox_override("read_only", normal_style)
	socket_input.add_theme_stylebox_override("focus", focus_style)


func _build_socket_stylebox(border_color: Color) -> StyleBoxFlat:
	var socket_style: StyleBoxFlat = StyleBoxFlat.new()
	socket_style.bg_color = BetterDotBlocksPaletteTheme.SOCKET_BACKGROUND_COLOR
	socket_style.border_color = border_color
	socket_style.set_border_width_all(BetterDotBlocksPaletteTheme.SOCKET_BORDER_WIDTH_PIXELS)
	socket_style.set_corner_radius_all(BetterDotBlocksPaletteTheme.SOCKET_CORNER_RADIUS_PIXELS)
	socket_style.content_margin_left = BetterDotBlocksPaletteTheme.SOCKET_HORIZONTAL_PADDING_PIXELS
	socket_style.content_margin_right = BetterDotBlocksPaletteTheme.SOCKET_HORIZONTAL_PADDING_PIXELS
	socket_style.content_margin_top = BetterDotBlocksPaletteTheme.SOCKET_VERTICAL_PADDING_PIXELS
	socket_style.content_margin_bottom = BetterDotBlocksPaletteTheme.SOCKET_VERTICAL_PADDING_PIXELS
	return socket_style


func _configure_preview_socket_interaction(socket_input: LineEdit) -> void:
	socket_input.editable = false
	socket_input.selecting_enabled = false
	socket_input.context_menu_enabled = false
	socket_input.focus_mode = Control.FOCUS_NONE
	socket_input.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _append_canvas_action_buttons() -> void:
	if _layout.header_row == null:
		return
	var header_row: HBoxContainer = _layout.header_row
	if _model.has_indent_body:
		var target_label: String = (
			TARGET_SELECTED_LABEL
			if _model.is_selected_container
			else TARGET_UNSELECTED_LABEL
		)
		var target_button: Button = _create_action_button(target_label, _model.is_selected_container)
		target_button.pressed.connect(func() -> void: container_target_toggled.emit(_model.node_id))
		header_row.add_child(target_button)

	var move_up_button: Button = _create_action_button(MOVE_UP_LABEL, false)
	move_up_button.pressed.connect(
		func() -> void: move_requested.emit(_model.node_id, MOVE_UP_DIRECTION_OFFSET)
	)
	header_row.add_child(move_up_button)

	var move_down_button: Button = _create_action_button(MOVE_DOWN_LABEL, false)
	move_down_button.pressed.connect(
		func() -> void: move_requested.emit(_model.node_id, MOVE_DOWN_DIRECTION_OFFSET)
	)
	header_row.add_child(move_down_button)

	var delete_button: Button = _create_action_button(DELETE_LABEL, false)
	delete_button.pressed.connect(func() -> void: delete_requested.emit(_model.node_id))
	header_row.add_child(delete_button)


func _create_action_button(button_label: String, is_highlighted: bool) -> Button:
	var action_button: Button = Button.new()
	action_button.text = button_label
	action_button.focus_mode = Control.FOCUS_NONE
	action_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	action_button.add_theme_font_size_override(
		"font_size",
		BetterDotBlocksPaletteTheme.ACTION_BUTTON_FONT_SIZE_PIXELS
	)
	_apply_action_button_styles(action_button, is_highlighted)
	return action_button


func _apply_action_button_styles(action_button: Button, is_highlighted: bool) -> void:
	var normal_style: StyleBoxFlat = _build_action_button_stylebox(is_highlighted, false)
	var hover_style: StyleBoxFlat = _build_action_button_stylebox(is_highlighted, true)
	action_button.add_theme_stylebox_override("normal", normal_style)
	action_button.add_theme_stylebox_override("hover", hover_style)
	action_button.add_theme_stylebox_override("pressed", hover_style)

	var text_color: Color = (
		BetterDotBlocksPaletteTheme.PALETTE_SELECTED_TEXT_COLOR
		if is_highlighted
		else BetterDotBlocksPaletteTheme.BLOCK_TEXT_COLOR
	)
	action_button.add_theme_color_override("font_color", text_color)
	action_button.add_theme_color_override("font_hover_color", text_color)
	action_button.add_theme_color_override("font_pressed_color", text_color)


func _build_action_button_stylebox(is_highlighted: bool, is_hovered: bool) -> StyleBoxFlat:
	var button_style: StyleBoxFlat = StyleBoxFlat.new()
	button_style.set_corner_radius_all(ACTION_BUTTON_CORNER_RADIUS_PIXELS)
	button_style.content_margin_left = ACTION_BUTTON_HORIZONTAL_PADDING_PIXELS
	button_style.content_margin_right = ACTION_BUTTON_HORIZONTAL_PADDING_PIXELS
	button_style.content_margin_top = ACTION_BUTTON_VERTICAL_PADDING_PIXELS
	button_style.content_margin_bottom = ACTION_BUTTON_VERTICAL_PADDING_PIXELS
	if is_highlighted:
		var highlight_base: Color = BetterDotBlocksPaletteTheme.ACTIVE_CONTAINER_HIGHLIGHT_COLOR
		button_style.bg_color = (
			highlight_base.lightened(ACTION_BUTTON_HIGHLIGHT_LIGHTEN_FRACTION)
			if is_hovered
			else highlight_base
		)
		return button_style
	var alpha_fraction: float = (
		ACTION_BUTTON_HOVER_ALPHA_FRACTION
		if is_hovered
		else ACTION_BUTTON_BACKGROUND_ALPHA_FRACTION
	)
	button_style.bg_color = Color(0.0, 0.0, 0.0, alpha_fraction)
	return button_style


func _build_compound_section(
	child_blocks: Array[BetterDotBlocksNode],
	selected_container_node_id: int
) -> void:
	var body_margin: MarginContainer = _create_compound_body_margin()
	add_child(body_margin)
	_layout.body_margin = body_margin

	var child_stack: VBoxContainer = _create_compound_child_stack()
	body_margin.add_child(child_stack)
	_layout.child_stack = child_stack

	_populate_compound_children(child_stack, child_blocks, selected_container_node_id)
	_append_tongue_spacer()


func _create_compound_body_margin() -> MarginContainer:
	var body_margin: MarginContainer = MarginContainer.new()
	body_margin.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	body_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var indent_left_pixels: int = (
		int(BetterDotBlocksPaletteTheme.INDENT_SPINE_WIDTH_PIXELS) + INDENT_BODY_EXTRA_OFFSET_PIXELS
	)
	body_margin.add_theme_constant_override("margin_left", indent_left_pixels)
	body_margin.add_theme_constant_override(
		"margin_top",
		BetterDotBlocksPaletteTheme.BLOCK_STACK_SPACING_PIXELS
	)
	body_margin.add_theme_constant_override(
		"margin_bottom",
		BetterDotBlocksPaletteTheme.BLOCK_STACK_SPACING_PIXELS
	)
	body_margin.resized.connect(queue_redraw)
	return body_margin


func _create_compound_child_stack() -> VBoxContainer:
	var child_stack: VBoxContainer = VBoxContainer.new()
	child_stack.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	child_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	child_stack.custom_minimum_size = Vector2(
		0.0,
		BetterDotBlocksPaletteTheme.INDENT_MINIMUM_BODY_HEIGHT_PIXELS
	)
	child_stack.add_theme_constant_override(
		"separation",
		BetterDotBlocksPaletteTheme.BLOCK_STACK_SPACING_PIXELS
	)
	return child_stack


func _populate_compound_children(
	child_stack: VBoxContainer,
	child_blocks: Array[BetterDotBlocksNode],
	selected_container_node_id: int
) -> void:
	for child_node: BetterDotBlocksNode in child_blocks:
		if child_node.structure.is_blank_line:
			child_stack.add_child(_create_blank_line_spacer())
			continue
		var child_widget: BetterDotBlocksBlockWidget = _create_nested_child_widget(
			child_node,
			selected_container_node_id
		)
		_layout.child_widgets.append(child_widget)
		child_stack.add_child(child_widget)


func _create_nested_child_widget(
	child_node: BetterDotBlocksNode,
	selected_container_node_id: int
) -> BetterDotBlocksBlockWidget:
	var child_widget: BetterDotBlocksBlockWidget = BetterDotBlocksBlockWidget.new()
	child_widget.configure_for_canvas_node(child_node, selected_container_node_id)
	child_widget.socket_edited.connect(_forward_child_socket_edited)
	child_widget.container_target_toggled.connect(
		func(target_id: int) -> void: container_target_toggled.emit(target_id)
	)
	child_widget.move_requested.connect(_forward_child_move_requested)
	child_widget.delete_requested.connect(
		func(target_id: int) -> void: delete_requested.emit(target_id)
	)
	child_widget.template_dropped_into_container.connect(_forward_child_template_dropped)
	child_widget.resized.connect(queue_redraw)
	return child_widget


func _append_tongue_spacer() -> void:
	var tongue_spacer: Control = Control.new()
	tongue_spacer.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tongue_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tongue_spacer.custom_minimum_size = Vector2(
		BetterDotBlocksPaletteTheme.INDENT_MINIMUM_TONGUE_WIDTH_PIXELS,
		BetterDotBlocksPaletteTheme.INDENT_TONGUE_HEIGHT_PIXELS
	)
	add_child(tongue_spacer)
	_layout.tongue_spacer = tongue_spacer


func _create_blank_line_spacer() -> Control:
	var blank_spacer: Control = Control.new()
	blank_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blank_spacer.custom_minimum_size = Vector2(0.0, BLANK_LINE_SPACER_HEIGHT_PIXELS)
	return blank_spacer


func _build_preview_sockets(
	template_format: BetterDotBlocksTemplate.TemplateFormat
) -> Array[BetterDotBlocksSocketData]:
	var preview_sockets: Array[BetterDotBlocksSocketData] = []
	var socket_count: int = template_format.default_socket_values.size()
	for socket_index: int in range(socket_count):
		var default_value: String = template_format.default_socket_values[socket_index]
		var placeholder_value: String = default_value
		if socket_index < template_format.socket_placeholders.size():
			placeholder_value = template_format.socket_placeholders[socket_index]
		var socket_identifier: String = "preview_socket_" + str(socket_index)
		preview_sockets.append(
			BetterDotBlocksSocketData.new(socket_identifier, placeholder_value, default_value)
		)
	return preview_sockets


func _create_drag_preview(template: BetterDotBlocksTemplate) -> Control:
	var preview_widget: BetterDotBlocksBlockWidget = BetterDotBlocksBlockWidget.new()
	preview_widget.configure_for_palette_template(template)
	preview_widget.modulate = Color(1.0, 1.0, 1.0, DRAG_PREVIEW_OPACITY_FRACTION)
	return preview_widget


func _handle_socket_text_changed(socket_index: int, updated_text: String) -> void:
	queue_redraw()
	socket_edited.emit(_model.node_id, socket_index, updated_text)


func _forward_child_socket_edited(node_id: int, socket_index: int, updated_text: String) -> void:
	socket_edited.emit(node_id, socket_index, updated_text)


func _forward_child_move_requested(node_id: int, direction_offset: int) -> void:
	move_requested.emit(node_id, direction_offset)


func _forward_child_template_dropped(template_id: String, container_node_id: int) -> void:
	template_dropped_into_container.emit(template_id, container_node_id)


func _clear_widget_children() -> void:
	_layout.header_margin = null
	_layout.header_row = null
	_layout.body_margin = null
	_layout.child_stack = null
	_layout.tongue_spacer = null
	_layout.child_widgets.clear()
	for existing_child: Node in get_children():
		remove_child(existing_child)
		existing_child.queue_free()


static func create_monospace_font() -> SystemFont:
	var created_font: SystemFont = SystemFont.new()
	created_font.font_names = PackedStringArray([
		"JetBrains Mono",
		"Fira Code",
		"DejaVu Sans Mono",
		"Liberation Mono",
		"Consolas",
		"Menlo",
		"monospace",
	])
	return created_font
