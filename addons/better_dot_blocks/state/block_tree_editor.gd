@tool
class_name BetterDotBlocksTreeEditor
extends RefCounted
## Mutates BetterDotBlocksNode trees for drag-and-drop relocation, nesting, socket drops, and YAML expansion.

const APPEND_AT_END_INDEX: int = -1


class LocatedBlockParent extends RefCounted:
	var parent_list: Array[BetterDotBlocksNode] = []
	var index_in_parent: int = -1
	var parent_container_id: int = BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID


func insert_template_into_workspace(
	workspace: BetterDotBlocksWorkspaceState,
	template: BetterDotBlocksTemplate,
	target_container_node_id: int = BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID
) -> BetterDotBlocksNode:
	var inserted_nodes: Array[BetterDotBlocksNode] = insert_template_at_position(
		workspace,
		template,
		target_container_node_id,
		APPEND_AT_END_INDEX,
		null
	)
	if inserted_nodes.is_empty():
		return null
	return inserted_nodes[0]


func insert_template_at_position(
	workspace: BetterDotBlocksWorkspaceState,
	template: BetterDotBlocksTemplate,
	target_container_node_id: int,
	insertion_index: int,
	palette_catalog: BetterDotBlocksPaletteCatalog = null
) -> Array[BetterDotBlocksNode]:
	var inserted_nodes: Array[BetterDotBlocksNode] = []
	if workspace == null or template == null:
		return inserted_nodes

	var effective_container_id: int = target_container_node_id
	if effective_container_id == BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID:
		effective_container_id = workspace.document.selected_container_node_id

	var target_list: Array[BetterDotBlocksNode] = _resolve_insertion_list(
		workspace.document.root_blocks,
		effective_container_id
	)
	_remove_single_placeholder_pass(target_list, effective_container_id)

	var nodes_to_insert: Array[BetterDotBlocksNode] = _materialize_template_nodes(
		workspace,
		template,
		palette_catalog
	)
	_splice_nodes_into_list(target_list, nodes_to_insert, insertion_index)
	workspace.mode.has_unsynced_block_changes = true
	if not nodes_to_insert.is_empty():
		var primary_node: BetterDotBlocksNode = nodes_to_insert[0]
		workspace.document.selected_node_id = primary_node.identity.node_id
	return nodes_to_insert


func relocate_existing_node(
	workspace: BetterDotBlocksWorkspaceState,
	dragged_node_id: int,
	target_container_node_id: int,
	target_insertion_index: int
) -> bool:
	if workspace == null:
		return false
	if dragged_node_id == target_container_node_id:
		return false

	var dragged_node: BetterDotBlocksNode = find_node_by_id(
		workspace.document.root_blocks,
		dragged_node_id
	)
	if dragged_node == null:
		return false
	if _contains_descendant_id(dragged_node, target_container_node_id):
		return false

	var source_location: LocatedBlockParent = _locate_parent_list(
		workspace.document.root_blocks,
		dragged_node_id,
		BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID
	)
	if source_location == null:
		return false

	var destination_list: Array[BetterDotBlocksNode] = _resolve_insertion_list(
		workspace.document.root_blocks,
		target_container_node_id
	)
	var adjusted_index: int = _compute_adjusted_relocation_index(
		source_location,
		target_container_node_id,
		destination_list.size(),
		target_insertion_index
	)

	source_location.parent_list.remove_at(source_location.index_in_parent)
	_remove_single_placeholder_pass(destination_list, target_container_node_id)
	var clamped_target: int = clampi(adjusted_index, 0, destination_list.size())
	destination_list.insert(clamped_target, dragged_node)
	workspace.document.selected_node_id = dragged_node_id
	workspace.mode.has_unsynced_block_changes = true
	return true


func drop_template_into_socket(
	workspace: BetterDotBlocksWorkspaceState,
	template: BetterDotBlocksTemplate,
	target_node_id: int,
	target_socket_index: int
) -> bool:
	if workspace == null or template == null:
		return false
	var temporary_node: BetterDotBlocksNode = BetterDotBlocksNode.create_from_template(0, template)
	var expression_text: String = BetterDotBlocksGdscriptSerializer.format_block_code(temporary_node)
	return update_socket_value(workspace, target_node_id, target_socket_index, expression_text)


func drop_existing_node_into_socket(
	workspace: BetterDotBlocksWorkspaceState,
	dragged_node_id: int,
	target_node_id: int,
	target_socket_index: int
) -> bool:
	if workspace == null or dragged_node_id == target_node_id:
		return false
	var dragged_node: BetterDotBlocksNode = find_node_by_id(
		workspace.document.root_blocks,
		dragged_node_id
	)
	if dragged_node == null or dragged_node.structure.has_indent_body:
		return false
	if _contains_descendant_id(dragged_node, target_node_id):
		return false
	var expression_text: String = BetterDotBlocksGdscriptSerializer.format_block_code(dragged_node)
	if not update_socket_value(workspace, target_node_id, target_socket_index, expression_text):
		return false
	delete_node_by_id(workspace, dragged_node_id)
	return true


func duplicate_node_by_id(
	workspace: BetterDotBlocksWorkspaceState,
	source_node_id: int
) -> BetterDotBlocksNode:
	if workspace == null:
		return null
	var location: LocatedBlockParent = _locate_parent_list(
		workspace.document.root_blocks,
		source_node_id,
		BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID
	)
	if location == null:
		return null
	var original_node: BetterDotBlocksNode = location.parent_list[location.index_in_parent]
	var cloned_node: BetterDotBlocksNode = _clone_node_recursive(workspace, original_node)
	location.parent_list.insert(location.index_in_parent + 1, cloned_node)
	workspace.document.selected_node_id = cloned_node.identity.node_id
	workspace.mode.has_unsynced_block_changes = true
	return cloned_node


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
		workspace.document.selected_container_node_id = (
			BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID
		)
	if workspace.document.selected_node_id == target_node_id:
		workspace.document.selected_node_id = BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID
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
	for block_node: BetterDotBlocksNode in blocks:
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


func _materialize_template_nodes(
	workspace: BetterDotBlocksWorkspaceState,
	template: BetterDotBlocksTemplate,
	palette_catalog: BetterDotBlocksPaletteCatalog
) -> Array[BetterDotBlocksNode]:
	var expansion_source: String = template.format.multiline_expansion_source
	if not expansion_source.is_empty() and palette_catalog != null:
		return _parse_multiline_expansion(workspace, expansion_source, palette_catalog)

	var created_nodes: Array[BetterDotBlocksNode] = []
	var primary_node: BetterDotBlocksNode = BetterDotBlocksNode.create_from_template(
		workspace.allocate_node_id(),
		template
	)
	created_nodes.append(primary_node)

	if template.structure.spawns_companion_else_block and palette_catalog != null:
		var else_template: BetterDotBlocksTemplate = palette_catalog.find_template_by_id("control_else")
		if else_template != null:
			created_nodes.append(
				BetterDotBlocksNode.create_from_template(workspace.allocate_node_id(), else_template)
			)
	return created_nodes


func _parse_multiline_expansion(
	workspace: BetterDotBlocksWorkspaceState,
	expansion_source: String,
	palette_catalog: BetterDotBlocksPaletteCatalog
) -> Array[BetterDotBlocksNode]:
	var parser: BetterDotBlocksGdscriptParser = BetterDotBlocksGdscriptParser.new()
	var parse_result: BetterDotBlocksGdscriptParser.ParseResult = parser.parse_source(
		expansion_source,
		palette_catalog,
		workspace.document.next_node_id
	)
	workspace.document.next_node_id = parse_result.highest_node_id + 1
	return parse_result.root_blocks


func _splice_nodes_into_list(
	target_list: Array[BetterDotBlocksNode],
	nodes_to_insert: Array[BetterDotBlocksNode],
	insertion_index: int
) -> void:
	if insertion_index < 0 or insertion_index >= target_list.size():
		target_list.append_array(nodes_to_insert)
		return
	for offset_index: int in range(nodes_to_insert.size()):
		target_list.insert(insertion_index + offset_index, nodes_to_insert[offset_index])


func _compute_adjusted_relocation_index(
	source_location: LocatedBlockParent,
	target_container_node_id: int,
	destination_size: int,
	requested_index: int
) -> int:
	var effective_index: int = destination_size if requested_index < 0 else requested_index
	if source_location.parent_container_id != target_container_node_id:
		return effective_index
	if source_location.index_in_parent < effective_index:
		return effective_index - 1
	return effective_index


func _contains_descendant_id(root_node: BetterDotBlocksNode, candidate_id: int) -> bool:
	if candidate_id == BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID:
		return false
	if not root_node.structure.has_indent_body:
		return false
	return find_node_by_id(root_node.structure.child_blocks, candidate_id) != null


func _locate_parent_list(
	blocks: Array[BetterDotBlocksNode],
	target_node_id: int,
	current_container_id: int
) -> LocatedBlockParent:
	for block_index: int in range(blocks.size()):
		var candidate: BetterDotBlocksNode = blocks[block_index]
		if candidate.identity.node_id == target_node_id:
			var found: LocatedBlockParent = LocatedBlockParent.new()
			found.parent_list = blocks
			found.index_in_parent = block_index
			found.parent_container_id = current_container_id
			return found
		if not candidate.structure.has_indent_body:
			continue
		var nested: LocatedBlockParent = _locate_parent_list(
			candidate.structure.child_blocks,
			target_node_id,
			candidate.identity.node_id
		)
		if nested != null:
			return nested
	return null


func _clone_node_recursive(
	workspace: BetterDotBlocksWorkspaceState,
	original_node: BetterDotBlocksNode
) -> BetterDotBlocksNode:
	var cloned_node: BetterDotBlocksNode = BetterDotBlocksNode.new()
	cloned_node.identity.node_id = workspace.allocate_node_id()
	cloned_node.identity.template_id = original_node.identity.template_id
	cloned_node.identity.category_id = original_node.identity.category_id

	var original_content: BetterDotBlocksNode.BlockNodeContent = original_node.content
	var cloned_content: BetterDotBlocksNode.BlockNodeContent = cloned_node.content
	cloned_content.shape_kind = original_content.shape_kind
	cloned_content.label_segments = original_content.label_segments.duplicate()
	cloned_content.code_pattern = original_content.code_pattern
	for original_socket: BetterDotBlocksSocketData in original_content.sockets:
		cloned_content.sockets.append(original_socket.duplicate_socket())

	var original_structure: BetterDotBlocksNode.BlockNodeStructure = original_node.structure
	var cloned_structure: BetterDotBlocksNode.BlockNodeStructure = cloned_node.structure
	cloned_structure.has_indent_body = original_structure.has_indent_body
	cloned_structure.is_blank_line = original_structure.is_blank_line
	for child_node: BetterDotBlocksNode in original_structure.child_blocks:
		cloned_structure.child_blocks.append(_clone_node_recursive(workspace, child_node))
	return cloned_node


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
	if only_child.identity.template_id == "control_pass":
		target_list.clear()


func _remove_from_list_recursive(
	blocks: Array[BetterDotBlocksNode],
	target_node_id: int
) -> bool:
	for block_index: int in range(blocks.size()):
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
	for block_index: int in range(blocks.size()):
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
