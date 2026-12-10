@tool
class_name BetterDotBlocksBlockGroupMover
extends RefCounted
## Decides which blocks travel together in a drag (the stack below, a single block, or the
## multi-selection) and moves or deletes such a group as one edit.

var _tree_editor: BetterDotBlocksTreeEditor = BetterDotBlocksTreeEditor.new()


## Inside a body every block below comes along, like a Scratch stack. At the script's top level a
## stack stops before the next function or class, so dragging one line never drags the rest of the file.
func resolve_drag_group(
	workspace: BetterDotBlocksWorkspaceState,
	dragged_node_id: int,
	is_single_block_drag: bool
) -> Array[int]:
	var selected_node_ids: Array[int] = workspace.document.selected_node_ids
	if selected_node_ids.size() > 1 and selected_node_ids.has(dragged_node_id):
		return order_and_normalize_group(workspace, selected_node_ids)
	var single_group: Array[int] = [dragged_node_id]
	var location: BetterDotBlocksTreeEditor.LocatedBlockParent = _tree_editor.locate_block_parent(
		workspace,
		dragged_node_id
	)
	if is_single_block_drag or location == null:
		return single_group
	var is_top_level: bool = (
		location.parent_container_id == BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID
	)
	if is_top_level and location.parent_list[location.index_in_parent].structure.has_indent_body:
		return single_group
	return _collect_stack_from(location, is_top_level)


func _collect_stack_from(location: BetterDotBlocksTreeEditor.LocatedBlockParent, is_top_level: bool) -> Array[int]:
	var stack_nodes: Array[BetterDotBlocksNode] = []
	for list_index: int in range(location.index_in_parent, location.parent_list.size()):
		var candidate: BetterDotBlocksNode = location.parent_list[list_index]
		if is_top_level and list_index > location.index_in_parent and candidate.structure.has_indent_body:
			break
		stack_nodes.append(candidate)
	# Blank lines trailing the stack belong to the gap before whatever comes next.
	while stack_nodes.size() > 1 and stack_nodes[stack_nodes.size() - 1].structure.is_blank_line:
		stack_nodes.pop_back()
	var stack_node_ids: Array[int] = []
	for stack_node: BetterDotBlocksNode in stack_nodes:
		stack_node_ids.append(stack_node.identity.node_id)
	return stack_node_ids


## Document order, without blocks already carried inside another member's body or sockets. An
## `if` brings its `elif` and `else` branches, which cannot stand without it.
func order_and_normalize_group(workspace: BetterDotBlocksWorkspaceState, node_ids: Array[int]) -> Array[int]:
	var wanted_ids_by_node_id: Dictionary = {}
	for node_id: int in node_ids:
		wanted_ids_by_node_id[node_id] = true
		_add_branch_followers(workspace, node_id, wanted_ids_by_node_id)
	var ordered_ids: Array[int] = []
	_collect_outermost_in_order(workspace.document.root_blocks, wanted_ids_by_node_id, ordered_ids)
	return ordered_ids


func _add_branch_followers(workspace: BetterDotBlocksWorkspaceState, node_id: int, wanted_ids_by_node_id: Dictionary) -> void:
	var location: BetterDotBlocksTreeEditor.LocatedBlockParent = _tree_editor.locate_block_parent(workspace, node_id)
	if location == null:
		return
	for follower: BetterDotBlocksNode in BetterDotBlocksBranchChain.collect_followers(location.parent_list, location.index_in_parent):
		wanted_ids_by_node_id[follower.identity.node_id] = true


func _collect_outermost_in_order(
	blocks: Array[BetterDotBlocksNode],
	wanted_ids_by_node_id: Dictionary,
	ordered_ids: Array[int]
) -> void:
	for block_node: BetterDotBlocksNode in blocks:
		if wanted_ids_by_node_id.has(block_node.identity.node_id):
			ordered_ids.append(block_node.identity.node_id)
			continue
		for socket_entry: BetterDotBlocksSocketData in block_node.content.sockets:
			if socket_entry.has_nested_block():
				var nested_blocks: Array[BetterDotBlocksNode] = [socket_entry.nested_block]
				_collect_outermost_in_order(nested_blocks, wanted_ids_by_node_id, ordered_ids)
		_collect_outermost_in_order(block_node.structure.child_blocks, wanted_ids_by_node_id, ordered_ids)


## insertion_index counts positions in the destination list as it is before the group is lifted out.
func relocate_group(
	workspace: BetterDotBlocksWorkspaceState,
	node_ids: Array[int],
	target_container_node_id: int,
	insertion_index: int
) -> bool:
	if node_ids.size() == 1:
		return _tree_editor.relocate_existing_node(workspace, node_ids[0], target_container_node_id, insertion_index)
	var group_nodes: Array[BetterDotBlocksNode] = _find_line_nodes(workspace, order_and_normalize_group(workspace, node_ids))
	if group_nodes.is_empty() or _is_target_inside_group(group_nodes, target_container_node_id):
		return false
	var destination_list: Array[BetterDotBlocksNode] = _tree_editor.resolve_insertion_list(
		workspace,
		target_container_node_id
	)
	var adjusted_index: int = _count_positions_left_after_lift(destination_list, group_nodes, insertion_index)
	if not _can_place_group(workspace, group_nodes, destination_list, target_container_node_id, adjusted_index):
		return false
	# Lifting a block out must not reset the nested drop target when that target is the block itself.
	var selected_container_node_id: int = workspace.document.selected_container_node_id
	for group_node: BetterDotBlocksNode in group_nodes:
		_tree_editor.delete_node_by_id(workspace, group_node.identity.node_id)
	workspace.document.selected_container_node_id = selected_container_node_id
	_tree_editor.remove_placeholder_pass_before_insert(destination_list, target_container_node_id)
	var clamped_index: int = BetterDotBlocksTreeEditor.settle_insertion_index(
		workspace, destination_list, clampi(adjusted_index, 0, destination_list.size()), group_nodes[0]
	)
	for group_offset: int in range(group_nodes.size()):
		destination_list.insert(clamped_index + group_offset, group_nodes[group_offset])
	workspace.document.selected_node_id = group_nodes[0].identity.node_id
	workspace.mode.has_unsynced_block_changes = true
	return true


func _can_place_group(
	workspace: BetterDotBlocksWorkspaceState,
	group_nodes: Array[BetterDotBlocksNode],
	destination_list: Array[BetterDotBlocksNode],
	target_container_node_id: int,
	adjusted_index: int
) -> bool:
	var remaining_list: Array[BetterDotBlocksNode] = []
	for list_node: BetterDotBlocksNode in destination_list:
		if not group_nodes.has(list_node):
			remaining_list.append(list_node)
	var destination_parent: BetterDotBlocksNode = _tree_editor.find_node_by_id(workspace.document.root_blocks, target_container_node_id)
	return BetterDotBlocksPlacementRules.can_place(group_nodes, destination_parent, remaining_list, clampi(adjusted_index, 0, remaining_list.size()))


func delete_group(workspace: BetterDotBlocksWorkspaceState, node_ids: Array[int]) -> bool:
	var has_deleted_any: bool = false
	for node_id: int in order_and_normalize_group(workspace, node_ids):
		has_deleted_any = _tree_editor.delete_node_by_id(workspace, node_id) or has_deleted_any
	if has_deleted_any:
		workspace.document.selected_node_ids.clear()
		workspace.document.selected_node_id = BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID
	return has_deleted_any


## Only line blocks move as a group; a socket-nested member keeps its socket.
func _find_line_nodes(workspace: BetterDotBlocksWorkspaceState, node_ids: Array[int]) -> Array[BetterDotBlocksNode]:
	var line_nodes: Array[BetterDotBlocksNode] = []
	for node_id: int in node_ids:
		var location: BetterDotBlocksTreeEditor.LocatedBlockParent = _tree_editor.locate_block_parent(workspace, node_id)
		if location != null:
			line_nodes.append(location.parent_list[location.index_in_parent])
	return line_nodes


static func _is_target_inside_group(group_nodes: Array[BetterDotBlocksNode], target_container_node_id: int) -> bool:
	if target_container_node_id == BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID:
		return false
	var tree_editor: BetterDotBlocksTreeEditor = BetterDotBlocksTreeEditor.new()
	for group_node: BetterDotBlocksNode in group_nodes:
		var single_node_list: Array[BetterDotBlocksNode] = [group_node]
		if tree_editor.find_node_by_id(single_node_list, target_container_node_id) != null:
			return true
	return false


static func _count_positions_left_after_lift(
	destination_list: Array[BetterDotBlocksNode],
	group_nodes: Array[BetterDotBlocksNode],
	insertion_index: int
) -> int:
	var effective_index: int = destination_list.size() if insertion_index < 0 else insertion_index
	var lifted_before_count: int = 0
	for list_index: int in range(mini(effective_index, destination_list.size())):
		if group_nodes.has(destination_list[list_index]):
			lifted_before_count += 1
	return effective_index - lifted_before_count
