extends RefCounted
## Headless checks for block copy, paste and duplicate: blocks travel as GDScript text and land
## after the selection with fresh ids, so reopening the script gives the same source back.

const SOURCE_TEXT: String = (
	"extends Node2D\n"
	+ "\n"
	+ "func _ready() -> void:\n"
	+ "\tvar speed: float = 4.0\n"
	+ "\tif speed > 2.0:\n"
	+ "\t\tprint(speed)\n"
	+ "\n"
	+ "func _process(delta: float) -> void:\n"
	+ "\tpass\n"
)
const COPIED_IF_TEXT: String = "if speed > 2.0:\n\tprint(speed)\n"

var _assert_true: Callable
var _assert_equals: Callable
var _catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()
var _adapter: BetterDotBlocksGdscriptAdapter = BetterDotBlocksGdscriptAdapter.new()
var _transfer: BetterDotBlocksBlockClipboardTransfer = BetterDotBlocksBlockClipboardTransfer.new()


func run_checks(assert_true: Callable, assert_equals: Callable) -> void:
	_assert_true = assert_true
	_assert_equals = assert_equals
	_verify_copy_writes_unindented_source()
	_verify_paste_into_placeholder_body()
	_verify_duplicate_group()
	_verify_paste_without_selection_appends()


func _verify_copy_writes_unindented_source() -> void:
	var workspace: BetterDotBlocksWorkspaceState = _create_workspace()
	workspace.document.selected_node_id = _find_line_id(workspace, "if speed > 2.0:")
	_assert_equals.call(_transfer.copy_selection_as_source(workspace), COPIED_IF_TEXT, "copy writes the selected if block and its body unindented")


func _verify_paste_into_placeholder_body() -> void:
	var workspace: BetterDotBlocksWorkspaceState = _create_workspace()
	workspace.document.selected_node_id = _find_line_id(workspace, "pass")
	var pasted_nodes: Array[BetterDotBlocksNode] = _transfer.paste_source(workspace, COPIED_IF_TEXT, _catalog)
	_assert_equals.call(pasted_nodes.size(), 1, "pasting an if block yields one line block")
	var source_after: String = _adapter.serialize_blocks_into_source(workspace.document.root_blocks)
	_assert_true.call(source_after.ends_with("func _process(delta: float) -> void:\n\tif speed > 2.0:\n\t\tprint(speed)\n"), "paste replaces the lone pass and re-indents into the body")
	_assert_equals.call(workspace.document.selected_node_id, pasted_nodes[0].identity.node_id, "pasted block becomes the selection")
	_assert_true.call(_has_unique_ids(workspace), "pasted blocks get fresh ids")


func _verify_duplicate_group() -> void:
	var workspace: BetterDotBlocksWorkspaceState = _create_workspace()
	var variable_id: int = _find_line_id(workspace, "var speed: float = 4.0")
	var if_id: int = _find_line_id(workspace, "if speed > 2.0:")
	workspace.document.selected_node_id = variable_id
	workspace.document.selected_node_ids.assign([variable_id, if_id])
	var duplicated_nodes: Array[BetterDotBlocksNode] = _transfer.duplicate_selection(workspace, _catalog)
	_assert_equals.call(duplicated_nodes.size(), 2, "duplicating two selected blocks copies both")
	var source_after: String = _adapter.serialize_blocks_into_source(workspace.document.root_blocks)
	var expected_body: String = "\tvar speed: float = 4.0\n\tif speed > 2.0:\n\t\tprint(speed)\n"
	_assert_true.call(source_after.contains(expected_body + expected_body), "duplicate lands straight after the group")
	_assert_true.call(_has_unique_ids(workspace), "duplicated blocks get fresh ids")


func _verify_paste_without_selection_appends() -> void:
	var workspace: BetterDotBlocksWorkspaceState = _create_workspace()
	_transfer.paste_source(workspace, "\n\n\tfunc jump() -> void:\n\t\tvelocity.y = -400.0\n\n", _catalog)
	var source_after: String = _adapter.serialize_blocks_into_source(workspace.document.root_blocks)
	_assert_true.call(source_after.ends_with("\tpass\nfunc jump() -> void:\n\tvelocity.y = -400.0\n"), "indented paste with no selection is dedented and appended above the closing newline")
	_assert_equals.call(_transfer.paste_source(workspace, "   \n", _catalog).size(), 0, "blank clipboard pastes nothing")


func _create_workspace() -> BetterDotBlocksWorkspaceState:
	var workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	var parsed_blocks: Array[BetterDotBlocksNode] = _adapter.parse_source_into_blocks(SOURCE_TEXT, _catalog)
	workspace.reset_document_blocks(parsed_blocks, _adapter.get_last_highest_node_id())
	return workspace


func _find_line_id(workspace: BetterDotBlocksWorkspaceState, line_text: String) -> int:
	var found_node: BetterDotBlocksNode = _find_line_node(workspace.document.root_blocks, line_text)
	return found_node.identity.node_id if found_node != null else BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID


func _find_line_node(blocks: Array[BetterDotBlocksNode], line_text: String) -> BetterDotBlocksNode:
	for block_node: BetterDotBlocksNode in blocks:
		if BetterDotBlocksGdscriptSerializer.format_block_code(block_node) == line_text:
			return block_node
		var nested_match: BetterDotBlocksNode = _find_line_node(block_node.structure.child_blocks, line_text)
		if nested_match != null:
			return nested_match
	return null


func _has_unique_ids(workspace: BetterDotBlocksWorkspaceState) -> bool:
	var seen_ids_by_node_id: Dictionary = {}
	return _collect_unique_ids(workspace.document.root_blocks, seen_ids_by_node_id)


func _collect_unique_ids(blocks: Array[BetterDotBlocksNode], seen_ids_by_node_id: Dictionary) -> bool:
	for block_node: BetterDotBlocksNode in blocks:
		if seen_ids_by_node_id.has(block_node.identity.node_id):
			return false
		seen_ids_by_node_id[block_node.identity.node_id] = true
		if not _collect_unique_ids(block_node.structure.child_blocks, seen_ids_by_node_id):
			return false
	return true
