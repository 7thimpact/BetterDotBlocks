extends RefCounted
## Headless checks that block edits keep the script parseable: an `if` travels with its `elif`
## and `else`, context-bound blocks stay in their context, and emptied bodies still parse.

const APPEND_AT_END_INDEX: int = -1
const BRANCH_SOURCE: String = "func a() -> void:\n\tif is_ready:\n\t\tprint(1)\n\n\t# fallback\n\telse:\n\t\tprint(2)\n\tprint(3)\n\n\nfunc b() -> void:\n\tpass\n"

var _assert_true: Callable
var _assert_equals: Callable
var _catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()
var _adapter: BetterDotBlocksGdscriptAdapter = BetterDotBlocksGdscriptAdapter.new()
var _tree_editor: BetterDotBlocksTreeEditor = BetterDotBlocksTreeEditor.new()


func run_checks(assert_true: Callable, assert_equals: Callable) -> void:
	_assert_true = assert_true
	_assert_equals = assert_equals
	_verify_deleting_if_takes_its_branches()
	_verify_moving_if_takes_its_branches()
	_verify_nothing_lands_between_branches()
	_verify_out_of_context_moves_are_refused()
	_verify_emptied_bodies_still_parse()
	_verify_class_level_drops_leave_the_function()
	_verify_script_headers_go_to_the_top()


func _verify_deleting_if_takes_its_branches() -> void:
	var workspace: BetterDotBlocksWorkspaceState = _load(BRANCH_SOURCE)
	_tree_editor.delete_node_by_id(workspace, _child(workspace, 0, 0).identity.node_id)
	_assert_equals.call(_write(workspace), "func a() -> void:\n\tprint(3)\n\n\nfunc b() -> void:\n\tpass\n", "Deleting an if deletes its else and what sits between")
	workspace = _load(BRANCH_SOURCE)
	workspace.document.selected_node_id = _child(workspace, 0, 0).identity.node_id
	var copied_source: String = BetterDotBlocksBlockClipboardTransfer.new().copy_selection_as_source(workspace)
	_assert_true.call(copied_source.contains("else:\n\tprint(2)"), "Copying an if copies its else")


func _verify_moving_if_takes_its_branches() -> void:
	var workspace: BetterDotBlocksWorkspaceState = _load(BRANCH_SOURCE)
	var second_function_id: int = _root(workspace, "function_typed", 1).identity.node_id
	var has_moved: bool = _tree_editor.relocate_existing_node(workspace, _child(workspace, 0, 0).identity.node_id, second_function_id, 0)
	_assert_true.call(has_moved, "An if can be dragged on its own")
	_assert_equals.call(_write(workspace), "func a() -> void:\n\tprint(3)\n\n\nfunc b() -> void:\n\tif is_ready:\n\t\tprint(1)\n\n\t# fallback\n\telse:\n\t\tprint(2)\n", "Dragging an if alone brings its else")
	_assert_true.call(_compiles(_write(workspace)), "The script still compiles after the move")


func _verify_nothing_lands_between_branches() -> void:
	var workspace: BetterDotBlocksWorkspaceState = _load(BRANCH_SOURCE)
	var function_id: int = _root(workspace, "function_typed", 0).identity.node_id
	var print_template: BetterDotBlocksTemplate = _catalog.find_template_by_id(BetterDotBlocksPaletteCatalog.TEMPLATE_PRINT)
	_tree_editor.insert_template_at_position(workspace, print_template, function_id, 1, _catalog, false)
	_assert_true.call(_write(workspace).contains("\telse:\n\t\tprint(2)\n\tprint(\"hello\")\n\tprint(3)"), "A block dropped between if and else goes after the else")
	workspace.document.selected_node_id = _child(workspace, 0, 0).identity.node_id
	BetterDotBlocksBlockClipboardTransfer.new().paste_source(workspace, "print(9)\n", _catalog)
	_assert_true.call(_write(workspace).contains("\t\tprint(2)\n\tprint(9)\n"), "Pasting below an if lands after its else")


func _verify_out_of_context_moves_are_refused() -> void:
	var workspace: BetterDotBlocksWorkspaceState = _load(BRANCH_SOURCE)
	var second_function_id: int = _root(workspace, "function_typed", 1).identity.node_id
	var else_id: int = _child(workspace, 0, 3).identity.node_id
	_assert_true.call(not _tree_editor.relocate_existing_node(workspace, else_id, second_function_id, 0), "An else cannot be dragged where no if precedes it")
	_assert_equals.call(_write(workspace), BRANCH_SOURCE, "A refused move leaves the script untouched")
	var first_function_id: int = _root(workspace, "function_typed", 0).identity.node_id
	_assert_true.call(not _tree_editor.relocate_existing_node(workspace, first_function_id, second_function_id, 0), "A function cannot be dragged into another function")
	var property_source: String = "var hp: int = 0:\n\tset(value):\n\t\thp = value\n\n\nfunc a() -> void:\n\tpass\n"
	workspace = _load(property_source)
	var setter_id: int = _child(workspace, 0, 0).identity.node_id
	_assert_true.call(not _tree_editor.relocate_existing_node(workspace, setter_id, _root(workspace, "function_typed", 0).identity.node_id, 0), "A setter cannot leave its property")
	var print_template: BetterDotBlocksTemplate = _catalog.find_template_by_id(BetterDotBlocksPaletteCatalog.TEMPLATE_PRINT)
	var print_node: BetterDotBlocksNode = _tree_editor.insert_template_at_position(workspace, print_template, _root(workspace, "function_typed", 0).identity.node_id, 0, _catalog, false)[0]
	_assert_true.call(not _tree_editor.relocate_existing_node(workspace, print_node.identity.node_id, workspace.document.root_blocks[0].identity.node_id, 0), "A statement cannot be dropped among a property's accessors")


func _verify_emptied_bodies_still_parse() -> void:
	var workspace: BetterDotBlocksWorkspaceState = _load("func a() -> void:\n\tprint(1)\n\t# keep this note\n")
	_tree_editor.delete_node_by_id(workspace, _child(workspace, 0, 0).identity.node_id)
	_assert_equals.call(_write(workspace), "func a() -> void:\n\t# keep this note\n\tpass\n", "A body left with only a comment gets pass")
	workspace = _load("var hp: int = 0:\n\tset(value):\n\t\thp = value\n")
	_tree_editor.delete_node_by_id(workspace, _child(workspace, 0, 0).identity.node_id)
	_assert_equals.call(_write(workspace), "var hp: int = 0\n", "A property without accessors loses its colon")


func _verify_class_level_drops_leave_the_function() -> void:
	var source: String = "extends Node\n\n\nfunc _ready() -> void:\n\tprint(1)\n\n\nfunc _process(_delta: float) -> void:\n\tpass\n"
	var workspace: BetterDotBlocksWorkspaceState = _load(source)
	var ready_id: int = _root(workspace, "function_ready", 0).identity.node_id
	var signal_template: BetterDotBlocksTemplate = _catalog.find_template_by_id(BetterDotBlocksPaletteCatalog.TEMPLATE_SIGNAL)
	_tree_editor.insert_template_at_position(workspace, signal_template, ready_id, 0, _catalog, false)
	_assert_true.call(_write(workspace).begins_with("extends Node\n\n\nfunc _ready() -> void:\n\tprint(1)\n\n\nsignal "), "A signal dropped inside a function goes to the top level below it")
	workspace = _load(source)
	var flag_template: BetterDotBlocksTemplate = _find_preset_writing("func _ready()")
	_assert_true.call(flag_template != null, "A preset event hat writes func _ready()")
	if flag_template == null:
		return
	_tree_editor.insert_template_at_position(workspace, flag_template, _root(workspace, "function_typed", 0).identity.node_id, 0, _catalog, false)
	_assert_equals.call(_write(workspace).count("func _ready()"), 1, "An event hat for a function the script has joins it instead of repeating it")
	_assert_true.call(_compiles(_write(workspace).trim_prefix("extends Node\n")), "The script still compiles")
	var match_workspace: BetterDotBlocksWorkspaceState = _load("func a(state: int) -> void:\n\tpass\n")
	var match_template: BetterDotBlocksTemplate = _catalog.find_template_by_id(BetterDotBlocksPaletteCatalog.TEMPLATE_MATCH)
	_tree_editor.insert_template_at_position(match_workspace, match_template, _root(match_workspace, "function_typed", 0).identity.node_id, 0, _catalog, false)
	_assert_true.call(_write(match_workspace).contains("\tmatch state:\n\t\t_:\n\t\t\tpass\n"), "An empty match holds a catch-all branch, not a bare pass")


## Godot only reads `@tool`, `extends` and `class_name` at the head of a script, and only once.
func _verify_script_headers_go_to_the_top() -> void:
	var source: String = "extends Node\n\n\nfunc _ready() -> void:\n\tprint(1)\n"
	var expected_sources_by_template_id: Dictionary = {
		BetterDotBlocksPaletteCatalog.TEMPLATE_ANNOTATION: "@tool\nextends Node\n\n\nfunc _ready() -> void:\n\tprint(1)\n",
		BetterDotBlocksPaletteCatalog.TEMPLATE_EXTENDS: "extends Node2D\n\n\nfunc _ready() -> void:\n\tprint(1)\n",
		BetterDotBlocksPaletteCatalog.TEMPLATE_CLASS_NAME: "extends Node\nclass_name PlayerController\n\n\nfunc _ready() -> void:\n\tprint(1)\n",
	}
	for template_id: String in expected_sources_by_template_id:
		var workspace: BetterDotBlocksWorkspaceState = _load(source)
		var ready_id: int = _root(workspace, "function_ready", 0).identity.node_id
		_tree_editor.insert_template_at_position(workspace, _catalog.find_template_by_id(template_id), ready_id, 0, _catalog, false)
		_assert_equals.call(_write(workspace), expected_sources_by_template_id[template_id], "A script header dropped in a function goes to the top: " + template_id)
	var headless_workspace: BetterDotBlocksWorkspaceState = _load("func a() -> void:\n\tpass\n")
	_tree_editor.insert_template_at_position(headless_workspace, _catalog.find_template_by_id(BetterDotBlocksPaletteCatalog.TEMPLATE_EXTENDS), BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID, APPEND_AT_END_INDEX, _catalog, false)
	_assert_equals.call(_write(headless_workspace), "extends Node2D\n\nfunc a() -> void:\n\tpass\n", "extends added to a script without one opens it, a blank line before the code")
	var combined_source: String = "class_name Player extends Node\n\n\nfunc a() -> void:\n\tpass\n"
	var combined_workspace: BetterDotBlocksWorkspaceState = _load(combined_source)
	_tree_editor.insert_template_at_position(combined_workspace, _catalog.find_template_by_id(BetterDotBlocksPaletteCatalog.TEMPLATE_EXTENDS), BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID, APPEND_AT_END_INDEX, _catalog, false)
	_assert_equals.call(_write(combined_workspace), "class_name Player extends Node2D\n\n\nfunc a() -> void:\n\tpass\n", "extends dropped on a one-line class_name ... extends changes its base class")
	_assert_equals.call(combined_workspace.document.selected_node_id, combined_workspace.document.root_blocks[0].identity.node_id, "The edited header line is selected")
	combined_workspace = _load(combined_source)
	_tree_editor.insert_template_at_position(combined_workspace, _catalog.find_template_by_id(BetterDotBlocksPaletteCatalog.TEMPLATE_CLASS_NAME), BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID, APPEND_AT_END_INDEX, _catalog, false)
	_assert_equals.call(_write(combined_workspace), "class_name PlayerController extends Node\n\n\nfunc a() -> void:\n\tpass\n", "class_name dropped on a one-line class_name ... extends keeps the base class")


func _find_preset_writing(code_prefix: String) -> BetterDotBlocksTemplate:
	for template_id: String in _catalog.templates_by_id:
		var template: BetterDotBlocksTemplate = _catalog.templates_by_id[template_id]
		if template_id.begins_with("yaml_") and template.format.code_pattern.begins_with(code_prefix):
			return template
	return null


func _load(source: String) -> BetterDotBlocksWorkspaceState:
	var workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	workspace.reset_document_blocks(_adapter.parse_source_into_blocks(source, _catalog), _adapter.get_last_highest_node_id())
	return workspace


func _write(workspace: BetterDotBlocksWorkspaceState) -> String:
	return _adapter.serialize_blocks_into_source(workspace.document.root_blocks)


## The occurrence_index-th top-level block made from template_id.
func _root(workspace: BetterDotBlocksWorkspaceState, template_id: String, occurrence_index: int) -> BetterDotBlocksNode:
	var seen_count: int = 0
	for root_block: BetterDotBlocksNode in workspace.document.root_blocks:
		if root_block.identity.template_id != template_id:
			continue
		if seen_count == occurrence_index:
			return root_block
		seen_count += 1
	return null


## The child at child_index in the body of the root_index-th non-blank top-level block.
func _child(workspace: BetterDotBlocksWorkspaceState, root_index: int, child_index: int) -> BetterDotBlocksNode:
	var code_roots: Array[BetterDotBlocksNode] = []
	for root_block: BetterDotBlocksNode in workspace.document.root_blocks:
		if not root_block.structure.is_blank_line:
			code_roots.append(root_block)
	return code_roots[root_index].structure.child_blocks[child_index]


func _compiles(source: String) -> bool:
	var script: GDScript = GDScript.new()
	script.source_code = "extends Node\nvar is_ready := true\n" + source
	return script.reload() == OK
