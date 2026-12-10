extends RefCounted
## Headless checks that generated code behaves well in a running game (endless loops yield every
## frame, timed waits end on time and survive a freed node) and that the editor stays responsive on
## large scripts (unchanged blocks are not rebuilt) with Delete removing the selected block.

const NODE_TYPE_PREFIXES: Array[String] = ["N2D", "CB2D", "N3D", "CB3D"]
const FRAME_WAIT_STATEMENT: String = "await get_tree().process_frame"
## Core GDScript blocks keep plain synchronous loops; only Scratch-style preset loops must yield.
const PRESET_TEMPLATE_ID_PREFIX: String = "yaml_"
const SHORT_WAIT_SECONDS: float = 0.05
const LONG_WAIT_SECONDS: float = 5.0
const TIMEOUT_TOLERANCE_MILLISECONDS: int = 1000
const SAMPLE_SOURCE: String = "extends Node2D\n\nfunc _ready() -> void:\n\tprint(\"a\")\n\tprint(\"b\")\n"
const TWO_FUNCTION_SOURCE: String = (
	"extends Node2D\n\nfunc _ready() -> void:\n\tprint(\"a\")\n\nfunc _process(delta: float) -> void:\n\tpass\n"
)

var _scene_tree: SceneTree = null
var _assert_true: Callable
var _assert_equals: Callable


class WaitProbe extends RefCounted:
	var has_finished: bool = false

	func run_wait(waiting_node: Node, duration_seconds: float, condition: Callable) -> void:
		await BetterDotBlocksControlLibrary.wait_seconds_or_until(waiting_node, duration_seconds, condition)
		has_finished = true


func run_checks(scene_tree: SceneTree, assert_true: Callable, assert_equals: Callable) -> void:
	_scene_tree = scene_tree
	_assert_true = assert_true
	_assert_equals = assert_equals
	var catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()
	_verify_endless_loops_yield_every_frame(catalog)
	_verify_single_opener_detection()
	await _verify_wait_seconds_or_until()
	await _verify_delete_key_removes_selected_block(catalog)
	await _verify_canvas_reuses_unchanged_blocks(catalog)


func _verify_endless_loops_yield_every_frame(catalog: BetterDotBlocksPaletteCatalog) -> void:
	var unsafe_loop_labels: Array[String] = []
	for template_entry: Variant in catalog.templates_by_id.values():
		var template: BetterDotBlocksTemplate = template_entry as BetterDotBlocksTemplate
		if _is_unpaced_endless_loop(template):
			unsafe_loop_labels.append(" ".join(template.resolve_palette_segments()))
	_assert_equals.call(
		unsafe_loop_labels,
		[] as Array[String],
		"Every Scratch preset forever / while loop waits a frame per pass, so it cannot freeze the game"
	)
	var forever_c_block_count: int = 0
	for node_type_prefix: String in NODE_TYPE_PREFIXES:
		var forever_template: BetterDotBlocksTemplate = catalog.find_template_by_id(
			BetterDotBlocksYamlParser.build_template_id(
				"control_" + _resolve_category_suffix(node_type_prefix),
				node_type_prefix + " forever"
			)
		)
		if forever_template != null and forever_template.structure.has_indent_body:
			forever_c_block_count += 1
	_assert_equals.call(
		forever_c_block_count,
		NODE_TYPE_PREFIXES.size(),
		"forever shows as a C-block in the palette for every node type"
	)


func _verify_single_opener_detection() -> void:
	_assert_true.call(
		BetterDotBlocksYamlParser.is_single_compound_opener(["while true:", "    await x"]),
		"An opener with an indented body counts as one C-block"
	)
	_assert_true.call(
		not BetterDotBlocksYamlParser.is_single_compound_opener(["while true:", "    a()", "b()"]),
		"A trailing unindented line makes it a statement group, not one C-block"
	)


func _verify_wait_seconds_or_until() -> void:
	var waiting_node: Node = Node.new()
	_scene_tree.root.add_child(waiting_node)

	var started_milliseconds: int = Time.get_ticks_msec()
	await BetterDotBlocksControlLibrary.wait_seconds_or_until(
		waiting_node,
		SHORT_WAIT_SECONDS,
		func() -> bool: return false
	)
	var elapsed_milliseconds: int = Time.get_ticks_msec() - started_milliseconds
	_assert_true.call(
		elapsed_milliseconds >= roundi(SHORT_WAIT_SECONDS * 1000.0)
		and elapsed_milliseconds < TIMEOUT_TOLERANCE_MILLISECONDS,
		"wait () seconds or until () ends when the time is up (%d ms)" % elapsed_milliseconds
	)

	started_milliseconds = Time.get_ticks_msec()
	await BetterDotBlocksControlLibrary.wait_seconds_or_until(
		waiting_node,
		LONG_WAIT_SECONDS,
		func() -> bool: return true
	)
	_assert_true.call(
		Time.get_ticks_msec() - started_milliseconds < TIMEOUT_TOLERANCE_MILLISECONDS,
		"wait () seconds or until () ends at once when the condition is already true"
	)

	var probe: WaitProbe = WaitProbe.new()
	probe.run_wait(waiting_node, LONG_WAIT_SECONDS, func() -> bool: return false)
	await _scene_tree.process_frame
	waiting_node.free()
	await _scene_tree.process_frame
	await _scene_tree.process_frame
	_assert_true.call(
		probe.has_finished,
		"A wait whose node is freed ends quietly instead of resuming on a dead instance"
	)


func _verify_delete_key_removes_selected_block(catalog: BetterDotBlocksPaletteCatalog) -> void:
	var workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	catalog.populate_workspace_palette(workspace)
	var adapter: BetterDotBlocksGdscriptAdapter = BetterDotBlocksGdscriptAdapter.new()
	var parsed_blocks: Array[BetterDotBlocksNode] = adapter.parse_source_into_blocks(SAMPLE_SOURCE, catalog)
	workspace.reset_document_blocks(parsed_blocks, adapter.get_last_highest_node_id())
	var view: BetterDotBlocksWorkspaceView = BetterDotBlocksWorkspaceView.new()
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scene_tree.root.add_child(view)
	view.initialize_workspace(workspace, catalog)
	await _scene_tree.process_frame

	var function_block: BetterDotBlocksNode = workspace.document.root_blocks[2]
	var first_print_id: int = function_block.structure.child_blocks[0].identity.node_id
	workspace.document.selected_node_id = first_print_id
	view.get_canvas_panel().focus_mode = Control.FOCUS_ALL
	view.get_canvas_panel().grab_focus()
	_scene_tree.root.push_input(_create_key_press(KEY_DELETE))
	_assert_equals.call(
		function_block.structure.child_blocks.size(),
		1,
		"Delete removes the selected block, as the README promises"
	)
	_scene_tree.root.push_input(_create_key_press(KEY_DELETE))
	_assert_equals.call(
		function_block.structure.child_blocks.size(),
		1,
		"Delete with nothing selected removes nothing"
	)
	view.free()


func _verify_canvas_reuses_unchanged_blocks(catalog: BetterDotBlocksPaletteCatalog) -> void:
	var workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	catalog.populate_workspace_palette(workspace)
	var adapter: BetterDotBlocksGdscriptAdapter = BetterDotBlocksGdscriptAdapter.new()
	workspace.reset_document_blocks(
		adapter.parse_source_into_blocks(TWO_FUNCTION_SOURCE, catalog),
		adapter.get_last_highest_node_id()
	)
	var view: BetterDotBlocksWorkspaceView = BetterDotBlocksWorkspaceView.new()
	_scene_tree.root.add_child(view)
	view.initialize_workspace(workspace, catalog)
	var canvas_panel: BetterDotBlocksCanvasPanel = view.get_canvas_panel()
	var widgets_before: Array[BetterDotBlocksBlockWidget] = canvas_panel.get_root_block_widgets().duplicate()

	view.refresh_document_view()
	_assert_equals.call(
		canvas_panel.get_root_block_widgets(),
		widgets_before,
		"Re-rendering an unchanged script keeps every block widget instead of rebuilding"
	)

	var ready_function: BetterDotBlocksNode = workspace.document.root_blocks[2]
	var tree_editor: BetterDotBlocksTreeEditor = BetterDotBlocksTreeEditor.new()
	tree_editor.insert_template_at_position(
		workspace,
		catalog.find_template_by_id(BetterDotBlocksPaletteCatalog.TEMPLATE_PRINT),
		ready_function.identity.node_id,
		BetterDotBlocksTreeEditor.APPEND_AT_END_INDEX,
		catalog,
		false
	)
	view.refresh_document_view()
	var widgets_after: Array[BetterDotBlocksBlockWidget] = canvas_panel.get_root_block_widgets()
	_assert_true.call(
		widgets_after[1] != widgets_before[1] and widgets_after[2] == widgets_before[2],
		"Editing one function rebuilds only that function's blocks"
	)
	_assert_equals.call(
		widgets_after[1].get_child_count() > 0 and widgets_before[1].is_queued_for_deletion(),
		true,
		"The replaced function widget is freed, so re-renders never leak controls"
	)
	view.free()


static func _is_unpaced_endless_loop(template: BetterDotBlocksTemplate) -> bool:
	if not template.identity.template_id.begins_with(PRESET_TEMPLATE_ID_PREFIX):
		return false
	var generated_code: String = template.format.multiline_expansion_source
	if generated_code.is_empty():
		generated_code = template.format.code_pattern
	var first_line: String = generated_code.strip_edges().get_slice("\n", 0)
	if not first_line.begins_with("while "):
		return false
	return not generated_code.contains(FRAME_WAIT_STATEMENT)


static func _resolve_category_suffix(node_type_prefix: String) -> String:
	var category_suffixes_by_prefix: Dictionary = {
		"N2D": "node2d",
		"CB2D": "characterbody2d",
		"N3D": "node3d",
		"CB3D": "characterbody3d",
	}
	return str(category_suffixes_by_prefix[node_type_prefix])


static func _create_key_press(keycode: Key) -> InputEventKey:
	var key_event: InputEventKey = InputEventKey.new()
	key_event.keycode = keycode
	key_event.pressed = true
	return key_event
