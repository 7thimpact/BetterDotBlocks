@tool
class_name BetterDotBlocksTreeEditor
extends RefCounted
## Mutates BetterDotBlocksNode trees for palette insertion, socket edits, reordering, and deletion.


func insert_template_into_workspace(
	workspace: BetterDotBlocksWorkspaceState,
	template: BetterDotBlocksTemplate,
	target_container_node_id: int = BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID
) -> BetterDotBlocksNode:
	if template == null:
		return null

	var created_node: BetterDotBlocksNode = BetterDotBlocksNode.create_from_template(
		workspace.allocate_node_id(),
		template
	)
	var effective_container_id: int = target_container_node_id
	if effective_container_id == BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID:
		effective_container_id = workspace.document.selected_container_node_id

	var target_list: Array[BetterDotBlocksNode] = _resolve_insertion_list(
		workspace.document.root_blocks,
		effective_container_id
	)
	_remove_single_placeholder_pass(target_list, effective_container_id)
	target_list.append(created_node)
	workspace.mode.has_unsynced_block_changes = true
	return created_node


func update_socket_value(
	workspace: BetterDotBlocksWorkspaceState,
	target_node_id: int,
	socket_index: int,
	updated_text: String
) -> bool:
	var found_node: BetterDotBlocksNode = find_node_by_id(
		workspace.document.root_blocks,
		target_node_id
	)
	if found_node == null:
		return false
	var sockets: Array[BetterDotBlocksSocketData] = found_node.content.sockets
	if socket_index < 0 or socket_index >= sockets.size():
		return false

	var target_socket: BetterDotBlocksSocketData = sockets[socket_index]
	target_socket.current_text = updated_text
	workspace.mode.has_unsynced_block_changes = true
	return true


func delete_node_by_id(
	workspace: BetterDotBlocksWorkspaceState,
	target_node_id: int
) -> bool:
	var was_deleted: bool = _remove_from_list_recursive(
		workspace.document.root_blocks,
		target_node_id
	)
	if not was_deleted:
		return false

	if workspace.document.selected_container_node_id == target_node_id:
		workspace.document.selected_container_node_id = BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID
	workspace.mode.has_unsynced_block_changes = true
	return true


func move_node_within_parent(
	workspace: BetterDotBlocksWorkspaceState,
	target_node_id: int,
	direction_offset: int
) -> bool:
	var was_moved: bool = _move_in_list_recursive(
		workspace.document.root_blocks,
		target_node_id,
		direction_offset
	)
	if was_moved:
		workspace.mode.has_unsynced_block_changes = true
	return was_moved


func find_node_by_id(
	blocks: Array[BetterDotBlocksNode],
	target_node_id: int
) -> BetterDotBlocksNode:
	for block_node in blocks:
		if block_node.identity.node_id == target_node_id:
			return block_node
		if not block_node.structure.has_indent_body:
			continue
		var nested_match: BetterDotBlocksNode = find_node_by_id(
			block_node.structure.child_blocks,
			target_node_id
		)
		if nested_match != null:
			return nested_match
	return null


func _resolve_insertion_list(
	root_blocks: Array[BetterDotBlocksNode],
	container_node_id: int
) -> Array[BetterDotBlocksNode]:
	if container_node_id == BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID:
		return root_blocks
	var container_node: BetterDotBlocksNode = find_node_by_id(root_blocks, container_node_id)
	if container_node == null or not container_node.structure.has_indent_body:
		return root_blocks
	return container_node.structure.child_blocks


func _remove_single_placeholder_pass(
	target_list: Array[BetterDotBlocksNode],
	container_node_id: int
) -> void:
	if container_node_id == BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID:
		return
	if target_list.size() != 1:
		return
	var only_child: BetterDotBlocksNode = target_list[0]
	if only_child.identity.template_id == BetterDotBlocksPaletteCatalog.TEMPLATE_PASS:
		target_list.clear()


func _remove_from_list_recursive(
	blocks: Array[BetterDotBlocksNode],
	target_node_id: int
) -> bool:
	for block_index in range(blocks.size()):
		var candidate: BetterDotBlocksNode = blocks[block_index]
		if candidate.identity.node_id == target_node_id:
			blocks.remove_at(block_index)
			return true
		if not candidate.structure.has_indent_body:
			continue
		if _remove_from_list_recursive(candidate.structure.child_blocks, target_node_id):
			return true
	return false


func _move_in_list_recursive(
	blocks: Array[BetterDotBlocksNode],
	target_node_id: int,
	direction_offset: int
) -> bool:
	for block_index in range(blocks.size()):
		var candidate: BetterDotBlocksNode = blocks[block_index]
		if candidate.identity.node_id == target_node_id:
			return _swap_with_visible_neighbor(blocks, block_index, direction_offset)
		if not candidate.structure.has_indent_body:
			continue
		if _move_in_list_recursive(candidate.structure.child_blocks, target_node_id, direction_offset):
			return true
	return false


func _swap_with_visible_neighbor(
	blocks: Array[BetterDotBlocksNode],
	source_index: int,
	direction_offset: int
) -> bool:
	var source_node: BetterDotBlocksNode = blocks[source_index]
	var step: int = 1 if direction_offset >= 0 else -1
	var neighbor_index: int = source_index + step
	while neighbor_index >= 0 and neighbor_index < blocks.size():
		var neighbor_node: BetterDotBlocksNode = blocks[neighbor_index]
		if not neighbor_node.structure.is_blank_line:
			blocks[source_index] = neighbor_node
			blocks[neighbor_index] = source_node
			return true
		neighbor_index += step
	return false
