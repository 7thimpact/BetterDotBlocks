@tool
class_name BetterDotBlocksBlockWidget
extends VBoxContainer
## Compact procedural Droplet block widget supporting palette previews, drag-and-drop, and socket drops.

signal palette_template_clicked(template_id: String)
signal palette_template_context_requested(template_id: String)
signal socket_edited(node_id: int, socket_index: int, updated_text: String)
signal item_dropped_into_socket(drag_payload: Dictionary, target_node_id: int, socket_index: int)
signal block_selected(node_id: int)
signal duplicate_requested(node_id: int)
signal delete_requested(node_id: int)
## action_id is CONTEXT_ACTION_COPY_ID or CONTEXT_ACTION_PASTE_ID.
signal clipboard_action_requested(node_id: int, action_id: int)
signal variable_typing_requested(node_id: int, typing: String)
signal container_target_toggled(node_id: int)
signal block_selection_toggled(node_id: int)

const DRAG_KIND_KEY: String = "drag_kind"
const DRAG_KIND_PALETTE_TEMPLATE: String = "palette_template"
const DRAG_KIND_CANVAS_BLOCK: String = "canvas_block"
const DRAG_TEMPLATE_ID_KEY: String = "template_id"
const DRAG_NODE_ID_KEY: String = "node_id"
## Every block travelling with the drag, in document order; the grabbed block is one of them.
const DRAG_GROUP_NODE_IDS_KEY: String = "group_node_ids"
## Long stacks are cut short in the drag preview so it never covers the whole canvas.
const MAXIMUM_DRAG_PREVIEW_BLOCK_COUNT: int = 12
## True when the dragged block's code is a valid expression and may therefore fill a socket.
const DRAG_IS_VALUE_BLOCK_KEY: String = "is_value_block"
const DRAG_HAS_INDENT_BODY_KEY: String = "has_indent_body"
const DRAG_GRAB_OFFSET_KEY: String = "grab_offset_pixels"

const COMMENT_TEMPLATE_ID: String = "comment_line"
const COMMENT_CATEGORY_ID: String = "comment"

const MINIMUM_POLYGON_VERTEX_COUNT: int = 3
const INDENT_BODY_EXTRA_OFFSET_PIXELS: int = 4
const HALF_EXTENT_FRACTION: float = 0.5
const DRAG_PREVIEW_OPACITY_FRACTION: float = 0.85

const COMMENT_SOCKET_NORMAL_ALPHA_FRACTION: float = 0.22
const COMMENT_SOCKET_DARK_ALPHA_FRACTION: float = 0.16
const COMMENT_SOCKET_FOCUS_ALPHA_FRACTION: float = 0.44
const SOCKET_DROP_BORDER_WIDTH_PIXELS: int = 2
## Rounded and pointed value ends need room so the first and last characters stay inside them.
const VALUE_END_EXTRA_PADDING_PIXELS: int = 3

const POP_START_SCALE_FRACTION: float = 0.94
const POP_START_ALPHA_FRACTION: float = 0.35
const POP_DURATION_SECONDS: float = 0.14

const CONTEXT_ACTION_DUPLICATE_ID: int = 0
const CONTEXT_ACTION_DELETE_ID: int = 1
const CONTEXT_ACTION_COPY_ID: int = 2
const CONTEXT_ACTION_PASTE_ID: int = 3
const CONTEXT_LABEL_COPY: String = "Copy as GDScript"
const CONTEXT_LABEL_PASTE: String = "Paste Below"
const CONTEXT_LABEL_DUPLICATE: String = "Duplicate Block"
const CONTEXT_LABEL_DELETE: String = "Delete Block"
const CONTEXT_LABEL_TYPE_MENU: String = "Variable Type"
const TYPE_MENU_LABEL_UNTYPED: String = "Untyped  (=)"
const TYPE_MENU_LABEL_INFERRED: String = "Inferred  (:=)"
const TYPE_MENU_NODE_NAME: String = "VariableTypeMenu"


class LineNumberMarker extends RefCounted:
	var line_number: int = 1
	var vertical_center_global_pixels: float = 0.0

	func _init(
		initial_line_number: int = 1,
		initial_vertical_center_global_pixels: float = 0.0
	) -> void:
		line_number = initial_line_number
		vertical_center_global_pixels = initial_vertical_center_global_pixels


class DropletSocketInput extends LineEdit:
	signal payload_dropped_into_socket(drag_payload: Dictionary, socket_index: int)
	signal socket_drop_hover_entered()

	var _owner_node_id: int = 0
	var _socket_index: int = 0
	var _is_drop_highlighted: bool = false
	var _normal_style: StyleBoxFlat = null
	var _drop_highlight_style: StyleBoxFlat = null
	## Nullable until configured; receives drops the socket rejects so sockets never block line drops.
	var _owner_widget: BetterDotBlocksBlockWidget = null

	func configure_socket_drop_target(
		owner_node_id: int,
		assigned_socket_index: int,
		normal_style: StyleBoxFlat,
		drop_highlight_style: StyleBoxFlat
	) -> void:
		_owner_node_id = owner_node_id
		_socket_index = assigned_socket_index
		_normal_style = normal_style
		_drop_highlight_style = drop_highlight_style
		mouse_exited.connect(_clear_drop_highlight)

	func bind_owner_widget(owner_widget: BetterDotBlocksBlockWidget) -> void:
		_owner_widget = owner_widget

	func _notification(what_notification: int) -> void:
		if what_notification == NOTIFICATION_DRAG_END:
			_clear_drop_highlight()

	func _can_drop_data(at_position: Vector2, drag_data: Variant) -> bool:
		var can_accept: bool = _can_accept_payload(drag_data)
		_set_drop_highlighted(can_accept)
		if can_accept:
			socket_drop_hover_entered.emit()
			return true
		if not is_instance_valid(_owner_widget):
			return false
		return _owner_widget.can_accept_canvas_drop_at(get_global_transform() * at_position, drag_data)

	func _drop_data(at_position: Vector2, drag_data: Variant) -> void:
		var can_accept: bool = _can_accept_payload(drag_data)
		_clear_drop_highlight()
		if can_accept:
			payload_dropped_into_socket.emit(drag_data as Dictionary, _socket_index)
			return
		if is_instance_valid(_owner_widget):
			_owner_widget.accept_canvas_drop_at(get_global_transform() * at_position, drag_data)

	func _can_accept_payload(drag_data: Variant) -> bool:
		if not BetterDotBlocksBlockWidget.can_drop_payload_into_socket(drag_data, _owner_node_id):
			return false
		return not _is_inside_dragged_block(BetterDotBlocksBlockWidget.extract_dragged_node_id(drag_data))

	# A block's own sockets (at any nesting depth) can never receive that block.
	func _is_inside_dragged_block(dragged_node_id: int) -> bool:
		if dragged_node_id <= 0:
			return false
		var ancestor_node: Node = get_parent()
		while ancestor_node != null:
			if ancestor_node is BetterDotBlocksBlockWidget and (ancestor_node as BetterDotBlocksBlockWidget).get_node_id() == dragged_node_id:
				return true
			ancestor_node = ancestor_node.get_parent()
		return false

	func _set_drop_highlighted(should_highlight: bool) -> void:
		if _is_drop_highlighted == should_highlight:
			return
		_is_drop_highlighted = should_highlight
		var active_style: StyleBoxFlat = (
			_drop_highlight_style if should_highlight else _normal_style
		)
		if active_style != null:
			add_theme_stylebox_override("normal", active_style)

	func _clear_drop_highlight() -> void:
		_set_drop_highlighted(false)


class WidgetModelState extends RefCounted:
	var is_palette_preview: bool = false
	var has_pending_press: bool = false
	## Set on a modifier press, or a plain press on a multi-selected block, and resolved on release
	## so pressing to drag never changes the selection first.
	var has_pending_selection_click: bool = false
	var is_pending_click_toggle: bool = false
	var node_id: int = 0
	var template_id: String = ""
	var category_id: String = ""
	var shape_kind: int = BetterDotBlocksTemplate.ShapeKind.STATEMENT
	var value_kind: int = BetterDotBlocksTemplate.ValueKind.ANY
	var has_indent_body: bool = false
	var is_selected_container: bool = false
	## Nullable because canvas blocks have no palette template and preview blocks have no live node.
	var preview_template: BetterDotBlocksTemplate = null
	var bound_node: BetterDotBlocksNode = null


class WidgetVisualStyle extends RefCounted:
	var is_dark_theme: bool = false
	var scale_fraction: float = 1.0
	var is_selected_node: bool = false
	var is_drag_ghost: bool = false
	var is_in_multi_selection: bool = false
	## Passed on to value blocks nested in sockets, which may be the selected block themselves.
	var selected_node_id: int = BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID


class WidgetLayoutControls extends RefCounted:
	var header_margin: MarginContainer = null
	var header_row: HBoxContainer = null
	var body_margin: MarginContainer = null
	var child_stack: VBoxContainer = null
	var tongue_spacer: Control = null
	var context_popup: PopupMenu = null
	var child_widgets: Array[BetterDotBlocksBlockWidget] = []
	## Value blocks nested inside this block's sockets; they are not lines, so line numbering,
	## Melt/Freeze snapshots and drop slots only walk child_widgets.
	var socket_widgets: Array[BetterDotBlocksBlockWidget] = []


var _model: WidgetModelState = WidgetModelState.new()
var _style: WidgetVisualStyle = WidgetVisualStyle.new()
var _layout: WidgetLayoutControls = WidgetLayoutControls.new()
static var _shared_monospace_font: SystemFont = null
var _monospace_font: SystemFont = create_monospace_font()
## Nullable delegate bound when mounted inside BetterDotBlocksCanvasPanel for positional slot drops.
var _canvas_drop_delegate: BetterDotBlocksCanvasPanel = null


func _init() -> void:
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_theme_constant_override("separation", 0)
	resized.connect(queue_redraw)


func configure_for_palette_template(
	template: BetterDotBlocksTemplate,
	is_dark_theme: bool = false,
	scale_fraction: float = 1.0
) -> void:
	if template == null:
		return
	_clear_widget_children()
	_style.is_dark_theme = is_dark_theme
	_style.scale_fraction = maxf(0.5, scale_fraction)
	_style.is_selected_node = false
	_style.is_drag_ghost = false
	_bind_palette_template_model(template)

	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = template.format.tooltip_summary

	var preview_segments: Array[String] = template.resolve_palette_segments()
	var preview_sockets: Array[BetterDotBlocksSocketData] = _build_preview_sockets(template.format)
	_build_header_section(preview_segments, preview_sockets)
	if _model.has_indent_body:
		var empty_children: Array[BetterDotBlocksNode] = []
		_build_compound_section(
			empty_children,
			BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID,
			BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID
		)
	queue_redraw()


func configure_for_canvas_node(
	block_node: BetterDotBlocksNode,
	selected_container_node_id: int,
	is_dark_theme: bool = false,
	scale_fraction: float = 1.0,
	selected_node_id: int = BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID
) -> void:
	if block_node == null:
		return
	_clear_widget_children()
	_style.is_dark_theme = is_dark_theme
	_style.scale_fraction = maxf(0.5, scale_fraction)
	_style.is_drag_ghost = false
	_style.selected_node_id = selected_node_id
	_bind_canvas_node_model(block_node, selected_container_node_id, selected_node_id)

	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = ""

	var node_content: BetterDotBlocksNode.BlockNodeContent = block_node.content
	var node_structure: BetterDotBlocksNode.BlockNodeStructure = block_node.structure
	_build_header_section(node_content.label_segments, node_content.sockets)
	if _model.has_indent_body:
		_build_compound_section(
			node_structure.child_blocks,
			selected_container_node_id,
			selected_node_id
		)
	queue_redraw()


func bind_canvas_drop_delegate(delegate_control: BetterDotBlocksCanvasPanel) -> void:
	_canvas_drop_delegate = delegate_control
	for descendant_widget: BetterDotBlocksBlockWidget in _list_descendant_widgets():
		descendant_widget.bind_canvas_drop_delegate(delegate_control)


func update_selected_node_highlight(
	selected_node_id: int,
	selected_container_node_id: int
) -> void:
	var is_selected_node: bool = (
		not _model.is_palette_preview
		and selected_node_id != BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID
		and _model.node_id == selected_node_id
	)
	var is_selected_container: bool = _model.has_indent_body and _model.node_id == selected_container_node_id
	# Only blocks whose highlight changed redraw, so a click in a long script stays instant.
	if is_selected_node != _style.is_selected_node or is_selected_container != _model.is_selected_container:
		_style.is_selected_node = is_selected_node
		_model.is_selected_container = is_selected_container
		queue_redraw()
	for descendant_widget: BetterDotBlocksBlockWidget in _list_descendant_widgets():
		descendant_widget.update_selected_node_highlight(selected_node_id, selected_container_node_id)


func play_insertion_pop_animation_for_ids(animated_ids_by_node_id: Dictionary) -> void:
	if animated_ids_by_node_id.has(_model.node_id):
		play_insertion_pop_animation()
	for descendant_widget: BetterDotBlocksBlockWidget in _list_descendant_widgets():
		descendant_widget.play_insertion_pop_animation_for_ids(animated_ids_by_node_id)


func play_insertion_pop_animation() -> void:
	if not is_inside_tree():
		return
	scale = Vector2(POP_START_SCALE_FRACTION, POP_START_SCALE_FRACTION)
	modulate = Color(1.0, 1.0, 1.0, POP_START_ALPHA_FRACTION)
	var pop_tween: Tween = create_tween()
	pop_tween.set_parallel(true)
	pop_tween.set_trans(Tween.TRANS_BACK)
	pop_tween.set_ease(Tween.EASE_OUT)
	pop_tween.tween_property(self, "scale", Vector2.ONE, POP_DURATION_SECONDS)
	pop_tween.tween_property(self, "modulate", Color.WHITE, POP_DURATION_SECONDS)


func get_node_id() -> int:
	return _model.node_id


func get_bound_node() -> BetterDotBlocksNode:
	return _model.bound_node


func has_indent_body() -> bool:
	return _model.has_indent_body


func get_child_block_widgets() -> Array[BetterDotBlocksBlockWidget]:
	return _layout.child_widgets


func get_socket_block_widgets() -> Array[BetterDotBlocksBlockWidget]:
	return _layout.socket_widgets


func _list_descendant_widgets() -> Array[BetterDotBlocksBlockWidget]:
	var descendant_widgets: Array[BetterDotBlocksBlockWidget] = _layout.socket_widgets.duplicate()
	descendant_widgets.append_array(_layout.child_widgets)
	return descendant_widgets


func get_child_stack_control() -> VBoxContainer:
	return _layout.child_stack


func get_header_bottom_global_pixels() -> float:
	if _layout.header_margin == null:
		return global_position.y + (size.y * HALF_EXTENT_FRACTION)
	var header_position: Vector2 = _layout.header_margin.global_position
	var header_size: Vector2 = _layout.header_margin.size
	return header_position.y + header_size.y


func get_indent_slot_left_global_pixels() -> float:
	var unscaled_indent_pixels: float = (
		BetterDotBlocksPaletteTheme.INDENT_SPINE_WIDTH_PIXELS
		+ float(INDENT_BODY_EXTRA_OFFSET_PIXELS)
	)
	var scaled_indent_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		unscaled_indent_pixels,
		_style.scale_fraction
	)
	return global_position.x + scaled_indent_pixels


func get_header_vertical_center_global() -> float:
	if _layout.header_margin == null:
		return global_position.y + (size.y * HALF_EXTENT_FRACTION)
	var header_position: Vector2 = _layout.header_margin.global_position
	var header_size: Vector2 = _layout.header_margin.size
	return header_position.y + (header_size.y * HALF_EXTENT_FRACTION)


func get_resolved_fill_color() -> Color:
	if _style.is_drag_ghost:
		return BetterDotBlocksPaletteTheme.resolve_drag_ghost_color(_style.is_dark_theme)
	var effective_category_id: String = (
		COMMENT_CATEGORY_ID if _is_comment_block() else _model.category_id
	)
	return BetterDotBlocksPaletteTheme.resolve_block_fill_color(
		effective_category_id,
		_style.is_dark_theme
	)


func collect_line_markers(markers: Array[LineNumberMarker]) -> void:
	if _model.bound_node == null:
		return
	var node_structure: BetterDotBlocksNode.BlockNodeStructure = _model.bound_node.structure
	if node_structure.is_blank_line:
		return
	var code_area: BetterDotBlocksSocketCodeArea = _find_header_code_area()
	if code_area != null:
		code_area.collect_line_markers(node_structure.line_number, markers)
	else:
		markers.append(LineNumberMarker.new(node_structure.line_number, get_header_vertical_center_global()))
	for child_widget: BetterDotBlocksBlockWidget in _layout.child_widgets:
		child_widget.collect_line_markers(markers)
	_collect_blank_line_markers(markers)


## Nullable: the multi-line code socket in this block's own header row, if it has one.
func _find_header_code_area() -> BetterDotBlocksSocketCodeArea:
	if _layout.header_row == null:
		return null
	for header_child: Node in _layout.header_row.get_children():
		if header_child is BetterDotBlocksSocketCodeArea:
			return header_child as BetterDotBlocksSocketCodeArea
	return null


func _collect_blank_line_markers(markers: Array[LineNumberMarker]) -> void:
	if _layout.child_stack == null:
		return
	for stack_child: Node in _layout.child_stack.get_children():
		if stack_child is BetterDotBlocksBlankLineSpacer:
			(stack_child as BetterDotBlocksBlankLineSpacer).collect_line_marker(markers)


func collect_transition_snapshots(
	snapshots: Array[Dictionary],
	visible_bounds_global: Rect2,
	has_visible_bounds: bool,
	maximum_snapshot_count: int
) -> void:
	if snapshots.size() >= maximum_snapshot_count or _model.bound_node == null:
		return
	var node_structure: BetterDotBlocksNode.BlockNodeStructure = _model.bound_node.structure
	if node_structure.is_blank_line:
		return

	var snapshot_size: Vector2 = _resolve_snapshot_block_size()
	var block_bounds_global: Rect2 = Rect2(global_position, snapshot_size)
	if not has_visible_bounds or visible_bounds_global.intersects(block_bounds_global):
		snapshots.append({
			"line_number": node_structure.line_number,
			"code_text": BetterDotBlocksGdscriptSerializer.format_block_code(_model.bound_node),
			"global_position": global_position,
			"fill_color": get_resolved_fill_color(),
			"block_size": snapshot_size,
		})

	for child_widget: BetterDotBlocksBlockWidget in _layout.child_widgets:
		if snapshots.size() >= maximum_snapshot_count:
			return
		child_widget.collect_transition_snapshots(
			snapshots,
			visible_bounds_global,
			has_visible_bounds,
			maximum_snapshot_count
		)


static func is_palette_template_drag_data(drag_data: Variant) -> bool:
	if typeof(drag_data) != TYPE_DICTIONARY:
		return false
	var drag_payload: Dictionary = drag_data as Dictionary
	if str(drag_payload.get(DRAG_KIND_KEY, "")) != DRAG_KIND_PALETTE_TEMPLATE:
		return false
	var dragged_template_id: String = str(drag_payload.get(DRAG_TEMPLATE_ID_KEY, ""))
	return not dragged_template_id.is_empty()


static func is_canvas_block_drag_data(drag_data: Variant) -> bool:
	if typeof(drag_data) != TYPE_DICTIONARY:
		return false
	var drag_payload: Dictionary = drag_data as Dictionary
	if str(drag_payload.get(DRAG_KIND_KEY, "")) != DRAG_KIND_CANVAS_BLOCK:
		return false
	var dragged_node_id: int = int(drag_payload.get(DRAG_NODE_ID_KEY, 0))
	return dragged_node_id > 0


static func is_any_block_drag_data(drag_data: Variant) -> bool:
	return is_palette_template_drag_data(drag_data) or is_canvas_block_drag_data(drag_data)


static func can_drop_payload_into_socket(drag_data: Variant, socket_owner_node_id: int) -> bool:
	if not is_any_block_drag_data(drag_data):
		return false
	var drag_payload: Dictionary = drag_data as Dictionary
	if bool(drag_payload.get(DRAG_HAS_INDENT_BODY_KEY, false)):
		return false
	if not bool(drag_payload.get(DRAG_IS_VALUE_BLOCK_KEY, false)):
		return false
	if extract_dragged_group_node_ids(drag_data).size() > 1:
		return false
	if is_canvas_block_drag_data(drag_data):
		var dragged_node_id: int = extract_dragged_node_id(drag_data)
		return dragged_node_id > 0 and dragged_node_id != socket_owner_node_id
	return true


static func extract_dragged_template_id(drag_data: Variant) -> String:
	if not is_palette_template_drag_data(drag_data):
		return ""
	var drag_payload: Dictionary = drag_data as Dictionary
	return str(drag_payload.get(DRAG_TEMPLATE_ID_KEY, ""))


static func extract_dragged_node_id(drag_data: Variant) -> int:
	if not is_canvas_block_drag_data(drag_data):
		return 0
	var drag_payload: Dictionary = drag_data as Dictionary
	return int(drag_payload.get(DRAG_NODE_ID_KEY, 0))


## The grabbed block alone when the payload predates group drags.
static func extract_dragged_group_node_ids(drag_data: Variant) -> Array[int]:
	var group_node_ids: Array[int] = []
	if not is_canvas_block_drag_data(drag_data):
		return group_node_ids
	var drag_payload: Dictionary = drag_data as Dictionary
	for node_id: Variant in drag_payload.get(DRAG_GROUP_NODE_IDS_KEY, []):
		group_node_ids.append(int(node_id))
	if group_node_ids.is_empty():
		group_node_ids.append(extract_dragged_node_id(drag_data))
	return group_node_ids


func _notification(what_notification: int) -> void:
	if what_notification == NOTIFICATION_DRAG_END and _style.is_drag_ghost:
		_style.is_drag_ghost = false
		queue_redraw()


func _draw() -> void:
	var polygon_points: PackedVector2Array = _compute_block_polygon()
	if polygon_points.size() < MINIMUM_POLYGON_VERTEX_COUNT:
		return
	var fill_color: Color = get_resolved_fill_color()
	var outline_color: Color = _resolve_outline_color(fill_color)
	var outline_width_pixels: float = _resolve_outline_width_pixels()
	var closed_outline: PackedVector2Array = BetterDotBlocksPolygonGeometry.build_closed_outline(
		polygon_points
	)
	draw_colored_polygon(polygon_points, fill_color)
	draw_polyline(closed_outline, outline_color, outline_width_pixels, true)
	_draw_trailing_comment()


## Drawn past the block's right edge (controls do not clip their drawing), so the note never
## widens the block or shifts its sockets.
func _draw_trailing_comment() -> void:
	var comment_text: String = get_trailing_comment_text()
	if comment_text.is_empty() or _layout.header_margin == null:
		return
	var font_size_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BetterDotBlocksPaletteTheme.CODE_FONT_SIZE_PIXELS,
		_style.scale_fraction
	)
	var header_rect: Rect2 = _layout.header_margin.get_rect()
	var right_edge_pixels: float = header_rect.end.x if _model.has_indent_body else maxf(header_rect.end.x, size.x)
	var gap_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.TRAILING_COMMENT_GAP_PIXELS,
		_style.scale_fraction
	)
	var text_height_pixels: float = _monospace_font.get_height(font_size_pixels)
	var baseline_pixels: float = (
		header_rect.get_center().y - text_height_pixels * HALF_EXTENT_FRACTION
		+ _monospace_font.get_ascent(font_size_pixels)
	)
	draw_string(
		_monospace_font,
		Vector2(right_edge_pixels + gap_pixels, baseline_pixels),
		comment_text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		font_size_pixels,
		BetterDotBlocksPaletteTheme.resolve_trailing_comment_text_color(_style.is_dark_theme)
	)


func get_trailing_comment_text() -> String:
	if _model.bound_node == null:
		return ""
	return _model.bound_node.content.trailing_comment.strip_edges()


func _gui_input(input_event: InputEvent) -> void:
	if not (input_event is InputEventMouseButton):
		return
	var mouse_button_event: InputEventMouseButton = input_event as InputEventMouseButton
	if _model.is_palette_preview:
		_handle_palette_mouse_button(mouse_button_event)
		return
	_handle_canvas_mouse_button(mouse_button_event)


func _handle_palette_mouse_button(mouse_button_event: InputEventMouseButton) -> void:
	if mouse_button_event.button_index == MOUSE_BUTTON_RIGHT and mouse_button_event.pressed:
		accept_event()
		palette_template_context_requested.emit(_model.template_id)
		return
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


func _handle_canvas_mouse_button(mouse_button_event: InputEventMouseButton) -> void:
	if not _is_point_on_own_block_surface(mouse_button_event.position):
		return
	if mouse_button_event.button_index == MOUSE_BUTTON_RIGHT and mouse_button_event.pressed:
		accept_event()
		block_selected.emit(_model.node_id)
		_open_context_popup_menu()
		return
	if mouse_button_event.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	if not mouse_button_event.pressed:
		_resolve_pending_selection_click()
		return
	var is_toggle_click: bool = is_selection_toggle_modifier_held(mouse_button_event)
	if is_toggle_click or _style.is_in_multi_selection:
		_model.has_pending_selection_click = true
		_model.is_pending_click_toggle = is_toggle_click
		return
	block_selected.emit(_model.node_id)


func _resolve_pending_selection_click() -> void:
	if not _model.has_pending_selection_click:
		return
	_model.has_pending_selection_click = false
	if _model.is_pending_click_toggle:
		block_selection_toggled.emit(_model.node_id)
		return
	block_selected.emit(_model.node_id)


## Shift, Ctrl, or Cmd on macOS add a block to (or take it out of) the selection.
static func is_selection_toggle_modifier_held(input_event: InputEventWithModifiers) -> bool:
	return input_event.shift_pressed or input_event.ctrl_pressed or input_event.meta_pressed


## Ctrl (Cmd on macOS) while starting a drag takes only the grabbed block, not the stack below it.
static func is_single_block_drag_modifier_held() -> bool:
	return Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META)


func _get_drag_data(at_position: Vector2) -> Variant:
	if _model.is_palette_preview:
		return _begin_palette_template_drag(at_position)
	return _begin_canvas_block_drag(at_position)


## Public so sockets can forward drops they cannot take to the same positional canvas slot logic.
func can_accept_canvas_drop_at(global_cursor_point: Vector2, drag_data: Variant) -> bool:
	if _model.is_palette_preview or not is_instance_valid(_canvas_drop_delegate):
		return false
	return _canvas_drop_delegate.evaluate_canvas_drop(global_cursor_point, drag_data)


func accept_canvas_drop_at(global_cursor_point: Vector2, drag_data: Variant) -> void:
	if _model.is_palette_preview or not is_instance_valid(_canvas_drop_delegate):
		return
	_canvas_drop_delegate.perform_canvas_drop(global_cursor_point, drag_data)


func _can_drop_data(at_position: Vector2, drag_data: Variant) -> bool:
	return can_accept_canvas_drop_at(get_global_transform() * at_position, drag_data)


func _drop_data(at_position: Vector2, drag_data: Variant) -> void:
	accept_canvas_drop_at(get_global_transform() * at_position, drag_data)


func _begin_palette_template_drag(at_position: Vector2) -> Variant:
	if _model.template_id.is_empty():
		return null
	_model.has_pending_press = false
	if _model.preview_template != null:
		_show_drag_preview(_create_palette_drag_preview(_model.preview_template), at_position)
	return _build_drag_payload(DRAG_KIND_PALETTE_TEMPLATE, at_position)


func _begin_canvas_block_drag(at_position: Vector2) -> Variant:
	if _model.node_id <= 0 or not _is_point_on_own_block_surface(at_position):
		return null
	_model.has_pending_selection_click = false
	var drag_payload: Dictionary = _build_drag_payload(DRAG_KIND_CANVAS_BLOCK, at_position)
	var group_nodes: Array[BetterDotBlocksNode] = _resolve_drag_group_nodes()
	var group_node_ids: Array[int] = []
	for group_node: BetterDotBlocksNode in group_nodes:
		group_node_ids.append(group_node.identity.node_id)
	drag_payload[DRAG_GROUP_NODE_IDS_KEY] = group_node_ids
	if group_nodes.size() > 1:
		drag_payload[DRAG_IS_VALUE_BLOCK_KEY] = false
	_style.is_drag_ghost = true
	queue_redraw()
	if is_instance_valid(_canvas_drop_delegate):
		_canvas_drop_delegate.mark_drag_ghosts(group_node_ids)
	if not group_nodes.is_empty():
		_show_drag_preview(_create_group_drag_preview(group_nodes), at_position)
	return drag_payload


func _resolve_drag_group_nodes() -> Array[BetterDotBlocksNode]:
	var group_nodes: Array[BetterDotBlocksNode] = []
	if is_instance_valid(_canvas_drop_delegate):
		group_nodes = _canvas_drop_delegate.resolve_drag_group_nodes(
			_model.node_id,
			is_single_block_drag_modifier_held()
		)
	if group_nodes.is_empty() and _model.bound_node != null:
		group_nodes.append(_model.bound_node)
	return group_nodes


func _create_group_drag_preview(group_nodes: Array[BetterDotBlocksNode]) -> Control:
	if group_nodes.size() == 1:
		return _create_canvas_drag_preview(group_nodes[0])
	var preview_column: VBoxContainer = VBoxContainer.new()
	preview_column.add_theme_constant_override("separation", BetterDotBlocksPaletteTheme.BLOCK_STACK_SPACING_PIXELS)
	for group_node: BetterDotBlocksNode in group_nodes.slice(0, MAXIMUM_DRAG_PREVIEW_BLOCK_COUNT):
		preview_column.add_child(_create_canvas_drag_preview(group_node))
	return preview_column


## Called on every widget so blocks travelling in a group drag fade out like the grabbed one.
func mark_drag_ghost_for_ids(ghost_flags_by_node_id: Dictionary) -> void:
	if ghost_flags_by_node_id.has(_model.node_id) and not _style.is_drag_ghost:
		_style.is_drag_ghost = true
		queue_redraw()
	for descendant_widget: BetterDotBlocksBlockWidget in _list_descendant_widgets():
		descendant_widget.mark_drag_ghost_for_ids(ghost_flags_by_node_id)


func update_multi_selection_highlight(selected_flags_by_node_id: Dictionary) -> void:
	var is_in_multi_selection: bool = selected_flags_by_node_id.has(_model.node_id)
	if is_in_multi_selection != _style.is_in_multi_selection:
		_style.is_in_multi_selection = is_in_multi_selection
		queue_redraw()
	for descendant_widget: BetterDotBlocksBlockWidget in _list_descendant_widgets():
		descendant_widget.update_multi_selection_highlight(selected_flags_by_node_id)


## A compound block is picked by its header row only, so a box around lines inside a function
## selects those lines rather than the whole function.
func get_selection_hit_rect() -> Rect2:
	if _model.has_indent_body and _layout.header_margin != null:
		return _layout.header_margin.get_global_rect()
	return get_global_rect()


func get_bound_node_id() -> int:
	return _model.node_id


## Blocks in this block's body, without the value blocks sitting in its sockets.
func list_body_block_widgets() -> Array[BetterDotBlocksBlockWidget]:
	return _layout.child_widgets


## Nullable: the widget drawing node_id, searching this block, its body and its sockets.
func find_widget_for_node_id(node_id: int) -> BetterDotBlocksBlockWidget:
	if _model.node_id == node_id:
		return self
	for descendant_widget: BetterDotBlocksBlockWidget in _list_descendant_widgets():
		var found_widget: BetterDotBlocksBlockWidget = descendant_widget.find_widget_for_node_id(node_id)
		if found_widget != null:
			return found_widget
	return null


## Lets the keyboard reach typing without the mouse. Only this block's own header is searched,
## so a value block nested in a socket keeps its fields to itself.
func focus_first_socket_field() -> bool:
	if _layout.header_row == null:
		return false
	var socket_field: Control = _find_first_text_field(_layout.header_row)
	if socket_field == null:
		return false
	socket_field.grab_focus()
	var line_field: LineEdit = socket_field as LineEdit
	if line_field != null:
		line_field.caret_column = line_field.text.length()
	return true


static func _find_first_text_field(container_control: Control) -> Control:
	for child_node: Node in container_control.get_children():
		var child_control: Control = child_node as Control
		if child_control == null or child_control is BetterDotBlocksBlockWidget:
			continue
		if child_control is LineEdit or child_control is TextEdit:
			return child_control
		var nested_field: Control = _find_first_text_field(child_control)
		if nested_field != null:
			return nested_field
	return null


func _can_serve_as_socket_value() -> bool:
	if _model.has_indent_body:
		return false
	if _model.shape_kind == BetterDotBlocksTemplate.ShapeKind.VALUE_EXPRESSION:
		return true
	var block_code: String = ""
	if _model.bound_node != null:
		block_code = BetterDotBlocksGdscriptSerializer.format_block_code(_model.bound_node)
	if _model.preview_template != null:
		block_code = BetterDotBlocksTreeEditor.format_template_code(_model.preview_template)
	return BetterDotBlocksTreeEditor.can_serve_as_socket_expression(block_code)


func _build_drag_payload(drag_kind: String, grab_offset_pixels: Vector2) -> Dictionary:
	var drag_payload: Dictionary = {
		DRAG_KIND_KEY: drag_kind,
		DRAG_IS_VALUE_BLOCK_KEY: _can_serve_as_socket_value(),
		DRAG_HAS_INDENT_BODY_KEY: _model.has_indent_body,
		DRAG_GRAB_OFFSET_KEY: grab_offset_pixels,
	}
	if drag_kind == DRAG_KIND_PALETTE_TEMPLATE:
		drag_payload[DRAG_TEMPLATE_ID_KEY] = _model.template_id
		return drag_payload
	drag_payload[DRAG_NODE_ID_KEY] = _model.node_id
	return drag_payload


# Godot pins a drag preview's top-left corner to the cursor, so the preview is wrapped and shifted
# back by the grab offset to keep the block under the cursor exactly where it was picked up.
func _show_drag_preview(preview_widget: Control, grab_offset_pixels: Vector2) -> void:
	if not is_inside_tree() or not get_viewport().gui_is_dragging():
		preview_widget.free()
		return
	var preview_anchor: Control = Control.new()
	preview_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_widget.position = -grab_offset_pixels
	preview_anchor.add_child(preview_widget)
	set_drag_preview(preview_anchor)


static func extract_grab_offset_pixels(drag_data: Variant) -> Vector2:
	if typeof(drag_data) != TYPE_DICTIONARY:
		return Vector2.ZERO
	var drag_payload: Dictionary = drag_data as Dictionary
	var grab_offset: Variant = drag_payload.get(DRAG_GRAB_OFFSET_KEY, Vector2.ZERO)
	if typeof(grab_offset) != TYPE_VECTOR2:
		return Vector2.ZERO
	return grab_offset as Vector2


func _is_point_on_own_block_surface(local_point: Vector2) -> bool:
	if not Rect2(Vector2.ZERO, size).has_point(local_point):
		return false
	if not _model.has_indent_body:
		return true
	if _layout.header_margin == null or _layout.body_margin == null:
		return true

	var header_size: Vector2 = _layout.header_margin.size
	if local_point.y <= header_size.y and local_point.x <= header_size.x:
		return true
	var spine_width_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.INDENT_SPINE_WIDTH_PIXELS,
		_style.scale_fraction
	)
	if local_point.x <= spine_width_pixels:
		return true
	var body_margin_size: Vector2 = _layout.body_margin.size
	var floor_vertical_pixels: float = header_size.y + body_margin_size.y
	return local_point.y >= floor_vertical_pixels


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
	_model.value_kind = template_identity.value_kind
	_model.has_indent_body = template_structure.has_indent_body
	_model.is_selected_container = false


func _bind_canvas_node_model(
	block_node: BetterDotBlocksNode,
	selected_container_node_id: int,
	selected_node_id: int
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
	_model.value_kind = node_content.value_kind
	_model.has_indent_body = node_structure.has_indent_body
	_model.is_selected_container = (
		node_structure.has_indent_body and node_identity.node_id == selected_container_node_id
	)
	_style.is_selected_node = (
		selected_node_id != BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID
		and node_identity.node_id == selected_node_id
	)


func _is_comment_block() -> bool:
	if _model.shape_kind == BetterDotBlocksTemplate.ShapeKind.COMMENT_LINE:
		return true
	return _model.template_id == COMMENT_TEMPLATE_ID


func _compute_block_polygon() -> PackedVector2Array:
	if _is_boolean_value_block():
		return BetterDotBlocksPolygonGeometry.build_boolean_polygon(size.x, size.y, _style.scale_fraction)
	if _model.shape_kind == BetterDotBlocksTemplate.ShapeKind.VALUE_EXPRESSION:
		return BetterDotBlocksPolygonGeometry.build_value_polygon(size.x, size.y, _style.scale_fraction)
	if _model.has_indent_body:
		return _compute_compound_polygon()
	return BetterDotBlocksPolygonGeometry.build_statement_polygon(
		size.x,
		size.y,
		_style.scale_fraction
	)


func _is_boolean_value_block() -> bool:
	if _model.shape_kind != BetterDotBlocksTemplate.ShapeKind.VALUE_EXPRESSION:
		return false
	return _model.value_kind == BetterDotBlocksTemplate.ValueKind.BOOLEAN


func _compute_compound_polygon() -> PackedVector2Array:
	if _layout.header_margin == null or _layout.body_margin == null or _layout.tongue_spacer == null:
		return BetterDotBlocksPolygonGeometry.build_statement_polygon(
			size.x,
			size.y,
			_style.scale_fraction
		)
	var header_size: Vector2 = _layout.header_margin.size
	var body_size: Vector2 = _layout.body_margin.size
	var tongue_size: Vector2 = _layout.tongue_spacer.size
	return BetterDotBlocksPolygonGeometry.build_compound_polygon(
		header_size.x,
		header_size.y,
		body_size.y,
		tongue_size.x,
		_style.scale_fraction
	)


func _is_highlighted_as_selected() -> bool:
	return _style.is_selected_node or _style.is_in_multi_selection or _model.is_selected_container


func _resolve_outline_color(fill_color: Color) -> Color:
	if not _style.is_drag_ghost and _is_highlighted_as_selected():
		return BetterDotBlocksPaletteTheme.ACTIVE_CONTAINER_HIGHLIGHT_COLOR
	return BetterDotBlocksPaletteTheme.resolve_border_color(fill_color)


func _resolve_outline_width_pixels() -> float:
	var zoom_stroke_scale: float = maxf(1.0, _style.scale_fraction)
	if not _style.is_drag_ghost and _is_highlighted_as_selected():
		return BetterDotBlocksPaletteTheme.SELECTED_OUTLINE_WIDTH_PIXELS * zoom_stroke_scale
	return BetterDotBlocksPaletteTheme.BLOCK_OUTLINE_WIDTH_PIXELS * zoom_stroke_scale


func _resolve_snapshot_block_size() -> Vector2:
	if _model.has_indent_body and _layout.header_margin != null:
		var header_size: Vector2 = _layout.header_margin.size
		if header_size.x > 1.0 and header_size.y > 1.0:
			return header_size
	if size.x > 1.0 and size.y > 1.0:
		return size
	return get_combined_minimum_size()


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
	var scaled_gap_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BetterDotBlocksPaletteTheme.BLOCK_ELEMENT_GAP_PIXELS,
		_style.scale_fraction
	)
	header_row.add_theme_constant_override("separation", scaled_gap_pixels)
	header_margin.add_child(header_row)
	_layout.header_row = header_row

	_populate_interleaved_segments_and_sockets(header_row, label_segments, sockets)


func _apply_header_padding(header_margin: MarginContainer) -> void:
	var base_horizontal_padding_pixels: int = BetterDotBlocksPaletteTheme.BLOCK_HORIZONTAL_PADDING_PIXELS
	if _model.shape_kind == BetterDotBlocksTemplate.ShapeKind.VALUE_EXPRESSION:
		base_horizontal_padding_pixels += VALUE_END_EXTRA_PADDING_PIXELS
	var horizontal_padding_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		base_horizontal_padding_pixels,
		_style.scale_fraction
	)
	var vertical_padding_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BetterDotBlocksPaletteTheme.BLOCK_VERTICAL_PADDING_PIXELS,
		_style.scale_fraction
	)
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
	if socket_data.has_nested_block() and not _model.is_palette_preview:
		header_row.add_child(_create_socket_block_widget(socket_data.nested_block))
		return
	if socket_data.current_text.contains("\n") and not socket_data.has_options():
		header_row.add_child(_create_socket_code_area(socket_data, step_index))
		return
	var socket_text_field: LineEdit = _create_socket_line_edit(socket_data, step_index)
	if not socket_data.has_options():
		header_row.add_child(socket_text_field)
		return
	header_row.add_child(_create_socket_option_picker(socket_text_field, socket_data, step_index))


func _create_socket_option_picker(
	socket_text_field: LineEdit,
	socket_data: BetterDotBlocksSocketData,
	socket_index: int
) -> BetterDotBlocksSocketOptionPicker:
	var option_picker: BetterDotBlocksSocketOptionPicker = BetterDotBlocksSocketOptionPicker.new()
	option_picker.configure(socket_text_field, socket_data.option_expressions_by_label, not _model.is_palette_preview)
	option_picker.option_chosen.connect(
		func(option_expression: String) -> void:
			_handle_socket_text_changed(socket_index, option_expression)
	)
	return option_picker


## A nested value block renders in place of the socket's text field, Scratch-style, and is a
## full canvas block: it can be selected, dragged out, and have blocks dropped into its sockets.
func _create_socket_block_widget(nested_block: BetterDotBlocksNode) -> BetterDotBlocksBlockWidget:
	var socket_widget: BetterDotBlocksBlockWidget = BetterDotBlocksBlockWidget.new()
	socket_widget.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	socket_widget.configure_for_canvas_node(
		nested_block,
		BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID,
		_style.is_dark_theme,
		_style.scale_fraction,
		_style.selected_node_id
	)
	_connect_descendant_widget_signals(socket_widget)
	if is_instance_valid(_canvas_drop_delegate):
		socket_widget.bind_canvas_drop_delegate(_canvas_drop_delegate)
	_layout.socket_widgets.append(socket_widget)
	return socket_widget



func _create_code_label(segment_text: String) -> Label:
	var segment_label: Label = Label.new()
	segment_label.text = segment_text
	segment_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	segment_label.add_theme_font_override("font", _monospace_font)
	var scaled_font_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BetterDotBlocksPaletteTheme.CODE_FONT_SIZE_PIXELS,
		_style.scale_fraction
	)
	segment_label.add_theme_font_size_override("font_size", scaled_font_pixels)
	segment_label.add_theme_color_override(
		"font_color",
		BetterDotBlocksPaletteTheme.BLOCK_TEXT_COLOR
	)
	return segment_label


func _create_socket_line_edit(
	socket_data: BetterDotBlocksSocketData,
	socket_index: int
) -> LineEdit:
	var socket_input: DropletSocketInput = DropletSocketInput.new()
	socket_input.text = socket_data.current_text
	socket_input.placeholder_text = socket_data.placeholder_text
	socket_input.expand_to_text_length = true
	var minimum_width_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BetterDotBlocksPaletteTheme.SOCKET_MINIMUM_WIDTH_PIXELS,
		_style.scale_fraction
	)
	socket_input.custom_minimum_size = Vector2(float(minimum_width_pixels), 0.0)
	var styles_pair: Array[StyleBoxFlat] = _apply_socket_typography_and_styles(socket_input)
	if _model.is_palette_preview:
		_configure_preview_socket_interaction(socket_input)
		return socket_input

	socket_input.mouse_filter = Control.MOUSE_FILTER_STOP
	socket_input.configure_socket_drop_target(
		_model.node_id,
		socket_index,
		styles_pair[0],
		styles_pair[1]
	)
	socket_input.bind_owner_widget(self)
	socket_input.payload_dropped_into_socket.connect(_handle_socket_payload_dropped)
	socket_input.socket_drop_hover_entered.connect(_handle_socket_drop_hover_entered)
	socket_input.focus_entered.connect(func() -> void: block_selected.emit(_model.node_id))
	var captured_index: int = socket_index
	socket_input.text_changed.connect(
		func(updated_text: String) -> void:
			_handle_socket_text_changed(captured_index, updated_text)
	)
	return socket_input


func _create_socket_code_area(socket_data: BetterDotBlocksSocketData, socket_index: int) -> BetterDotBlocksSocketCodeArea:
	var code_area: BetterDotBlocksSocketCodeArea = BetterDotBlocksSocketCodeArea.new()
	var scaled_font_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BetterDotBlocksPaletteTheme.CODE_FONT_SIZE_PIXELS,
		_style.scale_fraction
	)
	code_area.configure(socket_data.current_text, _monospace_font, scaled_font_pixels, not _model.is_palette_preview)
	var normal_style: StyleBoxFlat = _build_standard_socket_stylebox(
		BetterDotBlocksPaletteTheme.resolve_socket_border_color(_style.is_dark_theme),
		BetterDotBlocksPaletteTheme.SOCKET_BORDER_WIDTH_PIXELS
	)
	var focus_style: StyleBoxFlat = _build_standard_socket_stylebox(
		BetterDotBlocksPaletteTheme.ACTIVE_CONTAINER_HIGHLIGHT_COLOR,
		BetterDotBlocksPaletteTheme.SOCKET_BORDER_WIDTH_PIXELS
	)
	code_area.apply_colors(
		BetterDotBlocksPaletteTheme.resolve_socket_text_color(_style.is_dark_theme),
		{"normal": normal_style, "read_only": normal_style, "focus": focus_style}
	)
	if _model.is_palette_preview:
		return code_area
	code_area.focus_entered.connect(func() -> void: block_selected.emit(_model.node_id))
	code_area.code_changed.connect(
		func(updated_text: String) -> void:
			_handle_socket_text_changed(socket_index, updated_text)
	)
	return code_area


func _apply_socket_typography_and_styles(socket_input: LineEdit) -> Array[StyleBoxFlat]:
	socket_input.add_theme_font_override("font", _monospace_font)
	var scaled_font_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BetterDotBlocksPaletteTheme.CODE_FONT_SIZE_PIXELS,
		_style.scale_fraction
	)
	socket_input.add_theme_font_size_override("font_size", scaled_font_pixels)

	var is_comment_socket: bool = _is_comment_block()
	var text_color: Color = (
		BetterDotBlocksPaletteTheme.BLOCK_TEXT_COLOR
		if is_comment_socket
		else BetterDotBlocksPaletteTheme.resolve_socket_text_color(_style.is_dark_theme)
	)
	var placeholder_color: Color = (
		BetterDotBlocksPaletteTheme.SOCKET_PLACEHOLDER_COLOR
		if is_comment_socket
		else BetterDotBlocksPaletteTheme.resolve_socket_placeholder_color(_style.is_dark_theme)
	)
	socket_input.add_theme_color_override("font_color", text_color)
	socket_input.add_theme_color_override("font_uneditable_color", text_color)
	socket_input.add_theme_color_override("font_placeholder_color", placeholder_color)
	socket_input.add_theme_color_override("caret_color", text_color)

	var normal_style: StyleBoxFlat = (
		_build_comment_socket_stylebox(false)
		if is_comment_socket
		else _build_standard_socket_stylebox(
			BetterDotBlocksPaletteTheme.resolve_socket_border_color(_style.is_dark_theme),
			BetterDotBlocksPaletteTheme.SOCKET_BORDER_WIDTH_PIXELS
		)
	)
	var focus_style: StyleBoxFlat = (
		_build_comment_socket_stylebox(true)
		if is_comment_socket
		else _build_standard_socket_stylebox(
			BetterDotBlocksPaletteTheme.ACTIVE_CONTAINER_HIGHLIGHT_COLOR,
			BetterDotBlocksPaletteTheme.SOCKET_BORDER_WIDTH_PIXELS
		)
	)
	var drop_highlight_style: StyleBoxFlat = _build_standard_socket_stylebox(
		BetterDotBlocksPaletteTheme.DROP_SOCKET_HIGHLIGHT_COLOR,
		SOCKET_DROP_BORDER_WIDTH_PIXELS
	)
	socket_input.add_theme_stylebox_override("normal", normal_style)
	socket_input.add_theme_stylebox_override("read_only", normal_style)
	socket_input.add_theme_stylebox_override("focus", focus_style)
	return [normal_style, drop_highlight_style]


func _build_standard_socket_stylebox(
	border_color: Color,
	base_border_width_pixels: int
) -> StyleBoxFlat:
	var socket_style: StyleBoxFlat = StyleBoxFlat.new()
	socket_style.bg_color = BetterDotBlocksPaletteTheme.resolve_socket_background_color(
		_style.is_dark_theme
	)
	socket_style.border_color = border_color
	var scaled_border_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		base_border_width_pixels,
		_style.scale_fraction
	)
	var scaled_radius_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BetterDotBlocksPaletteTheme.SOCKET_CORNER_RADIUS_PIXELS,
		_style.scale_fraction
	)
	socket_style.set_border_width_all(scaled_border_pixels)
	socket_style.set_corner_radius_all(scaled_radius_pixels)
	_apply_socket_stylebox_margins(socket_style)
	return socket_style


func _build_comment_socket_stylebox(is_focused: bool) -> StyleBoxFlat:
	var comment_style: StyleBoxFlat = StyleBoxFlat.new()
	var base_alpha_fraction: float = (
		COMMENT_SOCKET_DARK_ALPHA_FRACTION
		if _style.is_dark_theme
		else COMMENT_SOCKET_NORMAL_ALPHA_FRACTION
	)
	var active_alpha_fraction: float = (
		COMMENT_SOCKET_FOCUS_ALPHA_FRACTION if is_focused else base_alpha_fraction
	)
	comment_style.bg_color = Color(1.0, 1.0, 1.0, active_alpha_fraction)
	var scaled_radius_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BetterDotBlocksPaletteTheme.SOCKET_CORNER_RADIUS_PIXELS,
		_style.scale_fraction
	)
	comment_style.set_corner_radius_all(scaled_radius_pixels)
	if is_focused:
		var scaled_border_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
			BetterDotBlocksPaletteTheme.SOCKET_BORDER_WIDTH_PIXELS,
			_style.scale_fraction
		)
		comment_style.border_color = BetterDotBlocksPaletteTheme.ACTIVE_CONTAINER_HIGHLIGHT_COLOR
		comment_style.set_border_width_all(scaled_border_pixels)
	_apply_socket_stylebox_margins(comment_style)
	return comment_style


func _apply_socket_stylebox_margins(socket_style: StyleBoxFlat) -> void:
	var horizontal_padding_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BetterDotBlocksPaletteTheme.SOCKET_HORIZONTAL_PADDING_PIXELS,
		_style.scale_fraction
	)
	var vertical_padding_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BetterDotBlocksPaletteTheme.SOCKET_VERTICAL_PADDING_PIXELS,
		_style.scale_fraction
	)
	socket_style.content_margin_left = horizontal_padding_pixels
	socket_style.content_margin_right = horizontal_padding_pixels
	socket_style.content_margin_top = vertical_padding_pixels
	socket_style.content_margin_bottom = vertical_padding_pixels


func _configure_preview_socket_interaction(socket_input: LineEdit) -> void:
	socket_input.editable = false
	socket_input.selecting_enabled = false
	socket_input.context_menu_enabled = false
	socket_input.focus_mode = Control.FOCUS_NONE
	socket_input.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _build_compound_section(
	child_blocks: Array[BetterDotBlocksNode],
	selected_container_node_id: int,
	selected_node_id: int
) -> void:
	var body_margin: MarginContainer = _create_compound_body_margin()
	add_child(body_margin)
	_layout.body_margin = body_margin

	var child_stack: VBoxContainer = _create_compound_child_stack()
	body_margin.add_child(child_stack)
	_layout.child_stack = child_stack

	_populate_compound_children(
		child_stack,
		child_blocks,
		selected_container_node_id,
		selected_node_id
	)
	_append_tongue_spacer()


func _create_compound_body_margin() -> MarginContainer:
	var body_margin: MarginContainer = MarginContainer.new()
	body_margin.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	body_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var base_indent_pixels: float = (
		BetterDotBlocksPaletteTheme.INDENT_SPINE_WIDTH_PIXELS
		+ float(INDENT_BODY_EXTRA_OFFSET_PIXELS)
	)
	var indent_left_pixels: int = int(
		roundf(BetterDotBlocksPaletteTheme.scale_pixels(base_indent_pixels, _style.scale_fraction))
	)
	var vertical_spacing_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BetterDotBlocksPaletteTheme.BLOCK_STACK_SPACING_PIXELS,
		_style.scale_fraction
	)
	body_margin.add_theme_constant_override("margin_left", indent_left_pixels)
	body_margin.add_theme_constant_override("margin_top", vertical_spacing_pixels)
	body_margin.add_theme_constant_override("margin_bottom", vertical_spacing_pixels)
	body_margin.resized.connect(queue_redraw)
	return body_margin


func _create_compound_child_stack() -> VBoxContainer:
	var child_stack: VBoxContainer = VBoxContainer.new()
	child_stack.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	child_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var minimum_body_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.INDENT_MINIMUM_BODY_HEIGHT_PIXELS,
		_style.scale_fraction
	)
	var stack_spacing_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BetterDotBlocksPaletteTheme.BLOCK_STACK_SPACING_PIXELS,
		_style.scale_fraction
	)
	child_stack.custom_minimum_size = Vector2(0.0, minimum_body_pixels)
	child_stack.add_theme_constant_override("separation", stack_spacing_pixels)
	return child_stack


func _populate_compound_children(
	child_stack: VBoxContainer,
	child_blocks: Array[BetterDotBlocksNode],
	selected_container_node_id: int,
	selected_node_id: int
) -> void:
	for child_node: BetterDotBlocksNode in child_blocks:
		if child_node.structure.is_blank_line:
			child_stack.add_child(create_blank_line_spacer(_style.scale_fraction, child_node))
			continue
		var child_widget: BetterDotBlocksBlockWidget = _create_nested_child_widget(
			child_node,
			selected_container_node_id,
			selected_node_id
		)
		_layout.child_widgets.append(child_widget)
		child_stack.add_child(child_widget)


func _create_nested_child_widget(
	child_node: BetterDotBlocksNode,
	selected_container_node_id: int,
	selected_node_id: int
) -> BetterDotBlocksBlockWidget:
	var child_widget: BetterDotBlocksBlockWidget = BetterDotBlocksBlockWidget.new()
	child_widget.configure_for_canvas_node(
		child_node,
		selected_container_node_id,
		_style.is_dark_theme,
		_style.scale_fraction,
		selected_node_id
	)
	_connect_descendant_widget_signals(child_widget)
	return child_widget


func _connect_descendant_widget_signals(descendant_widget: BetterDotBlocksBlockWidget) -> void:
	descendant_widget.socket_edited.connect(_forward_child_socket_edited)
	descendant_widget.item_dropped_into_socket.connect(_forward_child_socket_item_dropped)
	descendant_widget.block_selected.connect(_forward_child_block_selected)
	descendant_widget.duplicate_requested.connect(_forward_child_duplicate_requested)
	descendant_widget.delete_requested.connect(_forward_child_delete_requested)
	descendant_widget.clipboard_action_requested.connect(_forward_child_clipboard_action_requested)
	descendant_widget.variable_typing_requested.connect(_forward_child_variable_typing_requested)
	descendant_widget.block_selection_toggled.connect(block_selection_toggled.emit)
	descendant_widget.container_target_toggled.connect(
		func(target_id: int) -> void: container_target_toggled.emit(target_id)
	)
	descendant_widget.resized.connect(queue_redraw)


func _append_tongue_spacer() -> void:
	var tongue_spacer: Control = Control.new()
	tongue_spacer.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tongue_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var minimum_tongue_width_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.INDENT_MINIMUM_TONGUE_WIDTH_PIXELS,
		_style.scale_fraction
	)
	var tongue_height_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.INDENT_TONGUE_HEIGHT_PIXELS,
		_style.scale_fraction
	)
	tongue_spacer.custom_minimum_size = Vector2(minimum_tongue_width_pixels, tongue_height_pixels)
	add_child(tongue_spacer)
	_layout.tongue_spacer = tongue_spacer


## Shared by the canvas so top-level and nested blank lines keep one zoom-scaled height.
static func create_blank_line_spacer(
	scale_fraction: float,
	blank_line_node: BetterDotBlocksNode = null
) -> BetterDotBlocksBlankLineSpacer:
	var spacer_height_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.BLANK_LINE_HEIGHT_PIXELS,
		scale_fraction
	)
	return BetterDotBlocksBlankLineSpacer.new(blank_line_node, spacer_height_pixels)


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
		var preview_socket: BetterDotBlocksSocketData = BetterDotBlocksSocketData.new(
			socket_identifier, placeholder_value, default_value
		)
		preview_socket.apply_template_options(template_format, socket_index)
		preview_sockets.append(preview_socket)
	if template_format.palette_socket_order.size() != socket_count:
		return preview_sockets
	var ordered_sockets: Array[BetterDotBlocksSocketData] = []
	for socket_index: int in template_format.palette_socket_order:
		ordered_sockets.append(preview_sockets[socket_index])
	return ordered_sockets


func _create_palette_drag_preview(template: BetterDotBlocksTemplate) -> Control:
	var preview_widget: BetterDotBlocksBlockWidget = BetterDotBlocksBlockWidget.new()
	preview_widget.configure_for_palette_template(
		template,
		_style.is_dark_theme,
		_style.scale_fraction
	)
	preview_widget.modulate = Color(1.0, 1.0, 1.0, DRAG_PREVIEW_OPACITY_FRACTION)
	return preview_widget


func _create_canvas_drag_preview(block_node: BetterDotBlocksNode) -> Control:
	var preview_widget: BetterDotBlocksBlockWidget = BetterDotBlocksBlockWidget.new()
	preview_widget.configure_for_canvas_node(
		block_node,
		BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID,
		_style.is_dark_theme,
		_style.scale_fraction,
		BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID
	)
	preview_widget.modulate = Color(1.0, 1.0, 1.0, DRAG_PREVIEW_OPACITY_FRACTION)
	return preview_widget


func _open_context_popup_menu() -> void:
	if not is_inside_tree():
		return
	if _layout.context_popup == null:
		var popup: PopupMenu = PopupMenu.new()
		popup.id_pressed.connect(_handle_context_action_selected)
		add_child(popup)
		_layout.context_popup = popup

	var context_popup: PopupMenu = _layout.context_popup
	_populate_context_popup_menu(context_popup)
	var cursor_screen_point: Vector2i = DisplayServer.mouse_get_position()
	context_popup.position = cursor_screen_point
	context_popup.popup()


## Rebuilt on every open because a block's typing (and so its Type menu) changes after edits.
func _populate_context_popup_menu(context_popup: PopupMenu) -> void:
	context_popup.clear()
	context_popup.add_item(CONTEXT_LABEL_DUPLICATE, CONTEXT_ACTION_DUPLICATE_ID)
	context_popup.add_item(CONTEXT_LABEL_COPY, CONTEXT_ACTION_COPY_ID)
	context_popup.add_item(CONTEXT_LABEL_PASTE, CONTEXT_ACTION_PASTE_ID)
	context_popup.add_item(CONTEXT_LABEL_DELETE, CONTEXT_ACTION_DELETE_ID)
	var previous_type_menu: Node = context_popup.get_node_or_null(TYPE_MENU_NODE_NAME)
	if previous_type_menu != null:
		context_popup.remove_child(previous_type_menu)
		previous_type_menu.queue_free()
	if not BetterDotBlocksVariableTypingEditor.is_retypable(_model.bound_node):
		return
	var type_menu: PopupMenu = build_variable_type_menu(_model.bound_node)
	type_menu.name = TYPE_MENU_NODE_NAME
	type_menu.index_pressed.connect(_handle_type_menu_index_pressed.bind(type_menu))
	context_popup.add_child(type_menu)
	context_popup.add_separator()
	context_popup.add_submenu_item(CONTEXT_LABEL_TYPE_MENU, TYPE_MENU_NODE_NAME)


## Each item's metadata is the typing to apply; the current typing is shown checked.
static func build_variable_type_menu(block_node: BetterDotBlocksNode) -> PopupMenu:
	var type_menu: PopupMenu = PopupMenu.new()
	var current_typing: String = BetterDotBlocksVariableTypingEditor.read_typing(block_node)
	var value_code: String = block_node.content.sockets[block_node.content.sockets.size() - 1].current_text
	var guessed_type_name: String = BetterDotBlocksVariableTypingEditor.guess_type_name(value_code)
	_add_type_menu_choice(type_menu, TYPE_MENU_LABEL_UNTYPED, BetterDotBlocksVariableTypingEditor.TYPING_UNTYPED, current_typing)
	_add_type_menu_choice(type_menu, TYPE_MENU_LABEL_INFERRED, BetterDotBlocksVariableTypingEditor.TYPING_INFERRED, current_typing)
	type_menu.add_separator()
	_add_type_menu_choice(type_menu, ": %s =  (guessed)" % guessed_type_name, guessed_type_name, current_typing)
	for type_name: String in BetterDotBlocksVariableTypingEditor.COMMON_TYPE_NAMES:
		if type_name != guessed_type_name:
			_add_type_menu_choice(type_menu, ": %s =" % type_name, type_name, current_typing)
	return type_menu


static func _add_type_menu_choice(type_menu: PopupMenu, label: String, typing: String, current_typing: String) -> void:
	type_menu.add_check_item(label)
	var item_index: int = type_menu.item_count - 1
	type_menu.set_item_metadata(item_index, typing)
	type_menu.set_item_checked(item_index, typing == current_typing)


func _handle_type_menu_index_pressed(item_index: int, type_menu: PopupMenu) -> void:
	var typing: String = str(type_menu.get_item_metadata(item_index))
	variable_typing_requested.emit(_model.node_id, typing)


func _handle_context_action_selected(action_id: int) -> void:
	if action_id == CONTEXT_ACTION_DUPLICATE_ID:
		duplicate_requested.emit(_model.node_id)
		return
	if action_id == CONTEXT_ACTION_DELETE_ID:
		delete_requested.emit(_model.node_id)
		return
	if action_id == CONTEXT_ACTION_COPY_ID or action_id == CONTEXT_ACTION_PASTE_ID:
		clipboard_action_requested.emit(_model.node_id, action_id)


func _handle_socket_text_changed(socket_index: int, updated_text: String) -> void:
	queue_redraw()
	socket_edited.emit(_model.node_id, socket_index, updated_text)


func _handle_socket_payload_dropped(drag_payload: Dictionary, socket_index: int) -> void:
	item_dropped_into_socket.emit(drag_payload, _model.node_id, socket_index)


func _handle_socket_drop_hover_entered() -> void:
	if is_instance_valid(_canvas_drop_delegate):
		_canvas_drop_delegate.clear_drop_highlight()


func _forward_child_socket_edited(node_id: int, socket_index: int, updated_text: String) -> void:
	socket_edited.emit(node_id, socket_index, updated_text)


func _forward_child_socket_item_dropped(
	drag_payload: Dictionary,
	target_node_id: int,
	socket_index: int
) -> void:
	item_dropped_into_socket.emit(drag_payload, target_node_id, socket_index)


func _forward_child_block_selected(node_id: int) -> void:
	block_selected.emit(node_id)


func _forward_child_duplicate_requested(node_id: int) -> void:
	duplicate_requested.emit(node_id)


func _forward_child_delete_requested(node_id: int) -> void:
	delete_requested.emit(node_id)


func _forward_child_clipboard_action_requested(node_id: int, action_id: int) -> void:
	clipboard_action_requested.emit(node_id, action_id)


func _forward_child_variable_typing_requested(node_id: int, typing: String) -> void:
	variable_typing_requested.emit(node_id, typing)


func _clear_widget_children() -> void:
	_layout.header_margin = null
	_layout.header_row = null
	_layout.body_margin = null
	_layout.child_stack = null
	_layout.tongue_spacer = null
	_layout.context_popup = null
	_layout.child_widgets.clear()
	_layout.socket_widgets.clear()
	for existing_child: Node in get_children():
		remove_child(existing_child)
		existing_child.queue_free()


## Every block shares one font: each SystemFont does its own OS lookup and keeps its own glyph
## cache, so a font per widget made large scripts take seconds to render.
static func create_monospace_font() -> SystemFont:
	if _shared_monospace_font == null:
		_shared_monospace_font = _build_monospace_font()
	return _shared_monospace_font


static func _build_monospace_font() -> SystemFont:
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
