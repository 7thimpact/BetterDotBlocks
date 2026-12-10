extends "res://tests/drag_drop_checks.gd"
## Headless checks for stack dragging, Shift/Ctrl/Cmd-click and box multi-selection, and group moves.

const STACK_SOURCE_LINES: Array[String] = [
	"extends Node2D",
	"",
	"var health = 3",
	"var speed = 10",
	"",
	"func _ready() -> void:",
	"\tprint(\"a\")",
	"\tprint(\"b\")",
	"\tprint(\"c\")",
	"",
	"func _process(delta: float) -> void:",
	"\tpass",
]
const EMPTY_SPACE_RIGHT_INSET_PIXELS: float = 40.0
const ROW_EDGE_INSET_PIXELS: float = 3.0


func run_checks(scene_tree: SceneTree, assert_true: Callable, assert_equals: Callable) -> void:
	_scene_tree = scene_tree
	_assert_true = assert_true
	_assert_equals = assert_equals
	_scene_tree.root.size = VIEWPORT_SIZE_PIXELS
	await _check_drag_group_resolution()
	await _check_modifier_click_builds_selection()
	await _check_selected_group_drag_moves_together()
	await _check_delete_key_removes_selection()
	await _check_box_selection_and_empty_click()
	await _check_stack_drag_onto_palette_deletes_stack()


func _check_drag_group_resolution() -> void:
	var mounted: MountedWorkspace = await _mount_stack_workspace()
	var mover: BetterDotBlocksBlockGroupMover = BetterDotBlocksBlockGroupMover.new()
	var b_node_id: int = _node_id_for(mounted, "print(\"b\")")
	_assert_equals.call(
		mover.resolve_drag_group(mounted.workspace, b_node_id, false),
		[b_node_id, _node_id_for(mounted, "print(\"c\")")],
		"Dragging a body block takes every block below it"
	)
	_assert_equals.call(
		mover.resolve_drag_group(mounted.workspace, b_node_id, true),
		[b_node_id],
		"Ctrl/Cmd-dragging takes only the grabbed block"
	)
	var health_node_id: int = _node_id_for(mounted, "var health = 3")
	_assert_equals.call(
		mover.resolve_drag_group(mounted.workspace, health_node_id, false),
		[health_node_id, _node_id_for(mounted, "var speed = 10")],
		"A top-level stack stops before the next function and drops trailing blank lines"
	)
	var ready_node_id: int = _node_id_for(mounted, "func _ready() -> void:")
	_assert_equals.call(
		mover.resolve_drag_group(mounted.workspace, ready_node_id, false),
		[ready_node_id],
		"Dragging a function never drags the functions after it"
	)
	_unmount(mounted)


func _check_modifier_click_builds_selection() -> void:
	var mounted: MountedWorkspace = await _mount_stack_workspace()
	await _click_block(mounted, "print(\"a\")", false)
	await _click_block(mounted, "print(\"c\")", true)
	var expected_ids: Array[int] = [_node_id_for(mounted, "print(\"a\")"), _node_id_for(mounted, "print(\"c\")")]
	_assert_equals.call(mounted.workspace.document.selected_node_ids, expected_ids, "Shift-click adds to the selection")
	_assert_true.call(
		_find_canvas_widget(mounted, "print(\"c\")")._style.is_in_multi_selection
		and not _find_canvas_widget(mounted, "print(\"b\")")._style.is_in_multi_selection,
		"Multi-selected blocks are outlined, others are not"
	)
	await _click_block(mounted, "print(\"a\")", true)
	_assert_equals.call(
		mounted.workspace.document.selected_node_ids.size(),
		0,
		"Shift-clicking a selected block takes it out, leaving a plain single selection"
	)
	_assert_equals.call(
		mounted.workspace.document.selected_node_id,
		_node_id_for(mounted, "print(\"c\")"),
		"The block left over stays selected"
	)
	_unmount(mounted)


func _check_selected_group_drag_moves_together() -> void:
	var mounted: MountedWorkspace = await _mount_stack_workspace()
	await _click_block(mounted, "print(\"a\")", false)
	await _click_block(mounted, "print(\"c\")", true)
	var process_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "func _process(delta: float) -> void:")
	var a_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "print(\"a\")")
	var drop_top_left: Vector2 = Vector2(
		process_widget.get_indent_slot_left_global_pixels(),
		process_widget.get_header_bottom_global_pixels()
	)
	await _drag_with_mouse(a_widget.global_position + GRAB_INSET_PIXELS, drop_top_left + GRAB_INSET_PIXELS)
	_assert_with_source(
		mounted,
		mounted.serialize().contains("func _ready() -> void:\n\tprint(\"b\")\n")
		and mounted.serialize().ends_with("func _process(delta: float) -> void:\n\tprint(\"a\")\n\tprint(\"c\")"),
		"Dragging one block of a multi-selection moves every selected block, in order"
	)
	_assert_equals.call(mounted.blocks_modified_count, 1, "A group move is a single edit (one undo step)")
	_unmount(mounted)


func _check_delete_key_removes_selection() -> void:
	var mounted: MountedWorkspace = await _mount_stack_workspace()
	await _click_block(mounted, "print(\"a\")", false)
	await _click_block(mounted, "print(\"c\")", true)
	mounted.view.get_canvas_panel().grab_focus()
	var delete_event: InputEventKey = InputEventKey.new()
	delete_event.keycode = KEY_DELETE
	delete_event.pressed = true
	_scene_tree.root.push_input(delete_event)
	await _settle_frames()
	_assert_with_source(
		mounted,
		mounted.serialize().contains("func _ready() -> void:\n\tprint(\"b\")\n\nfunc _process"),
		"Delete removes every selected block"
	)
	_unmount(mounted)


func _check_box_selection_and_empty_click() -> void:
	var mounted: MountedWorkspace = await _mount_stack_workspace()
	var a_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "print(\"a\")")
	var b_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "print(\"b\")")
	var canvas_rect: Rect2 = mounted.view.get_canvas_panel().get_global_rect()
	var box_start: Vector2 = Vector2(canvas_rect.end.x - EMPTY_SPACE_RIGHT_INSET_PIXELS, a_widget.global_position.y + ROW_EDGE_INSET_PIXELS)
	var box_end: Vector2 = Vector2(a_widget.global_position.x + GRAB_INSET_PIXELS.x, b_widget.get_global_rect().end.y - ROW_EDGE_INSET_PIXELS)
	await _drag_with_mouse(box_start, box_end)
	var expected_ids: Array[int] = [_node_id_for(mounted, "print(\"a\")"), _node_id_for(mounted, "print(\"b\")")]
	_assert_equals.call(
		mounted.workspace.document.selected_node_ids,
		expected_ids,
		"A box dragged over empty space selects the rows it touches, not their function"
	)
	_push_left_button(box_start, true)
	await _scene_tree.process_frame
	_push_left_button(box_start, false)
	await _settle_frames()
	_assert_true.call(
		mounted.workspace.document.selected_node_ids.is_empty()
		and mounted.workspace.document.selected_node_id == BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID,
		"Clicking empty canvas space clears the selection"
	)
	_unmount(mounted)


func _check_stack_drag_onto_palette_deletes_stack() -> void:
	var mounted: MountedWorkspace = await _mount_stack_workspace()
	var b_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "print(\"b\")")
	var palette_center: Vector2 = mounted.view.get_palette_drawer().get_global_rect().get_center()
	await _drag_with_mouse(b_widget.global_position + GRAB_INSET_PIXELS, palette_center)
	_assert_source_contains(
		mounted,
		"func _ready() -> void:\n\tprint(\"a\")\n\nfunc _process",
		"Dragging a block onto the palette deletes it together with the stack below it"
	)
	_unmount(mounted)


func _click_block(mounted: MountedWorkspace, block_code: String, is_shift_held: bool) -> void:
	var click_point: Vector2 = _find_canvas_widget(mounted, block_code).global_position + GRAB_INSET_PIXELS
	for is_pressed: bool in [true, false]:
		var button_event: InputEventMouseButton = InputEventMouseButton.new()
		button_event.button_index = MOUSE_BUTTON_LEFT
		button_event.pressed = is_pressed
		button_event.button_mask = MOUSE_BUTTON_MASK_LEFT if is_pressed else 0
		button_event.shift_pressed = is_shift_held
		button_event.position = click_point
		button_event.global_position = click_point
		_scene_tree.root.push_input(button_event)
		await _scene_tree.process_frame
	await _settle_frames()


func _node_id_for(mounted: MountedWorkspace, block_code: String) -> int:
	return _find_canvas_widget(mounted, block_code).get_bound_node_id()


func _mount_stack_workspace() -> MountedWorkspace:
	var mounted: MountedWorkspace = MountedWorkspace.new()
	mounted.catalog = BetterDotBlocksPaletteCatalog.new()
	mounted.workspace = BetterDotBlocksWorkspaceState.new()
	mounted.catalog.populate_workspace_palette(mounted.workspace)
	var parsed_blocks: Array[BetterDotBlocksNode] = mounted.adapter.parse_source_into_blocks(
		"\n".join(STACK_SOURCE_LINES),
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
