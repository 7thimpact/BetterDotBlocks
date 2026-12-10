extends RefCounted
## Drag-and-drop checks (issue #2) driven through real mouse events on a mounted workspace view.

const DRAG_STEP_COUNT: int = 8
const DRAG_START_NUDGE_PIXELS: Vector2 = Vector2(0.0, 14.0)
const GRAB_INSET_PIXELS: Vector2 = Vector2(6.0, 6.0)
const BELOW_CONTENT_OFFSET_PIXELS: float = 60.0
const VIEWPORT_SIZE_PIXELS: Vector2i = Vector2i(1280, 720)
const SETTLE_FRAME_COUNT: int = 2
var _bounce_preset_template_id: String = BetterDotBlocksYamlParser.build_template_id("motion_node2d", "if on edge, bounce")
var _if_else_preset_template_id: String = BetterDotBlocksYamlParser.build_template_id("control_node2d", "if () then () else ()")

const SAMPLE_SOURCE_LINES: Array[String] = [
	"extends Node2D",
	"",
	"func _ready() -> void:",
	"\tprint(\"first\")",
	"\tprint(\"second\")",
	"",
	"func _process(delta: float) -> void:",
	"\tpass",
]


class MountedWorkspace extends RefCounted:
	var view: BetterDotBlocksWorkspaceView = null
	var workspace: BetterDotBlocksWorkspaceState = null
	var catalog: BetterDotBlocksPaletteCatalog = null
	var adapter: BetterDotBlocksGdscriptAdapter = BetterDotBlocksGdscriptAdapter.new()
	var blocks_modified_count: int = 0

	func serialize() -> String:
		return adapter.serialize_blocks_into_source(workspace.document.root_blocks)

	func count_blocks_modified() -> void:
		blocks_modified_count += 1


var _scene_tree: SceneTree = null
var _assert_true: Callable = Callable()
var _assert_equals: Callable = Callable()


func run_checks(scene_tree: SceneTree, assert_true: Callable, assert_equals: Callable) -> void:
	_scene_tree = scene_tree
	_assert_true = assert_true
	_assert_equals = assert_equals
	_scene_tree.root.size = VIEWPORT_SIZE_PIXELS
	await _check_palette_drop_onto_empty_canvas_area()
	await _check_palette_drop_between_body_lines()
	await _check_reorder_block_above_sibling()
	await _check_move_block_out_of_function()
	await _check_move_block_into_other_function_body()
	await _check_value_block_drop_into_socket()
	await _check_compound_block_over_socket_falls_back_to_line_drop()
	await _check_statement_block_over_socket_falls_back_to_line_drop()
	_check_socket_expression_rules()
	await _check_drag_onto_palette_deletes_block()
	await _check_block_never_drops_into_own_body()
	await _check_highlight_bar_tracks_hover()
	await _check_context_menu_actions_reach_tree_editor()
	await _check_multiline_preset_drop_keeps_nested_indentation()
	await _check_if_else_preset_click_adds_companion_else()


func _check_palette_drop_onto_empty_canvas_area() -> void:
	var mounted: MountedWorkspace = await _mount_sample_workspace()
	var print_preview: BetterDotBlocksBlockWidget = _find_palette_preview(
		mounted,
		BetterDotBlocksPaletteCatalog.TEMPLATE_PRINT
	)
	var canvas_bottom_pixels: float = _find_lowest_root_widget_bottom(mounted)
	var drop_point: Vector2 = Vector2(
		mounted.view.get_canvas_panel().get_global_rect().position.x + 120.0,
		canvas_bottom_pixels + BELOW_CONTENT_OFFSET_PIXELS
	)
	await _drag_with_mouse(print_preview.global_position + GRAB_INSET_PIXELS, drop_point)
	_assert_with_source(
		mounted,
		mounted.serialize().ends_with("\tpass\nprint(\"hello\")"),
		"Palette block dropped on empty canvas space appends at top level (issue #2)"
	)
	_assert_equals.call(
		mounted.blocks_modified_count,
		1,
		"A canvas drop emits blocks_modified once so the script text is resynced"
	)
	_unmount(mounted)


func _check_palette_drop_between_body_lines() -> void:
	var mounted: MountedWorkspace = await _mount_sample_workspace()
	var print_preview: BetterDotBlocksBlockWidget = _find_palette_preview(
		mounted,
		BetterDotBlocksPaletteCatalog.TEMPLATE_PRINT
	)
	var first_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "print(\"first\")")
	var drop_top_left: Vector2 = first_widget.global_position + Vector2(0.0, first_widget.size.y)
	await _drag_with_mouse(
		print_preview.global_position + GRAB_INSET_PIXELS,
		drop_top_left + GRAB_INSET_PIXELS
	)
	_assert_source_contains(
		mounted,
		"func _ready() -> void:\n\tprint(\"first\")\n\tprint(\"hello\")\n\tprint(\"second\")",
		"Palette block dropped between two body lines lands at that position inside the func"
	)
	_unmount(mounted)


func _check_reorder_block_above_sibling() -> void:
	var mounted: MountedWorkspace = await _mount_sample_workspace()
	var first_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "print(\"first\")")
	var second_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "print(\"second\")")
	await _drag_with_mouse(
		second_widget.global_position + GRAB_INSET_PIXELS,
		first_widget.global_position + GRAB_INSET_PIXELS
	)
	_assert_source_contains(
		mounted,
		"func _ready() -> void:\n\tprint(\"second\")\n\tprint(\"first\")\n",
		"Dragging a canvas block above its sibling reorders the lines"
	)
	_unmount(mounted)


func _check_move_block_out_of_function() -> void:
	var mounted: MountedWorkspace = await _mount_sample_workspace()
	var ready_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "func _ready() -> void:")
	var first_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "print(\"first\")")
	var drop_top_left: Vector2 = ready_widget.global_position + Vector2(0.0, ready_widget.size.y)
	_set_single_block_modifier_held(true)
	await _drag_with_mouse(
		first_widget.global_position + GRAB_INSET_PIXELS,
		drop_top_left + GRAB_INSET_PIXELS
	)
	_set_single_block_modifier_held(false)
	_assert_source_contains(
		mounted,
		"func _ready() -> void:\n\tprint(\"second\")\nprint(\"first\")\n\nfunc _process",
		"Ctrl/Cmd-dragging a body block out past the C-block tongue un-nests only that block"
	)
	_unmount(mounted)


func _check_move_block_into_other_function_body() -> void:
	var mounted: MountedWorkspace = await _mount_sample_workspace()
	var process_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(
		mounted,
		"func _process(delta: float) -> void:"
	)
	var first_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "print(\"first\")")
	var drop_top_left: Vector2 = Vector2(
		process_widget.get_indent_slot_left_global_pixels(),
		process_widget.get_header_bottom_global_pixels()
	)
	await _drag_with_mouse(
		first_widget.global_position + GRAB_INSET_PIXELS,
		drop_top_left + GRAB_INSET_PIXELS
	)
	_assert_with_source(
		mounted,
		mounted.serialize().ends_with("func _process(delta: float) -> void:\n\tprint(\"first\")\n\tprint(\"second\")"),
		"Dropping into a C-block body nests the dragged block with the stack below it, replacing the placeholder pass"
	)
	_unmount(mounted)


func _check_value_block_drop_into_socket() -> void:
	var mounted: MountedWorkspace = await _mount_sample_workspace()
	var add_template: BetterDotBlocksTemplate = mounted.catalog.find_template_by_id(
		BetterDotBlocksPaletteCatalog.TEMPLATE_ADD
	)
	mounted.view.get_category_header().category_selected.emit(add_template.identity.category_id)
	await _settle_frames()
	var add_preview: BetterDotBlocksBlockWidget = _find_palette_preview(
		mounted,
		BetterDotBlocksPaletteCatalog.TEMPLATE_ADD
	)
	var second_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "print(\"second\")")
	var socket_input: LineEdit = _find_first_socket(second_widget)
	await _drag_with_mouse(
		add_preview.global_position + Vector2(2.0, 2.0),
		socket_input.get_global_rect().get_center()
	)
	_assert_source_contains(
		mounted,
		"\tprint(1 + 1)\n",
		"Dropping a value block onto a socket fills the socket with its expression"
	)
	_unmount(mounted)


func _check_compound_block_over_socket_falls_back_to_line_drop() -> void:
	var mounted: MountedWorkspace = await _mount_sample_workspace()
	var process_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(
		mounted,
		"func _process(delta: float) -> void:"
	)
	var first_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "print(\"first\")")
	var socket_input: LineEdit = _find_first_socket(first_widget)
	var socket_center: Vector2 = socket_input.get_global_rect().get_center()
	var grab_point: Vector2 = process_widget.global_position + GRAB_INSET_PIXELS
	var canvas_panel: BetterDotBlocksCanvasPanel = mounted.view.get_canvas_panel()
	var drag_payload: Variant = process_widget._get_drag_data(GRAB_INSET_PIXELS)
	_assert_true.call(
		socket_input._can_drop_data(socket_center - socket_input.global_position, drag_payload),
		"A C-block hovering a socket is still accepted as a line drop instead of being blocked"
	)
	_assert_true.call(
		canvas_panel.get_highlighted_drop_slot() != null,
		"Hovering a socket with a C-block shows the line insertion bar"
	)
	await _drag_with_mouse(grab_point, socket_center)
	_assert_true.call(
		not mounted.serialize().contains("print(func"),
		"A C-block is never serialized into a socket expression"
	)
	_unmount(mounted)


func _check_statement_block_over_socket_falls_back_to_line_drop() -> void:
	var mounted: MountedWorkspace = await _mount_sample_workspace()
	var variable_template: BetterDotBlocksTemplate = mounted.catalog.find_template_by_id(
		BetterDotBlocksPaletteCatalog.TEMPLATE_VAR_DECLARE
	)
	mounted.view.get_category_header().category_selected.emit(variable_template.identity.category_id)
	await _settle_frames()
	var variable_preview: BetterDotBlocksBlockWidget = _find_palette_preview(
		mounted,
		BetterDotBlocksPaletteCatalog.TEMPLATE_VAR_DECLARE
	)
	var second_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "print(\"second\")")
	var socket_input: LineEdit = _find_first_socket(second_widget)
	await _drag_with_mouse(
		variable_preview.global_position + Vector2(2.0, 2.0),
		socket_input.get_global_rect().get_center()
	)
	var variable_code: String = BetterDotBlocksTreeEditor.format_template_code(variable_template)
	_assert_source_contains(
		mounted,
		"\tprint(\"second\")\n",
		"A declaration dropped over a socket leaves the socket untouched"
	)
	_assert_source_contains(
		mounted,
		"\t" + variable_code + "\n",
		"A declaration dropped over a socket is inserted as its own line instead"
	)
	_unmount(mounted)


func _check_socket_expression_rules() -> void:
	var expression_samples: Array[String] = ["first + second", "is_on_floor()", "\"a = b\"", "x == 2"]
	var statement_samples: Array[String] = ["var speed = 10", "speed += 1", "health = 3", "return", "# note"]
	var accepted_count: int = 0
	for expression_sample: String in expression_samples:
		if BetterDotBlocksTreeEditor.can_serve_as_socket_expression(expression_sample):
			accepted_count += 1
	for statement_sample: String in statement_samples:
		if BetterDotBlocksTreeEditor.can_serve_as_socket_expression(statement_sample):
			accepted_count -= 1
	_assert_equals.call(
		accepted_count,
		expression_samples.size(),
		"Only expression-shaped code may fill a socket (declarations, assignments, returns are refused)"
	)


func _check_drag_onto_palette_deletes_block() -> void:
	var mounted: MountedWorkspace = await _mount_sample_workspace()
	var first_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "print(\"first\")")
	var palette_center: Vector2 = mounted.view.get_palette_drawer().get_global_rect().get_center()
	_set_single_block_modifier_held(true)
	await _drag_with_mouse(first_widget.global_position + GRAB_INSET_PIXELS, palette_center)
	_set_single_block_modifier_held(false)
	_assert_source_contains(
		mounted,
		"func _ready() -> void:\n\tprint(\"second\")\n",
		"Dragging a canvas block onto the palette deletes it"
	)
	_assert_true.call(
		not mounted.serialize().contains("first"),
		"Deleted block no longer appears in the serialized script"
	)
	_unmount(mounted)


func _check_block_never_drops_into_own_body() -> void:
	var mounted: MountedWorkspace = await _mount_sample_workspace()
	var ready_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "func _ready() -> void:")
	var second_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "print(\"second\")")
	var ready_node_id: int = ready_widget.get_node_id()
	# Widgets are rebuilt after every drop, so ids are captured before any drag happens.
	var second_node_id: int = second_widget.get_node_id()
	var drag_payload: Variant = ready_widget._get_drag_data(GRAB_INSET_PIXELS)
	var hover_point: Vector2 = second_widget.global_position + GRAB_INSET_PIXELS
	var canvas_panel: BetterDotBlocksCanvasPanel = mounted.view.get_canvas_panel()
	second_widget._can_drop_data(hover_point - second_widget.global_position, drag_payload)
	var hovered_slot: BetterDotBlocksDropSlotResolver.DropSlot = canvas_panel.get_highlighted_drop_slot()
	_assert_true.call(
		hovered_slot != null and hovered_slot.container_node_id != ready_node_id,
		"A C-block hovering its own body is offered a slot outside itself only"
	)
	await _drag_with_mouse(ready_widget.global_position + GRAB_INSET_PIXELS, hover_point)
	_assert_source_contains(
		mounted,
		"func _ready() -> void:\n\tprint(\"first\")\n\tprint(\"second\")",
		"Dropping a C-block onto its own descendant never nests it inside itself"
	)
	var tree_editor: BetterDotBlocksTreeEditor = BetterDotBlocksTreeEditor.new()
	_assert_true.call(
		not tree_editor.relocate_existing_node(mounted.workspace, ready_node_id, ready_node_id, 0),
		"Tree editor refuses to relocate a block into itself"
	)
	_assert_true.call(
		not tree_editor.relocate_existing_node(mounted.workspace, ready_node_id, second_node_id, 0),
		"Tree editor refuses to relocate a block into its own descendant"
	)
	_unmount(mounted)


func _check_highlight_bar_tracks_hover() -> void:
	var mounted: MountedWorkspace = await _mount_sample_workspace()
	var first_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "print(\"first\")")
	var ready_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "func _ready() -> void:")
	var print_preview: BetterDotBlocksBlockWidget = _find_palette_preview(
		mounted,
		BetterDotBlocksPaletteCatalog.TEMPLATE_PRINT
	)
	var drag_payload: Variant = print_preview._get_drag_data(GRAB_INSET_PIXELS)
	var hover_point: Vector2 = (
		first_widget.global_position + Vector2(0.0, first_widget.size.y) + GRAB_INSET_PIXELS
	)
	var canvas_panel: BetterDotBlocksCanvasPanel = mounted.view.get_canvas_panel()
	canvas_panel.evaluate_canvas_drop(hover_point, drag_payload)
	var hovered_slot: BetterDotBlocksDropSlotResolver.DropSlot = canvas_panel.get_highlighted_drop_slot()
	_assert_true.call(
		hovered_slot != null
		and hovered_slot.container_node_id == ready_widget.get_node_id()
		and hovered_slot.insertion_index == 1,
		"Hovering below the first body line highlights slot 1 inside the func"
	)
	canvas_panel.notification(Control.NOTIFICATION_DRAG_END)
	_assert_true.call(
		canvas_panel.get_highlighted_drop_slot() == null,
		"The insertion highlight clears when the drag ends"
	)
	_unmount(mounted)


func _check_context_menu_actions_reach_tree_editor() -> void:
	var mounted: MountedWorkspace = await _mount_sample_workspace()
	var first_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "print(\"first\")")
	first_widget._handle_context_action_selected(BetterDotBlocksBlockWidget.CONTEXT_ACTION_DUPLICATE_ID)
	_assert_source_contains(
		mounted,
		"\tprint(\"first\")\n\tprint(\"first\")\n\tprint(\"second\")",
		"Context menu Duplicate inserts a copy right after the block"
	)
	await _settle_frames()
	var second_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "print(\"second\")")
	second_widget._handle_context_action_selected(BetterDotBlocksBlockWidget.CONTEXT_ACTION_DELETE_ID)
	_assert_true.call(
		not mounted.serialize().contains("second"),
		"Context menu Delete removes the block"
	)
	_unmount(mounted)


func _check_multiline_preset_drop_keeps_nested_indentation() -> void:
	var mounted: MountedWorkspace = await _mount_sample_workspace()
	var bounce_template: BetterDotBlocksTemplate = mounted.catalog.find_template_by_id(
		_bounce_preset_template_id
	)
	mounted.view.get_category_header().category_selected.emit(bounce_template.identity.category_id)
	await _settle_frames()
	var bounce_preview: BetterDotBlocksBlockWidget = _find_palette_preview(
		mounted,
		_bounce_preset_template_id
	)
	var second_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "print(\"second\")")
	var drop_top_left: Vector2 = second_widget.global_position + Vector2(0.0, second_widget.size.y)
	await _drag_with_mouse(
		bounce_preview.global_position + GRAB_INSET_PIXELS,
		drop_top_left + GRAB_INSET_PIXELS
	)
	var expected_lines: PackedStringArray = []
	for expansion_line: String in bounce_template.format.multiline_expansion_source.split("\n"):
		expected_lines.append("\t" + expansion_line)
	_assert_source_contains(
		mounted,
		"\tprint(\"second\")\n" + "\n".join(expected_lines) + "\n\nfunc _process",
		"A multi-line preset dropped into a func body keeps every line at the right indent"
	)
	_unmount(mounted)


func _check_if_else_preset_click_adds_companion_else() -> void:
	var mounted: MountedWorkspace = await _mount_sample_workspace()
	var if_else_template: BetterDotBlocksTemplate = mounted.catalog.find_template_by_id(
		_if_else_preset_template_id
	)
	mounted.view.get_category_header().category_selected.emit(if_else_template.identity.category_id)
	await _settle_frames()
	var if_else_preview: BetterDotBlocksBlockWidget = _find_palette_preview(
		mounted,
		_if_else_preset_template_id
	)
	if_else_preview.palette_template_clicked.emit(_if_else_preset_template_id)
	var if_header_code: String = BetterDotBlocksTreeEditor.format_template_code(if_else_template)
	_assert_true.call(
		mounted.serialize().ends_with("\tpass\n" + if_header_code + "\n\tpass\nelse:\n\tpass"),
		"Clicking the if/then/else preset inserts its companion else: block"
	)
	_unmount(mounted)


func _mount_sample_workspace() -> MountedWorkspace:
	var mounted: MountedWorkspace = MountedWorkspace.new()
	mounted.catalog = BetterDotBlocksPaletteCatalog.new()
	mounted.workspace = BetterDotBlocksWorkspaceState.new()
	mounted.catalog.populate_workspace_palette(mounted.workspace)
	var parsed_blocks: Array[BetterDotBlocksNode] = mounted.adapter.parse_source_into_blocks(
		"\n".join(SAMPLE_SOURCE_LINES),
		mounted.catalog
	)
	mounted.workspace.reset_document_blocks(parsed_blocks, mounted.adapter.get_last_highest_node_id())
	mounted.workspace.document.detected_extends_class = "Node2D"
	mounted.view = BetterDotBlocksWorkspaceView.new()
	mounted.view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scene_tree.root.add_child(mounted.view)
	mounted.view.initialize_workspace(mounted.workspace, mounted.catalog)
	mounted.view.blocks_modified.connect(mounted.count_blocks_modified)
	await _settle_frames()
	return mounted


func _unmount(mounted: MountedWorkspace) -> void:
	mounted.view.free()


func _settle_frames() -> void:
	for _frame_index: int in range(SETTLE_FRAME_COUNT):
		await _scene_tree.process_frame


# Real press/motion/release events exercise Godot's own drag detection, drop-target bubbling and
# mouse filters instead of calling the drag virtuals directly.
func _drag_with_mouse(start_point: Vector2, end_point: Vector2) -> void:
	_push_left_button(start_point, true)
	await _scene_tree.process_frame
	var previous_point: Vector2 = start_point
	var nudged_start: Vector2 = start_point + DRAG_START_NUDGE_PIXELS
	for step_index: int in range(DRAG_STEP_COUNT + 1):
		var step_fraction: float = float(step_index) / float(DRAG_STEP_COUNT)
		var motion_point: Vector2 = nudged_start.lerp(end_point, step_fraction)
		_push_motion(motion_point, motion_point - previous_point)
		previous_point = motion_point
		await _scene_tree.process_frame
	_push_left_button(end_point, false)
	await _settle_frames()


## Input.is_key_pressed only sees keys sent through Input, not Viewport.push_input.
func _set_single_block_modifier_held(is_held: bool) -> void:
	var key_event: InputEventKey = InputEventKey.new()
	key_event.keycode = KEY_CTRL
	key_event.physical_keycode = KEY_CTRL
	key_event.pressed = is_held
	Input.parse_input_event(key_event)


func _push_left_button(point: Vector2, is_pressed: bool) -> void:
	var button_event: InputEventMouseButton = InputEventMouseButton.new()
	button_event.button_index = MOUSE_BUTTON_LEFT
	button_event.pressed = is_pressed
	button_event.button_mask = MOUSE_BUTTON_MASK_LEFT if is_pressed else 0
	button_event.position = point
	button_event.global_position = point
	_scene_tree.root.push_input(button_event)


func _push_motion(point: Vector2, relative_pixels: Vector2) -> void:
	var motion_event: InputEventMouseMotion = InputEventMouseMotion.new()
	motion_event.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion_event.position = point
	motion_event.global_position = point
	motion_event.relative = relative_pixels
	_scene_tree.root.push_input(motion_event)


func _assert_source_contains(
	mounted: MountedWorkspace,
	expected_fragment: String,
	description: String
) -> void:
	_assert_with_source(mounted, mounted.serialize().contains(expected_fragment), description)


func _assert_with_source(mounted: MountedWorkspace, condition: bool, description: String) -> void:
	_assert_true.call(condition, description)
	if not condition:
		printerr("    serialized source: ", mounted.serialize().c_escape())


func _find_palette_preview(mounted: MountedWorkspace, template_id: String) -> BetterDotBlocksBlockWidget:
	var previews: Array[BetterDotBlocksBlockWidget] = []
	_collect_block_widgets(mounted.view.get_palette_drawer(), previews)
	for preview: BetterDotBlocksBlockWidget in previews:
		var drag_payload: Variant = preview._get_drag_data(Vector2.ZERO)
		if BetterDotBlocksBlockWidget.extract_dragged_template_id(drag_payload) == template_id:
			return preview
	return null


func _find_canvas_widget(mounted: MountedWorkspace, block_code: String) -> BetterDotBlocksBlockWidget:
	var canvas_widgets: Array[BetterDotBlocksBlockWidget] = []
	_collect_block_widgets(mounted.view.get_canvas_panel(), canvas_widgets)
	for canvas_widget: BetterDotBlocksBlockWidget in canvas_widgets:
		var bound_node: BetterDotBlocksNode = canvas_widget.get_bound_node()
		if bound_node == null:
			continue
		if BetterDotBlocksGdscriptSerializer.format_block_code(bound_node) == block_code:
			return canvas_widget
	return null


func _find_lowest_root_widget_bottom(mounted: MountedWorkspace) -> float:
	var lowest_bottom_pixels: float = 0.0
	for root_widget: BetterDotBlocksBlockWidget in mounted.view.get_canvas_panel().get_root_block_widgets():
		lowest_bottom_pixels = maxf(lowest_bottom_pixels, root_widget.get_global_rect().end.y)
	return lowest_bottom_pixels


func _find_first_socket(block_widget: BetterDotBlocksBlockWidget) -> LineEdit:
	for descendant: Node in block_widget.find_children("*", "LineEdit", true, false):
		return descendant as LineEdit
	return null


func _collect_block_widgets(search_root: Node, collected: Array[BetterDotBlocksBlockWidget]) -> void:
	for child_node: Node in search_root.get_children():
		if child_node is BetterDotBlocksBlockWidget:
			collected.append(child_node as BetterDotBlocksBlockWidget)
		_collect_block_widgets(child_node, collected)
