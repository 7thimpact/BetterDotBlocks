@tool
class_name BetterDotBlocksBlockLineLocator
extends RefCounted
## Finds blocks by the script line they start on, so switching between the text and block views
## keeps the user's place. Line numbers are the 1-based ones the serializer last recorded.

const NO_LINE_NUMBER: int = 0


## The block the caret sits in: the deepest non-blank block starting at or above the line.
static func find_node_id_at_line(blocks: Array[BetterDotBlocksNode], line_number: int) -> int:
	var found_node: BetterDotBlocksNode = _find_last_starting_at_or_before(blocks, line_number)
	if found_node == null:
		return BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID
	return found_node.identity.node_id


static func find_line_of_node(blocks: Array[BetterDotBlocksNode], node_id: int) -> int:
	for block_node: BetterDotBlocksNode in blocks:
		if block_node.identity.node_id == node_id:
			return block_node.structure.line_number
		var child_line_number: int = find_line_of_node(block_node.structure.child_blocks, node_id)
		if child_line_number != NO_LINE_NUMBER:
			return child_line_number
	return NO_LINE_NUMBER


static func _find_last_starting_at_or_before(blocks: Array[BetterDotBlocksNode], line_number: int) -> BetterDotBlocksNode:
	var found_node: BetterDotBlocksNode = null
	for block_node: BetterDotBlocksNode in blocks:
		if block_node.structure.line_number > line_number:
			break
		if not block_node.structure.is_blank_line:
			found_node = block_node
	if found_node == null:
		return null
	var deeper_node: BetterDotBlocksNode = _find_last_starting_at_or_before(found_node.structure.child_blocks, line_number)
	return deeper_node if deeper_node != null else found_node
