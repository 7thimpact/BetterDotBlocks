extends RefCounted
## Headless checks for the Droplet Melt/Freeze overlay driven through the real bridge toggle flow.

const LAYOUT_SETTLE_FRAME_COUNT: int = 3
const TARGET_CAPTURE_WAIT_FRAME_COUNT: int = 5
const POSITION_TOLERANCE_PIXELS: float = 1.5
const LONG_SCRIPT_FUNCTION_COUNT: int = 120
const LONG_SCRIPT_FIRST_VISIBLE_LINE_INDEX: int = 200
const REAL_CLOCK_DURATION_SECONDS: float = 0.1
const REAL_CLOCK_MAXIMUM_FRAME_COUNT: int = 2000
const ZOOMED_FRACTION: float = 1.5
const LIGHT_BACKGROUND_COLOR: Color = Color(0.98, 0.98, 0.98)
const HARNESS_SIZE_PIXELS: Vector2 = Vector2(1400.0, 820.0)
const SCRIPT_LIST_WIDTH_PIXELS: float = 200.0
const HALF_PROGRESS_FRACTION: float = 0.5
const REVERSAL_PROGRESS_FRACTION: float = 0.4
const PRESERVED_CARET_LINE_INDEX: int = 251
const PRESERVED_CARET_COLUMN: int = 3
const EDITED_SOCKET_TEXT: String = "\"edited from blocks\""

const SAMPLE_SOURCE: String = """extends Node2D

var move_speed_pixels: float = 220.0

func _ready() -> void:
	print("player ready")
	if move_speed_pixels > 100.0:
		print("fast")

func _process(delta_seconds: float) -> void:
	position.x += move_speed_pixels * delta_seconds"""


class FakeScriptEditorBridge extends BetterDotBlocksScriptEditorBridge:
	var fake_script: GDScript = null
	var fake_code_edit: CodeEdit = null

	func _resolve_active_script() -> Script:
		return fake_script

	func _resolve_active_code_edit() -> CodeEdit:
		return fake_code_edit


class EditorHarness extends RefCounted:
	var root_container: VBoxContainer = null
	var tab_container: TabContainer = null
	var code_edit: CodeEdit = null
	var bridge: FakeScriptEditorBridge = null
	var animator: BetterDotBlocksTransitionAnimator = null
	var workspace_view: BetterDotBlocksWorkspaceView = null
	var workspace_state: BetterDotBlocksWorkspaceState = null


var passed_assertion_count: int = 0
var failed_assertion_count: int = 0
var _scene_tree: SceneTree = null


func _init(scene_tree: SceneTree) -> void:
	_scene_tree = scene_tree


func run_all_checks() -> void:
	await _verify_freeze_lands_on_block_positions()
	await _verify_melt_lands_on_code_edit_lines()
	await _verify_reversal_mid_flight_is_continuous()
	await _verify_rapid_toggling_never_sticks()
	await _verify_empty_script_transitions()
	await _verify_long_scrolled_script_animates_visible_lines()
	await _verify_zoomed_light_theme_alignment()
	await _verify_real_clock_playback_finishes()
	await _verify_instant_switch_without_animation()
	await _verify_socket_edit_preserves_code_edit_state()
	await _verify_block_view_undo_and_redo()
	_verify_line_patcher_edge_cases()


func _verify_socket_edit_preserves_code_edit_state() -> void:
	var harness: EditorHarness = await _build_harness(_build_long_source(), false)
	var code_edit: CodeEdit = harness.code_edit
	code_edit.set_line_as_breakpoint(PRESERVED_CARET_LINE_INDEX, true)
	code_edit.set_caret_line(PRESERVED_CARET_LINE_INDEX)
	code_edit.set_caret_column(PRESERVED_CARET_COLUMN)
	code_edit.set_line_as_first_visible(LONG_SCRIPT_FIRST_VISIBLE_LINE_INDEX)
	harness.bridge.set_block_mode_enabled(true)
	var edited_node: BetterDotBlocksNode = _find_first_nested_block(harness.workspace_state.document.root_blocks)
	BetterDotBlocksTreeEditor.new().update_socket_value(harness.workspace_state, edited_node.identity.node_id, 0, EDITED_SOCKET_TEXT)
	harness.workspace_view.blocks_modified.emit()
	_assert_true(code_edit.text.contains("print(%s)" % EDITED_SOCKET_TEXT), "Socket edit is written into the CodeEdit")
	_assert_equals(code_edit.get_caret_line(), PRESERVED_CARET_LINE_INDEX, "Socket edit keeps the caret line")
	_assert_equals(code_edit.get_caret_column(), PRESERVED_CARET_COLUMN, "Socket edit keeps the caret column")
	_assert_equals(code_edit.get_first_visible_line(), LONG_SCRIPT_FIRST_VISIBLE_LINE_INDEX, "Socket edit keeps the scroll position")
	_assert_true(code_edit.is_line_breakpointed(PRESERVED_CARET_LINE_INDEX), "Socket edit keeps breakpoints on untouched lines")
	code_edit.undo()
	_assert_true(not code_edit.text.contains(EDITED_SOCKET_TEXT), "Socket edit is a single undo step")
	await _dispose_harness(harness)


func _verify_line_patcher_edge_cases() -> void:
	var cases: Array[PackedStringArray] = [
		PackedStringArray(["a\nb\nc", "a\nB\nc"]),
		PackedStringArray(["a\nb", "a\nb\nc\nd"]),
		PackedStringArray(["a\nb\nc\nd", "a\nb"]),
		PackedStringArray(["a\nc", "a\nb\nc"]),
		PackedStringArray(["a\nb\nc", "a\nc"]),
		PackedStringArray(["x", "y\nz"]),
		PackedStringArray(["", "a\nb"]),
		PackedStringArray(["a\nb", ""]),
	]
	var code_edit: CodeEdit = CodeEdit.new()
	var mismatch_count: int = 0
	for patch_case: PackedStringArray in cases:
		code_edit.text = patch_case[0]
		BetterDotBlocksCodeEditPatcher.apply_source_text(code_edit, patch_case[1])
		mismatch_count += 0 if code_edit.text == patch_case[1] else 1
	code_edit.free()
	_assert_equals(mismatch_count, 0, "Line patcher reproduces the target text for insert, delete, append and truncate edits")


func _find_first_nested_block(root_blocks: Array[BetterDotBlocksNode]) -> BetterDotBlocksNode:
	for block_node: BetterDotBlocksNode in root_blocks:
		if not block_node.structure.child_blocks.is_empty():
			return block_node.structure.child_blocks[0]
	return null


func _verify_freeze_lands_on_block_positions() -> void:
	var harness: EditorHarness = await _build_harness(SAMPLE_SOURCE, true)
	var expected_code_lines: Dictionary = _measure_code_edit_lines(harness.code_edit)
	harness.bridge.toggle_editor_mode()
	_assert_true(harness.animator.is_settling_layout(), "Freeze starts by settling the block layout")
	_assert_true(harness.workspace_view.visible and not harness.tab_container.visible, "Freeze switches the real view to blocks at once")
	await _await_frames(TARGET_CAPTURE_WAIT_FRAME_COUNT)
	_assert_true(harness.animator.can_reverse_transition(), "Freeze reaches the playing phase after relayout")
	_assert_true(harness.animator.get_animated_item_count() > 0, "Freeze animates the visible code lines")
	_assert_items_match_code_lines(harness, expected_code_lines, "Freeze")
	_assert_items_match_block_snapshots(harness, "Freeze")
	_assert_midway_positions_between_endpoints(harness, "Freeze")
	harness.animator.advance_transition_by_seconds(harness.animator.get_transition_duration_seconds())
	_assert_finished_in_view(harness, true, "Freeze")
	await _dispose_harness(harness)


func _verify_melt_lands_on_code_edit_lines() -> void:
	var harness: EditorHarness = await _build_harness(SAMPLE_SOURCE, true)
	harness.bridge.set_block_mode_enabled(true)
	await _await_frames(LAYOUT_SETTLE_FRAME_COUNT)
	var expected_snapshots: Array[Dictionary] = harness.workspace_view.collect_visible_transition_snapshots(
		BetterDotBlocksTransitionLayout.MAXIMUM_VISIBLE_SNAPSHOT_COUNT
	)
	harness.bridge.toggle_editor_mode()
	_assert_true(harness.tab_container.visible and not harness.workspace_view.visible, "Melt switches the real view to text at once")
	_assert_equals(harness.animator.get_animated_item_count(), expected_snapshots.size(), "Melt starts with one item per visible block line")
	await _await_frames(TARGET_CAPTURE_WAIT_FRAME_COUNT)
	_assert_true(harness.animator.can_reverse_transition(), "Melt reaches the playing phase after the CodeEdit redraws")
	_assert_items_match_code_lines(harness, _measure_code_edit_lines(harness.code_edit), "Melt")
	_assert_items_match_block_snapshots(harness, "Melt")
	_assert_midway_positions_between_endpoints(harness, "Melt")
	harness.animator.advance_transition_by_seconds(harness.animator.get_transition_duration_seconds())
	_assert_finished_in_view(harness, false, "Melt")
	await _dispose_harness(harness)


func _verify_reversal_mid_flight_is_continuous() -> void:
	var harness: EditorHarness = await _build_harness(SAMPLE_SOURCE, true)
	harness.bridge.set_block_mode_enabled(true)
	await _await_frames(LAYOUT_SETTLE_FRAME_COUNT)
	harness.bridge.toggle_editor_mode()
	await _await_frames(TARGET_CAPTURE_WAIT_FRAME_COUNT)
	var animator: BetterDotBlocksTransitionAnimator = harness.animator
	animator.advance_transition_by_seconds(animator.get_transition_duration_seconds() * REVERSAL_PROGRESS_FRACTION)
	var position_before_reversal: Vector2 = animator.evaluate_item_baseline_pixels(0, animator.get_progress_fraction())
	harness.bridge.toggle_editor_mode()
	_assert_equals(animator.get_active_direction_name(), BetterDotBlocksTransitionAnimator.TRANSITION_DIRECTION_FREEZE, "Toggling mid-Melt reverses into a Freeze")
	var position_after_reversal: Vector2 = animator.evaluate_item_baseline_pixels(0, animator.get_progress_fraction())
	_assert_true(position_before_reversal.distance_to(position_after_reversal) < POSITION_TOLERANCE_PIXELS, "Reversal keeps lines where they were")
	_assert_true(harness.workspace_view.visible and not harness.tab_container.visible, "Reversal switches the real view back to blocks")
	animator.advance_transition_by_seconds(animator.get_transition_duration_seconds())
	_assert_finished_in_view(harness, true, "Reversed Melt")
	await _dispose_harness(harness)


func _verify_rapid_toggling_never_sticks() -> void:
	var harness: EditorHarness = await _build_harness(SAMPLE_SOURCE, true)
	var frame_waits: Array[int] = [0, 1, 0, 5, 2, 0, 6]
	for frame_wait: int in frame_waits:
		harness.bridge.toggle_editor_mode()
		await _await_frames(frame_wait)
	var is_block_view: bool = harness.workspace_state.mode.is_block_view
	_assert_true(is_block_view, "Seven rapid toggles end in block mode")
	_assert_views_match_mode(harness, is_block_view, "Rapid toggles keep the real view in sync with the mode")
	harness.tab_container.tab_changed.emit(0)
	_assert_true(not harness.animator.is_transition_running() and not harness.animator.visible, "Switching script tabs clears any running overlay")
	harness.bridge.toggle_editor_mode()
	harness.bridge.detach_from_script_editor()
	_assert_true(harness.tab_container.visible, "Detaching mid-transition restores the text editor")
	await _dispose_harness(harness)


func _verify_empty_script_transitions() -> void:
	var harness: EditorHarness = await _build_harness("", true)
	harness.bridge.toggle_editor_mode()
	await _await_frames(TARGET_CAPTURE_WAIT_FRAME_COUNT)
	_assert_equals(harness.animator.get_animated_item_count(), 0, "Empty script Freeze has no line items")
	harness.animator.advance_transition_by_seconds(harness.animator.get_transition_duration_seconds())
	_assert_finished_in_view(harness, true, "Empty script Freeze")
	harness.bridge.toggle_editor_mode()
	await _await_frames(TARGET_CAPTURE_WAIT_FRAME_COUNT)
	harness.animator.advance_transition_by_seconds(harness.animator.get_transition_duration_seconds())
	_assert_finished_in_view(harness, false, "Empty script Melt")
	await _dispose_harness(harness)


func _verify_long_scrolled_script_animates_visible_lines() -> void:
	var harness: EditorHarness = await _build_harness(_build_long_source(), true)
	harness.code_edit.set_line_as_first_visible(LONG_SCRIPT_FIRST_VISIBLE_LINE_INDEX)
	await _await_frames(LAYOUT_SETTLE_FRAME_COUNT)
	var visible_line_count: int = harness.code_edit.get_visible_line_count()
	harness.bridge.toggle_editor_mode()
	await _await_frames(TARGET_CAPTURE_WAIT_FRAME_COUNT)
	var items: Array[BetterDotBlocksTransitionLayout.TransitionLineItem] = harness.animator.get_animated_items()
	_assert_true(items.size() > 0 and items.size() < visible_line_count * 3, "Long script animates only lines near the viewport")
	var first_code_line_number: int = LONG_SCRIPT_FIRST_VISIBLE_LINE_INDEX + 1
	var first_item: BetterDotBlocksTransitionLayout.TransitionLineItem = _find_item_at_or_after(items, first_code_line_number)
	var overlay_height_pixels: float = harness.animator.get_overlay_bounds_global().size.y
	_assert_true(first_item != null and first_item.block_baseline_pixels.y > 0.0 and first_item.block_baseline_pixels.y < overlay_height_pixels, "Freeze scrolls the canvas so the top code line's block is on screen")
	_assert_items_match_block_snapshots(harness, "Scrolled Freeze")
	harness.animator.advance_transition_by_seconds(harness.animator.get_transition_duration_seconds())
	harness.bridge.toggle_editor_mode()
	await _await_frames(TARGET_CAPTURE_WAIT_FRAME_COUNT)
	var melt_first_line_index: int = harness.code_edit.get_first_visible_line()
	_assert_true(absi(melt_first_line_index - LONG_SCRIPT_FIRST_VISIBLE_LINE_INDEX) <= 2, "Melt scrolls the CodeEdit to the canvas's top line")
	_assert_items_match_code_lines(harness, _measure_code_edit_lines(harness.code_edit), "Scrolled Melt")
	harness.animator.complete_transition_immediately()
	_assert_finished_in_view(harness, false, "Scrolled Melt")
	await _dispose_harness(harness)


func _verify_zoomed_light_theme_alignment() -> void:
	var harness: EditorHarness = await _build_harness(SAMPLE_SOURCE, true)
	harness.code_edit.add_theme_color_override("background_color", LIGHT_BACKGROUND_COLOR)
	harness.workspace_state.set_zoom_fraction(ZOOMED_FRACTION)
	harness.bridge.refresh_editor_theme_and_scale()
	await _await_frames(LAYOUT_SETTLE_FRAME_COUNT)
	harness.bridge.toggle_editor_mode()
	await _await_frames(TARGET_CAPTURE_WAIT_FRAME_COUNT)
	var block_capture: BetterDotBlocksTransitionLayout.BlockViewCapture = harness.animator.get_block_view_capture()
	var code_capture: BetterDotBlocksTransitionLayout.CodeViewCapture = harness.animator.get_code_view_capture()
	_assert_true(block_capture != null and not block_capture.is_dark_theme, "Light editor theme gives light block colors")
	_assert_true(code_capture != null and code_capture.background_color.is_equal_approx(LIGHT_BACKGROUND_COLOR), "Overlay blends toward the CodeEdit's own background")
	var expected_font_size_pixels: int = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BetterDotBlocksPaletteTheme.CODE_FONT_SIZE_PIXELS,
		harness.workspace_state.compute_effective_scale_fraction()
	)
	_assert_equals(block_capture.font_size_pixels, expected_font_size_pixels, "Block-side text uses the zoomed font size")
	_assert_items_match_block_snapshots(harness, "Zoomed Freeze")
	harness.animator.complete_transition_immediately()
	_assert_finished_in_view(harness, true, "Zoomed Freeze")
	await _dispose_harness(harness)


func _verify_real_clock_playback_finishes() -> void:
	var harness: EditorHarness = await _build_harness(SAMPLE_SOURCE, true)
	harness.animator.set_manual_clock_enabled(false)
	harness.animator.set_transition_duration_seconds(REAL_CLOCK_DURATION_SECONDS)
	harness.bridge.toggle_editor_mode()
	var waited_frame_count: int = 0
	while harness.animator.is_transition_running() and waited_frame_count < REAL_CLOCK_MAXIMUM_FRAME_COUNT:
		await _scene_tree.process_frame
		waited_frame_count += 1
	_assert_finished_in_view(harness, true, "Frame-driven Freeze")
	await _dispose_harness(harness)


func _verify_block_view_undo_and_redo() -> void:
	var harness: EditorHarness = await _build_harness(SAMPLE_SOURCE, false)
	harness.bridge.set_block_mode_enabled(true)
	var original_text: String = harness.code_edit.text
	var deleted_node: BetterDotBlocksNode = _find_first_nested_block(harness.workspace_state.document.root_blocks)
	harness.workspace_state.document.selected_node_id = deleted_node.identity.node_id
	harness.workspace_view.get_canvas_panel().grab_focus()
	_push_key(KEY_DELETE, false, false)
	var edited_text: String = harness.code_edit.text
	_assert_true(edited_text != original_text, "Delete in block view removes the selected block from the script")
	_push_key(KEY_Z, true, false)
	_assert_equals(harness.code_edit.text, original_text, "Ctrl+Z in block view undoes the last block edit")
	_assert_equals(
		BetterDotBlocksGdscriptAdapter.new().serialize_blocks_into_source(
			harness.workspace_state.document.root_blocks
		),
		original_text,
		"Undo rebuilds the blocks from the restored script"
	)
	_push_key(KEY_Z, true, true)
	_assert_equals(harness.code_edit.text, edited_text, "Ctrl+Shift+Z in block view redoes it")
	_push_key(KEY_Y, true, false)
	_assert_equals(harness.code_edit.text, edited_text, "Redo with nothing left to redo changes nothing")
	await _dispose_harness(harness)


func _push_key(keycode: Key, is_command_pressed: bool, is_shift_pressed: bool) -> void:
	var key_event: InputEventKey = InputEventKey.new()
	key_event.keycode = keycode
	key_event.pressed = true
	key_event.command_or_control_autoremap = is_command_pressed
	key_event.shift_pressed = is_shift_pressed
	_scene_tree.root.push_input(key_event)


func _verify_instant_switch_without_animation() -> void:
	var harness: EditorHarness = await _build_harness(SAMPLE_SOURCE, false)
	harness.bridge.toggle_editor_mode()
	_assert_true(not harness.animator.is_transition_running(), "Headless editors skip the overlay by default")
	_assert_views_match_mode(harness, true, "Headless toggle shows blocks immediately")
	harness.animator.set_headless_playback_allowed(true)
	harness.animator.set_animations_enabled(false)
	harness.bridge.toggle_editor_mode()
	_assert_true(not harness.animator.is_transition_running(), "Disabled animations switch instantly")
	_assert_views_match_mode(harness, false, "Disabled animations show text immediately")
	await _dispose_harness(harness)


func _build_harness(source_code: String, is_headless_playback_allowed: bool) -> EditorHarness:
	var harness: EditorHarness = EditorHarness.new()
	harness.root_container = VBoxContainer.new()
	harness.root_container.size = HARNESS_SIZE_PIXELS
	var toolbar: HBoxContainer = HBoxContainer.new()
	toolbar.add_child(MenuButton.new())
	harness.root_container.add_child(toolbar)
	var split: HSplitContainer = HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	harness.root_container.add_child(split)
	var script_list: Control = Control.new()
	script_list.custom_minimum_size = Vector2(SCRIPT_LIST_WIDTH_PIXELS, 0.0)
	split.add_child(script_list)
	harness.tab_container = TabContainer.new()
	harness.tab_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(harness.tab_container)
	harness.code_edit = _create_code_edit(source_code)
	harness.tab_container.add_child(harness.code_edit)
	_scene_tree.root.add_child(harness.root_container)
	_attach_fake_bridge(harness, source_code, is_headless_playback_allowed)
	await _await_frames(LAYOUT_SETTLE_FRAME_COUNT)
	return harness


func _create_code_edit(source_code: String) -> CodeEdit:
	var code_edit: CodeEdit = CodeEdit.new()
	code_edit.name = "player_script"
	code_edit.gutters_draw_line_numbers = true
	code_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	code_edit.text = source_code
	return code_edit


func _attach_fake_bridge(
	harness: EditorHarness,
	source_code: String,
	is_headless_playback_allowed: bool
) -> void:
	harness.workspace_state = BetterDotBlocksWorkspaceState.new()
	var catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()
	catalog.populate_workspace_palette(harness.workspace_state)
	harness.bridge = FakeScriptEditorBridge.new()
	harness.bridge.fake_script = GDScript.new()
	harness.bridge.fake_script.source_code = source_code
	harness.bridge.fake_code_edit = harness.code_edit
	var toolbar: HBoxContainer = harness.root_container.get_child(0) as HBoxContainer
	harness.bridge.attach_to_editor_containers(toolbar, harness.tab_container, harness.workspace_state, catalog)
	harness.workspace_view = harness.bridge.get_workspace_view() as BetterDotBlocksWorkspaceView
	harness.animator = harness.bridge.get_transition_animator()
	harness.animator.set_headless_playback_allowed(is_headless_playback_allowed)
	harness.animator.set_manual_clock_enabled(true)


func _dispose_harness(harness: EditorHarness) -> void:
	harness.bridge.detach_from_script_editor()
	harness.root_container.queue_free()
	await _await_frames(1)


func _await_frames(frame_count: int) -> void:
	for _frame_index: int in range(frame_count):
		await _scene_tree.process_frame


func _build_long_source() -> String:
	var source_lines: PackedStringArray = PackedStringArray(["extends Node", ""])
	for function_index: int in range(LONG_SCRIPT_FUNCTION_COUNT):
		source_lines.append("func step_%d() -> void:" % function_index)
		source_lines.append("\tprint(\"step %d\")" % function_index)
		source_lines.append("")
	return "\n".join(source_lines)


## Independent measurement: x is the CodeEdit glyph start, y is the line box the baseline must fall in.
func _measure_code_edit_lines(code_edit: CodeEdit) -> Dictionary:
	var line_boxes_by_number: Dictionary = {}
	var first_line_index: int = code_edit.get_first_visible_line()
	for line_index: int in range(first_line_index, first_line_index + code_edit.get_visible_line_count()):
		var line_text: String = code_edit.get_line(line_index)
		if line_text.strip_edges().is_empty():
			continue
		var first_character_index: int = BetterDotBlocksTransitionLayout.count_leading_whitespace_characters(line_text)
		var character_rect: Rect2i = code_edit.get_rect_at_line_column(line_index, first_character_index + 1)
		var global_rect: Rect2 = Rect2(code_edit.get_global_rect().position + Vector2(character_rect.position), Vector2(character_rect.size))
		line_boxes_by_number[line_index + 1] = global_rect
	return line_boxes_by_number


func _assert_items_match_code_lines(harness: EditorHarness, line_boxes_by_number: Dictionary, label: String) -> void:
	var overlay_origin: Vector2 = harness.animator.get_overlay_bounds_global().position
	var mismatch_count: int = 0
	var matched_count: int = 0
	for line_item: BetterDotBlocksTransitionLayout.TransitionLineItem in harness.animator.get_animated_items():
		if not line_boxes_by_number.has(line_item.line_number):
			continue
		var line_box: Rect2 = line_boxes_by_number[line_item.line_number]
		var global_baseline: Vector2 = line_item.code_baseline_pixels + overlay_origin
		var is_x_aligned: bool = absf(global_baseline.x - line_box.position.x) < POSITION_TOLERANCE_PIXELS
		var is_y_inside_line: bool = global_baseline.y > line_box.position.y and global_baseline.y < line_box.end.y
		mismatch_count += 0 if is_x_aligned and is_y_inside_line else 1
		matched_count += 1
	_assert_true(matched_count > 0 and mismatch_count == 0, label + " text targets match CodeEdit glyph positions (%d lines)" % matched_count)


func _assert_items_match_block_snapshots(harness: EditorHarness, label: String) -> void:
	var overlay_origin: Vector2 = harness.animator.get_overlay_bounds_global().position
	var snapshots: Array[Dictionary] = harness.workspace_view.collect_visible_transition_snapshots(
		BetterDotBlocksTransitionLayout.MAXIMUM_VISIBLE_SNAPSHOT_COUNT
	)
	var shell_positions_by_line: Dictionary = {}
	for snapshot_entry: Dictionary in snapshots:
		shell_positions_by_line[int(snapshot_entry["line_number"])] = Vector2(snapshot_entry["global_position"]) - overlay_origin
	var mismatch_count: int = 0
	var matched_count: int = 0
	for line_item: BetterDotBlocksTransitionLayout.TransitionLineItem in harness.animator.get_animated_items():
		if not line_item.has_block_shell or not shell_positions_by_line.has(line_item.line_number):
			continue
		var expected_position: Vector2 = shell_positions_by_line[line_item.line_number]
		mismatch_count += 0 if expected_position.distance_to(line_item.shell_position_pixels) < POSITION_TOLERANCE_PIXELS else 1
		matched_count += 1
	_assert_true(matched_count > 0 and mismatch_count == 0, label + " block shells match laid-out block widgets (%d blocks)" % matched_count)


func _assert_midway_positions_between_endpoints(harness: EditorHarness, label: String) -> void:
	var animator: BetterDotBlocksTransitionAnimator = harness.animator
	animator.advance_transition_by_seconds(animator.get_transition_duration_seconds() * HALF_PROGRESS_FRACTION)
	var items: Array[BetterDotBlocksTransitionLayout.TransitionLineItem] = animator.get_animated_items()
	var outside_count: int = 0
	for item_index: int in range(items.size()):
		var travel_bounds: Rect2 = Rect2(items[item_index].block_baseline_pixels, Vector2.ZERO).expand(items[item_index].code_baseline_pixels).grow(POSITION_TOLERANCE_PIXELS)
		outside_count += 0 if travel_bounds.has_point(animator.evaluate_item_baseline_pixels(item_index, animator.get_progress_fraction())) else 1
	_assert_true(animator.is_transition_running() and outside_count == 0, label + " midway lines travel between block and text positions")


func _assert_finished_in_view(harness: EditorHarness, is_block_view_expected: bool, label: String) -> void:
	var animator: BetterDotBlocksTransitionAnimator = harness.animator
	var is_cleaned_up: bool = (
		not animator.is_transition_running()
		and not animator.visible
		and not harness.workspace_state.mode.is_transition_animating
	)
	_assert_true(is_cleaned_up, label + " finishes and removes its overlay")
	_assert_equals(harness.workspace_state.mode.is_block_view, is_block_view_expected, label + " ends in the requested mode")
	_assert_views_match_mode(harness, is_block_view_expected, label + " ends showing the requested view")


func _assert_views_match_mode(harness: EditorHarness, is_block_view_expected: bool, description: String) -> void:
	var is_matching: bool = (
		harness.workspace_view.visible == is_block_view_expected
		and harness.tab_container.visible == not is_block_view_expected
	)
	_assert_true(is_matching, description)


func _find_item_at_or_after(
	items: Array[BetterDotBlocksTransitionLayout.TransitionLineItem],
	line_number: int
) -> BetterDotBlocksTransitionLayout.TransitionLineItem:
	for line_item: BetterDotBlocksTransitionLayout.TransitionLineItem in items:
		if line_item.line_number >= line_number:
			return line_item
	return null


func _assert_true(condition: bool, description: String) -> void:
	if condition:
		passed_assertion_count += 1
		print("  [PASS] ", description)
		return
	failed_assertion_count += 1
	printerr("  [FAIL] ", description)


func _assert_equals(actual_value: Variant, expected_value: Variant, description: String) -> void:
	if actual_value == expected_value:
		passed_assertion_count += 1
		print("  [PASS] ", description)
		return
	failed_assertion_count += 1
	printerr("  [FAIL] ", description, " | expected=", expected_value, " actual=", actual_value)
