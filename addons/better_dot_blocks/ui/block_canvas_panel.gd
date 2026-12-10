@tool
class_name BetterDotBlocksCanvasPanel
extends PanelContainer
## Line-numbered Droplet block canvas with synchronized left gutter, positional drop slots, and target bar.

signal template_dropped(template_id: String, target_container_node_id: int, insertion_index: int)
signal block_relocation_requested(node_id: int, target_container_node_id: int, insertion_index: int)
signal socket_drop_requested(drag_payload: Dictionary, target_node_id: int, socket_index: int)
signal socket_value_changed(node_id: int, socket_index: int, updated_text: String)
signal container_target_toggled(node_id: int)
signal target_reset_requested()
signal block_selected(node_id: int)
signal block_selection_toggled(node_id: int)
## node_ids come from a selection box; empty when empty space was clicked.
signal box_selection_finished(node_ids: Array[int], is_additive: bool)
signal block_group_relocation_requested(node_ids: Array[int], target_container_node_id: int, insertion_index: int)
signal block_duplicate_requested(node_id: int)
signal variable_typing_requested(node_id: int, typing: String)
signal block_delete_requested(node_id: int)
signal block_clipboard_action_requested(node_id: int, action_id: int)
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
## The issue dot column sits left of the line numbers, like breakpoints in Godot's text editor.
const ISSUE_DOT_COLUMN_WIDTH_PIXELS: float = 14.0
const ISSUE_DOT_RADIUS_PIXELS: float = 4.5
const ISSUE_DOT_LEFT_INSET_PIXELS: float = 3.0
const ISSUE_HOVER_HALF_HEIGHT_FRACTION: float = 0.5
# The drag preview pins its top edge exactly on the chosen slot, so the bar must draw above it.
const DROP_HIGHLIGHT_Z_INDEX: int = 1

const MAXIMUM_SCROLL_SEARCH_SNAPSHOT_COUNT: int = 4096
const SNAPSHOT_KEY_LINE_NUMBER: String = "line_number"
const SNAPSHOT_KEY_GLOBAL_POSITION: String = "global_position"


class LineNumberGutter extends Control:
	var _markers: Array[BetterDotBlocksBlockWidget.LineNumberMarker] = []
	var _code_font: SystemFont = BetterDotBlocksBlockWidget.create_monospace_font()

	var _is_dark_theme: bool = false
	var _scale_fraction: float = 1.0
	var _error_line_numbers: Array[int] = []
	## Line number -> Array of BetterDotBlocksScriptErrorReport.ScriptIssue.
	var _issues_by_line_number: Dictionary = {}

	func set_issues_by_line_number(issues_by_line_number: Dictionary) -> void:
		_issues_by_line_number = issues_by_line_number
		queue_redraw()

	func get_issues_by_line_number() -> Dictionary:
		return _issues_by_line_number

	## Hovering a dot lists every error and warning on that line.
	func _get_tooltip(at_position: Vector2) -> String:
		var line_number: int = find_line_number_at(at_position.y)
		if not _issues_by_line_number.has(line_number):
			return ""
		var tooltip_lines: PackedStringArray = []
		for issue: BetterDotBlocksScriptErrorReport.ScriptIssue in _issues_by_line_number[line_number]:
			tooltip_lines.append(issue.format_for_tooltip())
		return "Line %d\n%s" % [line_number, "\n".join(tooltip_lines)]

	func find_line_number_at(local_vertical_pixels: float) -> int:
		var half_row_height_pixels: float = (
			_code_font.get_height(_resolve_font_size_pixels()) * ISSUE_HOVER_HALF_HEIGHT_FRACTION
		)
		for marker: BetterDotBlocksBlockWidget.LineNumberMarker in _markers:
			var local_center_pixels: float = marker.vertical_center_global_pixels - global_position.y
			if absf(local_center_pixels - local_vertical_pixels) <= half_row_height_pixels:
				return marker.line_number
		return BetterDotBlocksScriptErrorReport.NO_LINE_NUMBER

	func set_dark_theme(is_dark_theme: bool) -> void:
		_is_dark_theme = is_dark_theme
		queue_redraw()

	func set_error_line_numbers(error_line_numbers: Array[int]) -> void:
		if error_line_numbers == _error_line_numbers:
			return
		_error_line_numbers = error_line_numbers.duplicate()
		queue_redraw()

	func get_error_line_numbers() -> Array[int]:
		return _error_line_numbers

	func set_scale_fraction(scale_fraction: float) -> void:
		_scale_fraction = scale_fraction
		custom_minimum_size.x = BetterDotBlocksPaletteTheme.scale_pixels(
			float(BetterDotBlocksPaletteTheme.GUTTER_MINIMUM_WIDTH_PIXELS) + ISSUE_DOT_COLUMN_WIDTH_PIXELS,
			scale_fraction
		)
		queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(
			float(BetterDotBlocksPaletteTheme.GUTTER_MINIMUM_WIDTH_PIXELS) + ISSUE_DOT_COLUMN_WIDTH_PIXELS,
			0.0
		)
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		# PASS so dots can show tooltips; drops still bubble up to the canvas.
		mouse_filter = Control.MOUSE_FILTER_PASS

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
			if _issues_by_line_number.has(marker.line_number):
				_draw_issue_dot(marker.line_number, local_center_pixels)
			_draw_centered_line_label(str(marker.line_number), local_center_pixels)

	## Red when the line has any error, yellow when it only has warnings.
	func _draw_issue_dot(line_number: int, vertical_center_pixels: float) -> void:
		var has_error: bool = false
		for issue: BetterDotBlocksScriptErrorReport.ScriptIssue in _issues_by_line_number[line_number]:
			has_error = has_error or not issue.is_warning
		var dot_color: Color = (
			BetterDotBlocksPaletteTheme.resolve_error_accent_color(_is_dark_theme)
			if has_error
			else BetterDotBlocksPaletteTheme.resolve_warning_dot_color(_is_dark_theme)
		)
		var radius_pixels: float = ISSUE_DOT_RADIUS_PIXELS * _scale_fraction
		var center_point: Vector2 = Vector2(
			(ISSUE_DOT_LEFT_INSET_PIXELS * _scale_fraction) + radius_pixels,
			vertical_center_pixels
		)
		draw_circle(center_point, radius_pixels, dot_color)

	func _resolve_font_size_pixels() -> int:
		return BetterDotBlocksPaletteTheme.scale_integer_pixels(
			BetterDotBlocksPaletteTheme.CODE_FONT_SIZE_PIXELS,
			_scale_fraction
		)

	func _resolve_line_text_color(line_text: String) -> Color:
		if line_text.is_valid_int() and _error_line_numbers.has(line_text.to_int()):
			return BetterDotBlocksPaletteTheme.resolve_error_accent_color(_is_dark_theme)
		return BetterDotBlocksPaletteTheme.resolve_gutter_text_color(_is_dark_theme)

	func _draw_centered_line_label(
		line_text: String,
		vertical_center_pixels: float
	) -> void:
		var font_size_pixels: int = _resolve_font_size_pixels()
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
			_resolve_line_text_color(line_text)
		)


class DropHighlightOverlay extends Control:
	## Nullable while no drag hovers the canvas.
	var _active_slot: BetterDotBlocksDropSlotResolver.DropSlot = null
	var _scale_fraction: float = 1.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		z_index = DROP_HIGHLIGHT_Z_INDEX

	func show_slot(slot: BetterDotBlocksDropSlotResolver.DropSlot, scale_fraction: float) -> void:
		_active_slot = slot
		_scale_fraction = scale_fraction
		queue_redraw()

	func hide_slot() -> void:
		if _active_slot == null:
			return
		_active_slot = null
		queue_redraw()

	func get_active_slot() -> BetterDotBlocksDropSlotResolver.DropSlot:
		return _active_slot

	func _draw() -> void:
		if _active_slot == null:
			return
		var highlight_points: PackedVector2Array = (
			BetterDotBlocksPolygonGeometry.build_drop_highlight_polyline(
				_active_slot.anchor_global_pixels - global_position,
				_active_slot.bar_width_pixels,
				_scale_fraction
			)
		)
		var thickness_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
			BetterDotBlocksPaletteTheme.DROP_HIGHLIGHT_THICKNESS_PIXELS,
			_scale_fraction
		)
		draw_polyline(
			highlight_points,
			BetterDotBlocksPaletteTheme.DROP_HIGHLIGHT_BAR_COLOR,
			thickness_pixels,
			true
		)


class CanvasRootDropZone extends MarginContainer:
	## Bound by the canvas panel so empty canvas space resolves drops with the same slot logic.
	var drop_evaluator: Callable = Callable()
	var drop_performer: Callable = Callable()
	## Gets presses on empty canvas space (blocks accept their own), which start a selection box.
	var background_mouse_handler: Callable = Callable()

	func _gui_input(input_event: InputEvent) -> void:
		if not background_mouse_handler.is_valid() or not (input_event is InputEventMouse):
			return
		var global_point_pixels: Vector2 = get_global_transform() * (input_event as InputEventMouse).position
		if bool(background_mouse_handler.call(input_event, global_point_pixels)):
			accept_event()

	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_PASS
		var padding_pixels: int = BetterDotBlocksPaletteTheme.CANVAS_PADDING_PIXELS
		add_theme_constant_override("margin_left", padding_pixels)
		add_theme_constant_override("margin_right", padding_pixels)
		add_theme_constant_override("margin_top", padding_pixels)
		add_theme_constant_override("margin_bottom", padding_pixels)

	func _can_drop_data(at_position: Vector2, drag_data: Variant) -> bool:
		if not drop_evaluator.is_valid():
			return false
		return bool(drop_evaluator.call(get_global_transform() * at_position, drag_data))

	func _drop_data(at_position: Vector2, drag_data: Variant) -> void:
		if drop_performer.is_valid():
			drop_performer.call(get_global_transform() * at_position, drag_data)


class CanvasLayoutControls extends RefCounted:
	var status_button: Button = null
	var zoom_buttons: Array[Button] = []
	var zoom_percent_button: Button = null
	var scroll_area: ScrollContainer = null
	var gutter: LineNumberGutter = null
	var root_drop_zone: CanvasRootDropZone = null
	var block_stack: VBoxContainer = null
	var drop_highlight_overlay: DropHighlightOverlay = null
	var box_selection_overlay: BetterDotBlocksBoxSelectionOverlay = null
	var root_widgets: Array[BetterDotBlocksBlockWidget] = []
	## Lets a re-render keep the widgets of unchanged top-level blocks instead of rebuilding them.
	var render_signatures_by_root_widget: Dictionary = {}
	var error_display: BetterDotBlocksCanvasErrorDisplay = BetterDotBlocksCanvasErrorDisplay.new()


var _layout: CanvasLayoutControls = CanvasLayoutControls.new()
var _serializer: BetterDotBlocksGdscriptSerializer = BetterDotBlocksGdscriptSerializer.new()
var _is_nested_target_active: bool = false
var _is_dark_theme: bool = false
var _scale_fraction: float = 1.0
var _toolbar_scale_fraction: float = 1.0
var _last_root_blocks: Array[BetterDotBlocksNode] = []
var _last_selected_container_node_id: int = BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID
var _last_selected_node_id: int = BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID
var _last_multi_selected_flags_by_node_id: Dictionary = {}
## Layout resizes every block at once; one deferred gutter refresh covers them all, instead of
## a full marker walk per resized block (quadratic on large scripts).
var _is_gutter_refresh_queued: bool = false
## Bound by the workspace view: (node_id, is_single_block_drag) -> the ids that travel with a drag.
var drag_group_resolver: Callable = Callable()
var _node_finder: BetterDotBlocksTreeEditor = BetterDotBlocksTreeEditor.new()
var _drop_slot_resolver: BetterDotBlocksDropSlotResolver = BetterDotBlocksDropSlotResolver.new()
var _zoom_input_interpreter: BetterDotBlocksZoomInputInterpreter = BetterDotBlocksZoomInputInterpreter.new()


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	# Focusable so selecting a block can pull keyboard focus away from other editor docks.
	focus_mode = Control.FOCUS_CLICK
	_apply_canvas_surface_style()
	_build_canvas_layout()
	_update_target_status_strip(BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID)


func render_document_blocks(
	root_blocks: Array[BetterDotBlocksNode],
	selected_container_node_id: int,
	selected_node_id: int = BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID
) -> void:
	_last_root_blocks = root_blocks
	_last_selected_container_node_id = selected_container_node_id
	_last_selected_node_id = selected_node_id
	clear_drop_highlight()
	_serializer.assign_line_numbers_only(root_blocks)
	_update_target_status_strip(selected_container_node_id)
	if _layout.block_stack == null:
		return
	var reusable_widgets_by_signature: Dictionary = _collect_reusable_root_widgets()
	_layout.root_widgets.clear()
	var ordered_children: Array[Control] = []
	for block_node: BetterDotBlocksNode in root_blocks:
		if block_node.structure.is_blank_line:
			ordered_children.append(
				BetterDotBlocksBlockWidget.create_blank_line_spacer(_scale_fraction, block_node)
			)
			continue
		var block_widget: BetterDotBlocksBlockWidget = _take_or_create_root_widget(
			block_node,
			reusable_widgets_by_signature
		)
		_layout.root_widgets.append(block_widget)
		ordered_children.append(block_widget)
	_replace_block_stack_children(ordered_children)
	_apply_multi_selection_highlight()
	_schedule_gutter_refresh()


## Kept widgets stay in the tree and are only reordered: detaching them would send tree
## notifications through every nested control, which is most of a large script's render cost.
func _replace_block_stack_children(ordered_children: Array[Control]) -> void:
	var block_stack: VBoxContainer = _layout.block_stack
	var kept_children: Dictionary = {}
	for ordered_child: Control in ordered_children:
		kept_children[ordered_child] = true
	for existing_child: Node in block_stack.get_children():
		if kept_children.has(existing_child):
			continue
		block_stack.remove_child(existing_child)
		existing_child.queue_free()
	for child_index: int in ordered_children.size():
		var ordered_child: Control = ordered_children[child_index]
		if ordered_child.get_parent() == null:
			block_stack.add_child(ordered_child)
		block_stack.move_child(ordered_child, child_index)


## Large scripts are mostly untouched functions, so rebuilding only changed top-level blocks keeps
## each edit fast. Theme and scale are part of the signature, so a restyle still rebuilds everything.
func _take_or_create_root_widget(
	block_node: BetterDotBlocksNode,
	reusable_widgets_by_signature: Dictionary
) -> BetterDotBlocksBlockWidget:
	var render_signature: String = _compute_render_signature(block_node)
	if reusable_widgets_by_signature.has(render_signature):
		var reused_widget: BetterDotBlocksBlockWidget = reusable_widgets_by_signature[render_signature]
		reusable_widgets_by_signature.erase(render_signature)
		reused_widget.update_selected_node_highlight(
			_last_selected_node_id,
			_last_selected_container_node_id
		)
		_layout.render_signatures_by_root_widget[reused_widget] = render_signature
		return reused_widget
	var created_widget: BetterDotBlocksBlockWidget = _create_root_block_widget(
		block_node,
		_last_selected_container_node_id
	)
	_layout.render_signatures_by_root_widget[created_widget] = render_signature
	return created_widget


func _collect_reusable_root_widgets() -> Dictionary:
	var reusable_widgets_by_signature: Dictionary = {}
	for root_widget: BetterDotBlocksBlockWidget in _layout.root_widgets:
		if not is_instance_valid(root_widget) or root_widget.is_queued_for_deletion():
			continue
		var render_signature: String = str(_layout.render_signatures_by_root_widget.get(root_widget, ""))
		if render_signature.is_empty() or reusable_widgets_by_signature.has(render_signature):
			continue
		reusable_widgets_by_signature[render_signature] = root_widget
	_layout.render_signatures_by_root_widget.clear()
	return reusable_widgets_by_signature


func _compute_render_signature(block_node: BetterDotBlocksNode) -> String:
	var signature_parts: PackedStringArray = [str(_is_dark_theme), str(_scale_fraction)]
	BetterDotBlocksCanvasPanel.append_node_signature_parts(block_node, signature_parts)
	return "|".join(signature_parts)


## Object ids are included so a reparsed tree (new node objects) never reuses widgets bound to old ones.
static func append_node_signature_parts(
	block_node: BetterDotBlocksNode,
	signature_parts: PackedStringArray
) -> void:
	signature_parts.append(str(block_node.get_instance_id()))
	signature_parts.append(block_node.identity.template_id)
	signature_parts.append(block_node.identity.category_id)
	signature_parts.append(str(block_node.content.shape_kind) + ":" + str(block_node.content.value_kind))
	signature_parts.append(block_node.content.code_pattern)
	signature_parts.append(block_node.content.trailing_comment)
	signature_parts.append("\u001f".join(block_node.content.label_segments))
	signature_parts.append(str(block_node.structure.has_indent_body) + str(block_node.structure.is_blank_line))
	for socket_data: BetterDotBlocksSocketData in block_node.content.sockets:
		signature_parts.append("(" + socket_data.placeholder_text + "\u001f" + socket_data.current_text)
		if socket_data.has_nested_block():
			append_node_signature_parts(socket_data.nested_block, signature_parts)
		signature_parts.append(")")
	signature_parts.append("{")
	for child_block: BetterDotBlocksNode in block_node.structure.child_blocks:
		append_node_signature_parts(child_block, signature_parts)
	signature_parts.append("}")


func apply_visual_theme(is_dark_theme: bool, scale_fraction: float) -> void:
	_is_dark_theme = is_dark_theme
	_scale_fraction = maxf(0.5, scale_fraction)
	_apply_canvas_surface_style()
	_apply_zoom_bar_styles()
	_layout.error_display.apply_theme(_is_dark_theme, _toolbar_scale_fraction, _scale_fraction)
	if _layout.gutter != null:
		var gutter: LineNumberGutter = _layout.gutter
		gutter.set_dark_theme(is_dark_theme)
		gutter.set_scale_fraction(_scale_fraction)
	render_document_blocks(
		_last_root_blocks,
		_last_selected_container_node_id,
		_last_selected_node_id
	)


func update_multi_selection_highlight(selected_node_ids: Array[int]) -> void:
	_last_multi_selected_flags_by_node_id.clear()
	for node_id: int in selected_node_ids:
		_last_multi_selected_flags_by_node_id[node_id] = true
	_apply_multi_selection_highlight()


func _apply_multi_selection_highlight() -> void:
	for root_widget: BetterDotBlocksBlockWidget in _layout.root_widgets:
		if is_instance_valid(root_widget):
			root_widget.update_multi_selection_highlight(_last_multi_selected_flags_by_node_id)


func get_multi_selected_node_ids() -> Array[int]:
	var selected_node_ids: Array[int] = []
	selected_node_ids.assign(_last_multi_selected_flags_by_node_id.keys())
	return selected_node_ids


func resolve_drag_group_nodes(node_id: int, is_single_block_drag: bool) -> Array[BetterDotBlocksNode]:
	var group_nodes: Array[BetterDotBlocksNode] = []
	if not drag_group_resolver.is_valid():
		return group_nodes
	for group_node_id: int in drag_group_resolver.call(node_id, is_single_block_drag):
		var group_node: BetterDotBlocksNode = _node_finder.find_node_by_id(_last_root_blocks, group_node_id)
		if group_node != null:
			group_nodes.append(group_node)
	return group_nodes


func mark_drag_ghosts(node_ids: Array[int]) -> void:
	var ghost_flags_by_node_id: Dictionary = {}
	for node_id: int in node_ids:
		ghost_flags_by_node_id[node_id] = true
	for root_widget: BetterDotBlocksBlockWidget in _layout.root_widgets:
		if is_instance_valid(root_widget):
			root_widget.mark_drag_ghost_for_ids(ghost_flags_by_node_id)


## Line blocks whose row the box touches; the workspace view drops ones carried by another pick.
func collect_node_ids_in_box(selection_rect_global: Rect2) -> Array[int]:
	var touched_node_ids: Array[int] = []
	var pending_widgets: Array[BetterDotBlocksBlockWidget] = _layout.root_widgets.duplicate()
	while not pending_widgets.is_empty():
		var candidate_widget: BetterDotBlocksBlockWidget = pending_widgets.pop_back()
		if not is_instance_valid(candidate_widget):
			continue
		pending_widgets.append_array(candidate_widget.list_body_block_widgets())
		if candidate_widget.get_selection_hit_rect().intersects(selection_rect_global):
			touched_node_ids.append(candidate_widget.get_bound_node_id())
	return touched_node_ids


func _handle_box_selection_finished(selection_rect_global: Rect2, is_additive: bool) -> void:
	box_selection_finished.emit(collect_node_ids_in_box(selection_rect_global), is_additive)


func _handle_empty_space_clicked(is_additive: bool) -> void:
	if is_additive:
		return
	var no_node_ids: Array[int] = []
	box_selection_finished.emit(no_node_ids, false)


func get_box_selection_overlay() -> BetterDotBlocksBoxSelectionOverlay:
	return _layout.box_selection_overlay


func update_selection_highlight(selected_node_id: int) -> void:
	_last_selected_node_id = selected_node_id
	for root_widget: BetterDotBlocksBlockWidget in _layout.root_widgets:
		if is_instance_valid(root_widget):
			root_widget.update_selected_node_highlight(selected_node_id, _last_selected_container_node_id)


func evaluate_canvas_drop(global_cursor_point: Vector2, drag_data: Variant) -> bool:
	var drop_slot: BetterDotBlocksDropSlotResolver.DropSlot = _resolve_drop_slot(
		global_cursor_point,
		drag_data
	)
	if drop_slot == null:
		clear_drop_highlight()
		return false
	if _layout.drop_highlight_overlay != null:
		_layout.drop_highlight_overlay.show_slot(drop_slot, _scale_fraction)
	return true


func perform_canvas_drop(global_cursor_point: Vector2, drag_data: Variant) -> void:
	var drop_slot: BetterDotBlocksDropSlotResolver.DropSlot = _resolve_drop_slot(
		global_cursor_point,
		drag_data
	)
	clear_drop_highlight()
	if drop_slot == null:
		return
	if BetterDotBlocksBlockWidget.is_palette_template_drag_data(drag_data):
		var template_id: String = BetterDotBlocksBlockWidget.extract_dragged_template_id(drag_data)
		template_dropped.emit(template_id, drop_slot.container_node_id, drop_slot.insertion_index)
		return
	var group_node_ids: Array[int] = BetterDotBlocksBlockWidget.extract_dragged_group_node_ids(drag_data)
	if group_node_ids.size() > 1:
		block_group_relocation_requested.emit(group_node_ids, drop_slot.container_node_id, drop_slot.insertion_index)
		return
	var dragged_node_id: int = BetterDotBlocksBlockWidget.extract_dragged_node_id(drag_data)
	block_relocation_requested.emit(
		dragged_node_id,
		drop_slot.container_node_id,
		drop_slot.insertion_index
	)


func clear_drop_highlight() -> void:
	if _layout.drop_highlight_overlay != null:
		_layout.drop_highlight_overlay.hide_slot()


## Nullable: exposed so tests and tooling can see which slot the current drag would land in.
func get_highlighted_drop_slot() -> BetterDotBlocksDropSlotResolver.DropSlot:
	if _layout.drop_highlight_overlay == null:
		return null
	return _layout.drop_highlight_overlay.get_active_slot()


## Nullable when the payload is not a block drag or the canvas has nowhere to put it.
func _resolve_drop_slot(
	global_cursor_point: Vector2,
	drag_data: Variant
) -> BetterDotBlocksDropSlotResolver.DropSlot:
	if not BetterDotBlocksBlockWidget.is_any_block_drag_data(drag_data):
		return null
	if _layout.block_stack == null:
		return null
	var root_source: BetterDotBlocksDropSlotResolver.SlotListSource = (
		BetterDotBlocksDropSlotResolver.SlotListSource.new()
	)
	root_source.nodes = _last_root_blocks
	root_source.widgets = _layout.root_widgets
	root_source.first_slot_anchor_global_pixels = _layout.block_stack.global_position
	var dragged_node_id: int = BetterDotBlocksBlockWidget.extract_dragged_node_id(drag_data)
	_drop_slot_resolver.collect_slots(root_source, dragged_node_id, _scale_fraction)
	var grab_offset_pixels: Vector2 = BetterDotBlocksBlockWidget.extract_grab_offset_pixels(drag_data)
	return _drop_slot_resolver.find_nearest_slot(global_cursor_point - grab_offset_pixels)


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
	_layout.error_display.apply_theme(_is_dark_theme, _toolbar_scale_fraction, _scale_fraction)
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


## Nullable: the widget drawing node_id anywhere on the canvas.
func find_block_widget(node_id: int) -> BetterDotBlocksBlockWidget:
	for root_widget: BetterDotBlocksBlockWidget in _layout.root_widgets:
		if not is_instance_valid(root_widget):
			continue
		var found_widget: BetterDotBlocksBlockWidget = root_widget.find_widget_for_node_id(node_id)
		if found_widget != null:
			return found_widget
	return null


## Keyboard navigation can step past the visible area, so the newly selected block is scrolled in.
func scroll_block_into_view(node_id: int) -> void:
	var block_widget: BetterDotBlocksBlockWidget = find_block_widget(node_id)
	if _layout.scroll_area == null or block_widget == null:
		return
	_layout.scroll_area.ensure_control_visible(block_widget)


func collect_visible_transition_snapshots(maximum_snapshot_count: int) -> Array[Dictionary]:
	var snapshots: Array[Dictionary] = []
	if _layout.scroll_area == null:
		return snapshots
	var visible_bounds_global: Rect2 = _layout.scroll_area.get_global_rect()
	for root_widget: BetterDotBlocksBlockWidget in _layout.root_widgets:
		if is_instance_valid(root_widget):
			root_widget.collect_transition_snapshots(snapshots, visible_bounds_global, true, maximum_snapshot_count)
	return snapshots


## Scrolls so the block owning line_number (or the next block after it) sits at the top of the canvas.
func scroll_to_line_number(line_number: int) -> void:
	if _layout.scroll_area == null:
		return
	var all_snapshots: Array[Dictionary] = []
	for root_widget: BetterDotBlocksBlockWidget in _layout.root_widgets:
		if is_instance_valid(root_widget):
			root_widget.collect_transition_snapshots(all_snapshots, Rect2(), false, MAXIMUM_SCROLL_SEARCH_SNAPSHOT_COUNT)
	var target_snapshot: Dictionary = _find_first_snapshot_at_or_after_line(all_snapshots, line_number)
	if target_snapshot.is_empty():
		return
	var target_global_position: Vector2 = target_snapshot.get(SNAPSHOT_KEY_GLOBAL_POSITION, Vector2.ZERO)
	var scroll_area: ScrollContainer = _layout.scroll_area
	var scroll_delta_pixels: float = (
		target_global_position.y
		- scroll_area.global_position.y
		- float(BetterDotBlocksPaletteTheme.CANVAS_PADDING_PIXELS)
	)
	scroll_area.scroll_vertical = maxi(0, scroll_area.scroll_vertical + int(roundf(scroll_delta_pixels)))


func get_gutter_global_rect() -> Rect2:
	if _layout.gutter == null:
		return Rect2()
	return _layout.gutter.get_global_rect()


static func _find_first_snapshot_at_or_after_line(
	snapshots: Array[Dictionary],
	line_number: int
) -> Dictionary:
	for snapshot_entry: Dictionary in snapshots:
		if int(snapshot_entry.get(SNAPSHOT_KEY_LINE_NUMBER, 0)) >= line_number:
			return snapshot_entry
	return {}


func _notification(what_notification: int) -> void:
	if what_notification == NOTIFICATION_DRAG_END:
		clear_drop_highlight()


func _can_drop_data(at_position: Vector2, drag_data: Variant) -> bool:
	return evaluate_canvas_drop(get_global_transform() * at_position, drag_data)


func _drop_data(at_position: Vector2, drag_data: Variant) -> void:
	perform_canvas_drop(get_global_transform() * at_position, drag_data)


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
	_layout.error_display.build_status_controls(status_row)
	_layout.error_display.error_strip_pressed.connect(_handle_error_strip_pressed)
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

	var drop_highlight_overlay: DropHighlightOverlay = DropHighlightOverlay.new()
	add_child(drop_highlight_overlay)
	_layout.drop_highlight_overlay = drop_highlight_overlay

	var box_selection_overlay: BetterDotBlocksBoxSelectionOverlay = BetterDotBlocksBoxSelectionOverlay.new()
	box_selection_overlay.box_selection_finished.connect(_handle_box_selection_finished)
	box_selection_overlay.empty_space_clicked.connect(_handle_empty_space_clicked)
	add_child(box_selection_overlay)
	_layout.box_selection_overlay = box_selection_overlay
	_layout.root_drop_zone.background_mouse_handler = box_selection_overlay.handle_background_mouse_event


func _populate_editor_columns(editor_columns: HBoxContainer) -> void:
	var gutter: LineNumberGutter = LineNumberGutter.new()
	editor_columns.add_child(gutter)
	_layout.gutter = gutter

	var root_drop_zone: CanvasRootDropZone = CanvasRootDropZone.new()
	root_drop_zone.drop_evaluator = evaluate_canvas_drop
	root_drop_zone.drop_performer = perform_canvas_drop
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
	block_stack.sort_children.connect(_queue_gutter_refresh)
	root_drop_zone.add_child(block_stack)
	_layout.block_stack = block_stack
	_layout.error_display.attach_overlay(root_drop_zone)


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
		_scale_fraction,
		_last_selected_node_id
	)
	block_widget.bind_canvas_drop_delegate(self)
	block_widget.socket_edited.connect(_handle_widget_socket_edited)
	block_widget.item_dropped_into_socket.connect(_handle_widget_socket_item_dropped)
	block_widget.container_target_toggled.connect(_handle_widget_target_toggled)
	block_widget.block_selected.connect(_handle_widget_block_selected)
	block_widget.block_selection_toggled.connect(block_selection_toggled.emit)
	block_widget.duplicate_requested.connect(_handle_widget_duplicate_requested)
	block_widget.delete_requested.connect(_handle_widget_delete_requested)
	block_widget.clipboard_action_requested.connect(block_clipboard_action_requested.emit)
	block_widget.variable_typing_requested.connect(variable_typing_requested.emit)
	block_widget.resized.connect(_queue_gutter_refresh)
	return block_widget


func _schedule_gutter_refresh() -> void:
	_refresh_gutter_markers()
	_queue_gutter_refresh()


func _queue_gutter_refresh() -> void:
	if _is_gutter_refresh_queued or not is_inside_tree():
		return
	_is_gutter_refresh_queued = true
	_run_queued_gutter_refresh.call_deferred()


func _run_queued_gutter_refresh() -> void:
	_is_gutter_refresh_queued = false
	_refresh_gutter_markers()


func _refresh_gutter_markers() -> void:
	if _layout.gutter == null:
		return
	var collected_markers: Array[BetterDotBlocksBlockWidget.LineNumberMarker] = []
	for root_widget: BetterDotBlocksBlockWidget in _layout.root_widgets:
		if not is_instance_valid(root_widget):
			continue
		root_widget.collect_line_markers(collected_markers)
	if _layout.block_stack != null:
		for stack_child: Node in _layout.block_stack.get_children():
			if stack_child is BetterDotBlocksBlankLineSpacer:
				(stack_child as BetterDotBlocksBlankLineSpacer).collect_line_marker(collected_markers)
	var gutter: LineNumberGutter = _layout.gutter
	gutter.set_line_markers(collected_markers)
	_refresh_error_highlight()


func _refresh_error_highlight() -> void:
	var error_display: BetterDotBlocksCanvasErrorDisplay = _layout.error_display
	error_display.refresh_highlight(_layout.root_widgets)
	if _layout.gutter == null:
		return
	var gutter_error_line_numbers: Array[int] = error_display.get_highlighted_block_line_numbers().duplicate()
	if error_display.get_report().has_errors():
		gutter_error_line_numbers.append_array(error_display.get_report().collect_highlight_line_numbers())
	_layout.gutter.set_error_line_numbers(gutter_error_line_numbers)
	_layout.gutter.set_issues_by_line_number(error_display.get_report().collect_issues_by_line_number())


## Shows Godot's latest validation result; an empty report clears the strip and outlines.
func display_script_error_report(report: BetterDotBlocksScriptErrorReport) -> void:
	_layout.error_display.set_report(report)
	_refresh_error_highlight()


func get_error_display() -> BetterDotBlocksCanvasErrorDisplay:
	return _layout.error_display


func get_gutter_issues_by_line_number() -> Dictionary:
	if _layout.gutter == null:
		return {}
	return _layout.gutter.get_issues_by_line_number()


func get_gutter_tooltip_at_line(line_number: int) -> String:
	if _layout.gutter == null:
		return ""
	for marker: BetterDotBlocksBlockWidget.LineNumberMarker in _layout.gutter._markers:
		if marker.line_number == line_number:
			var local_point: Vector2 = Vector2(1.0, marker.vertical_center_global_pixels - _layout.gutter.global_position.y)
			return _layout.gutter._get_tooltip(local_point)
	return ""


func get_gutter_error_line_numbers() -> Array[int]:
	if _layout.gutter == null:
		return []
	return _layout.gutter.get_error_line_numbers()


func _handle_error_strip_pressed(_error_line_number: int) -> void:
	scroll_to_line_number(_layout.error_display.resolve_primary_block_line_number(_layout.root_widgets))


func _handle_status_strip_pressed() -> void:
	if _is_nested_target_active:
		target_reset_requested.emit()


func _handle_widget_socket_edited(node_id: int, socket_index: int, updated_text: String) -> void:
	socket_value_changed.emit(node_id, socket_index, updated_text)


func _handle_widget_target_toggled(node_id: int) -> void:
	container_target_toggled.emit(node_id)


func _handle_widget_socket_item_dropped(
	drag_payload: Dictionary,
	target_node_id: int,
	socket_index: int
) -> void:
	socket_drop_requested.emit(drag_payload, target_node_id, socket_index)


func _handle_widget_block_selected(node_id: int) -> void:
	block_selected.emit(node_id)


func _handle_widget_duplicate_requested(node_id: int) -> void:
	block_duplicate_requested.emit(node_id)


func _handle_widget_delete_requested(node_id: int) -> void:
	block_delete_requested.emit(node_id)
