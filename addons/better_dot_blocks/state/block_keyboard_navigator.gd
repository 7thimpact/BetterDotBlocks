@tool
class_name BetterDotBlocksBlockKeyboardNavigator
extends RefCounted
## Arrow-key navigation and Alt+arrow moves for the block canvas, kept free of controls so the
## view only applies the answer and the rules can be checked headlessly.

const DIRECTION_UP: int = -1
const DIRECTION_DOWN: int = 1
const NOT_FOUND_INDEX: int = -1

var _tree_editor: BetterDotBlocksTreeEditor = BetterDotBlocksTreeEditor.new()
var _group_mover: BetterDotBlocksBlockGroupMover = BetterDotBlocksBlockGroupMover.new()


## The block above (DIRECTION_UP) or below (DIRECTION_DOWN) node_id in reading order, or
## NO_SELECTED_NODE_ID past either end. A value block in a socket steps out to its line first.
func find_neighbour_block_id(workspace: BetterDotBlocksWorkspaceState, node_id: int, direction: int) -> int:
	var line_block_id: int = resolve_line_block_id(workspace, node_id)
	if line_block_id != node_id and direction == DIRECTION_UP:
		return line_block_id
	var reading_order: Array[int] = list_block_ids_in_reading_order(workspace.document.root_blocks)
	var current_index: int = reading_order.find(line_block_id)
	if current_index == NOT_FOUND_INDEX:
		return BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID
	var neighbour_index: int = current_index + direction
	if neighbour_index < 0 or neighbour_index >= reading_order.size():
		return BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID
	return reading_order[neighbour_index]


## Depth first, the way the script reads: a C-block's header, its body, then what follows it.
## Blank lines are skipped because they cannot be edited as blocks.
static func list_block_ids_in_reading_order(blocks: Array[BetterDotBlocksNode]) -> Array[int]:
	var ordered_block_ids: Array[int] = []
	_append_in_reading_order(blocks, ordered_block_ids)
	return ordered_block_ids


static func _append_in_reading_order(blocks: Array[BetterDotBlocksNode], ordered_block_ids: Array[int]) -> void:
	for block_node: BetterDotBlocksNode in blocks:
		if block_node.structure.is_blank_line:
			continue
		ordered_block_ids.append(block_node.identity.node_id)
		_append_in_reading_order(block_node.structure.child_blocks, ordered_block_ids)


## The line block holding node_id: itself for a line block, the line whose socket nests it for a
## value block, or NO_SELECTED_NODE_ID when the id is not in the document.
func resolve_line_block_id(workspace: BetterDotBlocksWorkspaceState, node_id: int) -> int:
	var current_node_id: int = node_id
	while _tree_editor.locate_block_parent(workspace, current_node_id) == null:
		var located_socket: BetterDotBlocksTreeEditor.LocatedSocket = _tree_editor.locate_socket_holding(
			workspace.document.root_blocks,
			current_node_id
		)
		if located_socket == null:
			return BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID
		current_node_id = located_socket.owner_node.identity.node_id
	return current_node_id


## Swaps the block (with the `elif`/`else` branches it carries) with its nearest non-blank sibling
## in direction, as one edit. Blank lines between the two stay between them, so spacing such as
## the two empty lines between functions survives. Returns false at the edge of the body or when
## the placement rules refuse the move.
func move_block_among_siblings(workspace: BetterDotBlocksWorkspaceState, node_id: int, direction: int) -> bool:
	var location: BetterDotBlocksTreeEditor.LocatedBlockParent = _tree_editor.locate_block_parent(workspace, node_id)
	if location == null:
		return false
	var parent_list: Array[BetterDotBlocksNode] = location.parent_list
	var group_start_index: int = location.index_in_parent
	var group_end_index: int = BetterDotBlocksBranchChain.find_chain_end(parent_list, group_start_index)
	var neighbour_index: int = find_code_sibling_index(parent_list, group_end_index if direction == DIRECTION_DOWN else group_start_index, direction)
	if neighbour_index == NOT_FOUND_INDEX:
		return false
	var gap_node_ids: Array[int] = _collect_blank_ids_between(parent_list, group_start_index, group_end_index, neighbour_index)
	var insertion_index: int = BetterDotBlocksBranchChain.find_chain_end(parent_list, neighbour_index) + 1
	if direction == DIRECTION_UP:
		insertion_index = find_chain_start_index(parent_list, neighbour_index)
	if not _tree_editor.relocate_existing_node(workspace, node_id, location.parent_container_id, insertion_index):
		return false
	_restore_gap_between(workspace, gap_node_ids, node_id, location.parent_container_id, direction)
	return true


## The nearest non-blank block from start_index (exclusive) in direction, or NOT_FOUND_INDEX.
static func find_code_sibling_index(block_list: Array[BetterDotBlocksNode], start_index: int, direction: int) -> int:
	var list_index: int = start_index + direction
	while list_index >= 0 and list_index < block_list.size():
		if not block_list[list_index].structure.is_blank_line:
			return list_index
		list_index += direction
	return NOT_FOUND_INDEX


## An `elif` or `else` belongs to the `if` that opens its chain, so moving past it means moving
## past the whole chain.
static func find_chain_start_index(block_list: Array[BetterDotBlocksNode], branch_index: int) -> int:
	if not BetterDotBlocksBranchChain.is_continuation(block_list[branch_index]):
		return branch_index
	for candidate_index: int in range(branch_index - 1, NOT_FOUND_INDEX, -1):
		if BetterDotBlocksBranchChain.find_chain_end(block_list, candidate_index) >= branch_index:
			return candidate_index
	return branch_index


static func _collect_blank_ids_between(
	block_list: Array[BetterDotBlocksNode],
	group_start_index: int,
	group_end_index: int,
	neighbour_index: int
) -> Array[int]:
	var first_index: int = mini(group_end_index, neighbour_index) + 1
	var last_index: int = maxi(group_start_index, neighbour_index) - 1
	var blank_node_ids: Array[int] = []
	for list_index: int in range(first_index, last_index + 1):
		blank_node_ids.append(block_list[list_index].identity.node_id)
	return blank_node_ids


## After the move the blank lines that separated the two blocks sit on the far side of the moved
## block; putting them back between the pair keeps the script's spacing where the user had it.
func _restore_gap_between(
	workspace: BetterDotBlocksWorkspaceState,
	gap_node_ids: Array[int],
	moved_node_id: int,
	container_node_id: int,
	direction: int
) -> void:
	if gap_node_ids.is_empty():
		return
	var moved_location: BetterDotBlocksTreeEditor.LocatedBlockParent = _tree_editor.locate_block_parent(workspace, moved_node_id)
	var gap_insertion_index: int = moved_location.index_in_parent
	if direction == DIRECTION_UP:
		gap_insertion_index = BetterDotBlocksBranchChain.find_chain_end(moved_location.parent_list, moved_location.index_in_parent) + 1
	_group_mover.relocate_group(workspace, gap_node_ids, container_node_id, gap_insertion_index)
	workspace.document.selected_node_id = moved_node_id
