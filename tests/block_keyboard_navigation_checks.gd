extends RefCounted
## Headless checks for keyboard navigation of blocks: arrows walk the blocks in reading order and
## Alt+arrows swap a block with its sibling while keeping the script parseable.

const BRANCH_SOURCE: String = "func a() -> void:\n\tif is_ready:\n\t\tprint(1)\n\n\t# fallback\n\telse:\n\t\tprint(2)\n\tprint(3)\n\n\nfunc b() -> void:\n\tpass\n"
const STATEMENTS_SOURCE: String = "func a() -> void:\n\tprint(1)\n\n\tprint(2)\n\tprint(3)\n"
const FUNCTIONS_SOURCE: String = "func a() -> void:\n\tpass\n\n\nfunc b() -> void:\n\tprint(1)\n"
const UP: int = BetterDotBlocksBlockKeyboardNavigator.DIRECTION_UP
const DOWN: int = BetterDotBlocksBlockKeyboardNavigator.DIRECTION_DOWN
const NO_NODE_ID: int = BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID

var _assert_true: Callable
var _assert_equals: Callable
var _catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()
var _adapter: BetterDotBlocksGdscriptAdapter = BetterDotBlocksGdscriptAdapter.new()
var _navigator: BetterDotBlocksBlockKeyboardNavigator = BetterDotBlocksBlockKeyboardNavigator.new()


func run_checks(assert_true: Callable, assert_equals: Callable) -> void:
	_assert_true = assert_true
	_assert_equals = assert_equals
	_verify_arrows_follow_reading_order()
	_verify_arrows_stop_at_the_ends()
	_verify_alt_arrows_swap_statements()
	_verify_alt_arrows_carry_branch_chains()
	_verify_alt_arrows_swap_functions_keeping_spacing()
	_verify_refused_moves_leave_the_script_alone()
	_verify_view_switches_keep_the_line()


func _verify_arrows_follow_reading_order() -> void:
	var workspace: BetterDotBlocksWorkspaceState = _load(BRANCH_SOURCE)
	var function_a: BetterDotBlocksNode = _code_root(workspace, 0)
	var if_node: BetterDotBlocksNode = _child(workspace, 0, 0)
	_assert_equals.call(_navigator.find_neighbour_block_id(workspace, function_a.identity.node_id, DOWN), if_node.identity.node_id, "Down from a function header goes into its body")
	var first_print: BetterDotBlocksNode = if_node.structure.child_blocks[0]
	_assert_equals.call(_navigator.find_neighbour_block_id(workspace, if_node.identity.node_id, DOWN), first_print.identity.node_id, "Down from an if goes to the first block of its body")
	var comment_node: BetterDotBlocksNode = _child(workspace, 0, 2)
	_assert_equals.call(_navigator.find_neighbour_block_id(workspace, first_print.identity.node_id, DOWN), comment_node.identity.node_id, "Down skips blank lines")
	_assert_equals.call(_navigator.find_neighbour_block_id(workspace, comment_node.identity.node_id, UP), first_print.identity.node_id, "Up skips blank lines back into the previous body")
	var function_b: BetterDotBlocksNode = _code_root(workspace, 1)
	var last_print: BetterDotBlocksNode = _child(workspace, 0, 4)
	_assert_equals.call(_navigator.find_neighbour_block_id(workspace, function_b.identity.node_id, UP), last_print.identity.node_id, "Up from a function goes to the last block of the one above")


func _verify_arrows_stop_at_the_ends() -> void:
	var workspace: BetterDotBlocksWorkspaceState = _load(BRANCH_SOURCE)
	_assert_equals.call(_navigator.find_neighbour_block_id(workspace, _code_root(workspace, 0).identity.node_id, UP), NO_NODE_ID, "Up from the first block finds nothing")
	var last_pass: BetterDotBlocksNode = _child(workspace, 1, 0)
	_assert_equals.call(_navigator.find_neighbour_block_id(workspace, last_pass.identity.node_id, DOWN), NO_NODE_ID, "Down from the last block finds nothing")
	_assert_equals.call(_navigator.find_neighbour_block_id(workspace, 987654, DOWN), NO_NODE_ID, "An unknown block finds nothing")


func _verify_alt_arrows_swap_statements() -> void:
	var workspace: BetterDotBlocksWorkspaceState = _load(STATEMENTS_SOURCE)
	var first_print_id: int = _child(workspace, 0, 0).identity.node_id
	_assert_true.call(_navigator.move_block_among_siblings(workspace, first_print_id, DOWN), "Alt+Down moves a statement")
	_assert_equals.call(_write(workspace), "func a() -> void:\n\tprint(2)\n\n\tprint(1)\n\tprint(3)\n", "Alt+Down swaps past the next statement and keeps the blank line between")
	_assert_equals.call(workspace.document.selected_node_id, first_print_id, "The moved block stays selected")
	workspace = _load(STATEMENTS_SOURCE)
	_assert_true.call(_navigator.move_block_among_siblings(workspace, _child(workspace, 0, 3).identity.node_id, UP), "Alt+Up moves a statement")
	_assert_equals.call(_write(workspace), "func a() -> void:\n\tprint(1)\n\n\tprint(3)\n\tprint(2)\n", "Alt+Up swaps with the statement above")
	workspace = _load(STATEMENTS_SOURCE)
	_assert_true.call(not _navigator.move_block_among_siblings(workspace, _child(workspace, 0, 0).identity.node_id, UP), "Alt+Up at the top of a body does nothing")
	_assert_true.call(not _navigator.move_block_among_siblings(workspace, _child(workspace, 0, 3).identity.node_id, DOWN), "Alt+Down at the bottom of a body does nothing")
	_assert_equals.call(_write(workspace), STATEMENTS_SOURCE, "Moves at the edges leave the script untouched")


func _verify_alt_arrows_carry_branch_chains() -> void:
	var moved_below: String = "func a() -> void:\n\tprint(3)\n\tif is_ready:\n\t\tprint(1)\n\n\t# fallback\n\telse:\n\t\tprint(2)\n\n\nfunc b() -> void:\n\tpass\n"
	var workspace: BetterDotBlocksWorkspaceState = _load(BRANCH_SOURCE)
	_assert_true.call(_navigator.move_block_among_siblings(workspace, _child(workspace, 0, 0).identity.node_id, DOWN), "Alt+Down moves an if")
	_assert_equals.call(_write(workspace), moved_below, "An if moves with its else past the next statement")
	workspace = _load(BRANCH_SOURCE)
	_assert_true.call(_navigator.move_block_among_siblings(workspace, _child(workspace, 0, 4).identity.node_id, UP), "Alt+Up past an if chain works")
	_assert_equals.call(_write(workspace), moved_below, "Alt+Up hops over the whole if chain, not between its branches")
	_assert_true.call(_compiles(_write(workspace)), "The script still compiles after the moves")


func _verify_alt_arrows_swap_functions_keeping_spacing() -> void:
	var workspace: BetterDotBlocksWorkspaceState = _load(FUNCTIONS_SOURCE)
	_assert_true.call(_navigator.move_block_among_siblings(workspace, _code_root(workspace, 0).identity.node_id, DOWN), "Alt+Down moves a function")
	_assert_equals.call(_write(workspace), "func b() -> void:\n\tprint(1)\n\n\nfunc a() -> void:\n\tpass\n", "Functions swap and keep the two blank lines between them")
	_assert_true.call(_navigator.move_block_among_siblings(workspace, _code_root(workspace, 1).identity.node_id, UP), "Alt+Up moves a function back")
	_assert_equals.call(_write(workspace), FUNCTIONS_SOURCE, "Moving down then up restores the script")


func _verify_refused_moves_leave_the_script_alone() -> void:
	var workspace: BetterDotBlocksWorkspaceState = _load(BRANCH_SOURCE)
	var else_id: int = _child(workspace, 0, 3).identity.node_id
	_assert_true.call(not _navigator.move_block_among_siblings(workspace, else_id, DOWN), "An else cannot move below a statement that ends its chain")
	_assert_equals.call(_write(workspace), BRANCH_SOURCE, "A refused move leaves the script untouched")
	_assert_true.call(_navigator.move_block_among_siblings(workspace, else_id, UP), "An else may move above a comment between it and its if")
	_assert_true.call(not _navigator.move_block_among_siblings(workspace, else_id, UP), "An else cannot move above its if")
	_assert_true.call(_compiles(_write(workspace)), "The script still compiles after refused moves")


## The caret's line picks the block it sits in when blocks come back, and a selected block's line
## is where the caret lands in the text view.
func _verify_view_switches_keep_the_line() -> void:
	var workspace: BetterDotBlocksWorkspaceState = _load(BRANCH_SOURCE)
	var root_blocks: Array[BetterDotBlocksNode] = workspace.document.root_blocks
	_write(workspace)
	var expected_lines_by_text: Dictionary = {1: "func a() -> void:", 3: "print(1)", 4: "print(1)", 5: "# fallback", 7: "print(2)", 11: "func b() -> void:", 12: "pass"}
	for line_number: int in expected_lines_by_text:
		var node_id: int = BetterDotBlocksBlockLineLocator.find_node_id_at_line(root_blocks, line_number)
		var found_node: BetterDotBlocksNode = BetterDotBlocksTreeEditor.new().find_node_by_id(root_blocks, node_id)
		var found_text: String = "" if found_node == null else BetterDotBlocksGdscriptSerializer.format_block_code(found_node)
		_assert_equals.call(found_text, expected_lines_by_text[line_number], "The caret on line %d sits in its block" % line_number)
	var else_node: BetterDotBlocksNode = _child(workspace, 0, 3)
	_assert_equals.call(BetterDotBlocksBlockLineLocator.find_line_of_node(root_blocks, else_node.identity.node_id), 6, "A selected block's line is where the caret lands")


func _load(source: String) -> BetterDotBlocksWorkspaceState:
	var workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	workspace.reset_document_blocks(_adapter.parse_source_into_blocks(source, _catalog), _adapter.get_last_highest_node_id())
	return workspace


func _write(workspace: BetterDotBlocksWorkspaceState) -> String:
	return _adapter.serialize_blocks_into_source(workspace.document.root_blocks)


## The root_index-th non-blank top-level block.
func _code_root(workspace: BetterDotBlocksWorkspaceState, root_index: int) -> BetterDotBlocksNode:
	var code_roots: Array[BetterDotBlocksNode] = []
	for root_block: BetterDotBlocksNode in workspace.document.root_blocks:
		if not root_block.structure.is_blank_line:
			code_roots.append(root_block)
	return code_roots[root_index]


func _child(workspace: BetterDotBlocksWorkspaceState, root_index: int, child_index: int) -> BetterDotBlocksNode:
	return _code_root(workspace, root_index).structure.child_blocks[child_index]


func _compiles(source: String) -> bool:
	var script: GDScript = GDScript.new()
	script.source_code = "extends Node\nvar is_ready := true\n" + source
	return script.reload() == OK
