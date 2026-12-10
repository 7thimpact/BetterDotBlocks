@tool
class_name BetterDotBlocksTreeEditor
extends RefCounted
## Mutates BetterDotBlocksNode trees for drag-and-drop relocation, nesting, socket drops, and YAML expansion.

const APPEND_AT_END_INDEX: int = -1
## The one header that must come before every other line, `extends` and `class_name` included.
const SCRIPT_FIRST_HEADER_KEYWORD: String = "@tool"
const EXTENDS_HEADER_KEYWORD: String = "extends"
const CLASS_NAME_HEADER_KEYWORD: String = "class_name"
## Joins the class name and base class in a one-line `class_name Player extends Base`.
const COMBINED_HEADER_SEPARATOR: String = " extends "
const FUNCTION_NAME_PATTERN: String = "^(?:static\\s+)?func\\s+(\\w+)"
const STATEMENT_KEYWORD_PATTERN: String = (
	"^(var|const|return|pass|break|continue|extends|class_name|signal|enum|func|static|class"
	+ "|if|elif|else|for|while|match)\\b"
)
const STRING_LITERAL_PATTERN: String = "\"(?:[^\"\\\\]|\\\\.)*\"|'(?:[^'\\\\]|\\\\.)*'"
# Matches "=", ":=" and "+=" style assignments while leaving "==", "!=", "<=" and ">=" alone.
const ASSIGNMENT_OPERATOR_PATTERN: String = "(?<![=!<>])=(?!=)"
const ANNOTATION_PREFIX: String = "@"
const COMMENT_PREFIX: String = "#"


class LocatedBlockParent extends RefCounted:
	var parent_list: Array[BetterDotBlocksNode] = []
	var index_in_parent: int = -1
	var parent_container_id: int = BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID


## Where a nested value block sits: the block owning the socket and the socket's index.
class LocatedSocket extends RefCounted:
	var owner_node: BetterDotBlocksNode = null
	var socket_index: int = -1

	func get_socket() -> BetterDotBlocksSocketData:
		return owner_node.content.sockets[socket_index]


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
	palette_catalog: BetterDotBlocksPaletteCatalog = null,
	can_redirect_to_selected_container: bool = true
) -> Array[BetterDotBlocksNode]:
	var inserted_nodes: Array[BetterDotBlocksNode] = []
	if workspace == null or template == null:
		return inserted_nodes

	# Positional drops name their exact list, so only click-insertion follows the selected target.
	var effective_container_id: int = target_container_node_id
	var is_top_level_target: bool = (
		effective_container_id == BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID
	)
	if is_top_level_target and can_redirect_to_selected_container:
		effective_container_id = workspace.document.selected_container_node_id

	var target_list: Array[BetterDotBlocksNode] = _resolve_insertion_list(
		workspace.document.root_blocks,
		effective_container_id
	)
	var nodes_to_insert: Array[BetterDotBlocksNode] = _materialize_template_nodes(
		workspace,
		template,
		palette_catalog
	)
	if nodes_to_insert.is_empty():
		return nodes_to_insert
	var existing_function: BetterDotBlocksNode = _find_same_named_function(workspace, nodes_to_insert[0], effective_container_id)
	if existing_function != null:
		_merge_into_existing_function(existing_function, nodes_to_insert[0])
		nodes_to_insert.clear()
		nodes_to_insert.append(existing_function)
	else:
		_place_inserted_nodes(workspace, target_list, nodes_to_insert, effective_container_id, insertion_index)
	workspace.mode.has_unsynced_block_changes = true
	workspace.document.selected_node_id = nodes_to_insert[0].identity.node_id
	return nodes_to_insert


## A class can declare a function once, so an event hat such as "when green flag clicked" dropped
## into a script that already has `_ready` adds its blocks to that `_ready` instead of a second one.
func _find_same_named_function(
	workspace: BetterDotBlocksWorkspaceState,
	new_node: BetterDotBlocksNode,
	container_node_id: int
) -> BetterDotBlocksNode:
	var function_name: String = _read_function_name(new_node)
	if function_name.is_empty():
		return null
	var class_body: Array[BetterDotBlocksNode] = workspace.document.root_blocks
	var container_node: BetterDotBlocksNode = find_node_by_id(workspace.document.root_blocks, container_node_id)
	if container_node != null and BetterDotBlocksPlacementRules.is_class_body(container_node):
		class_body = container_node.structure.child_blocks
	for class_member: BetterDotBlocksNode in class_body:
		if class_member.structure.has_indent_body and _read_function_name(class_member) == function_name:
			return class_member
	return null


static func _read_function_name(block_node: BetterDotBlocksNode) -> String:
	var first_line: String = BetterDotBlocksGdscriptSerializer.format_block_code(block_node).get_slice("\n", 0)
	var name_match: RegExMatch = _get_function_name_regex().search(first_line)
	return "" if name_match == null else name_match.get_string(1)


static var _function_name_regex: RegEx = null


static func _get_function_name_regex() -> RegEx:
	if _function_name_regex == null:
		_function_name_regex = RegEx.create_from_string(FUNCTION_NAME_PATTERN)
	return _function_name_regex


func _merge_into_existing_function(existing_function: BetterDotBlocksNode, new_function: BetterDotBlocksNode) -> void:
	var added_blocks: Array[BetterDotBlocksNode] = []
	for new_child: BetterDotBlocksNode in new_function.structure.child_blocks:
		if new_child.identity.template_id != "control_pass" and not new_child.structure.is_blank_line:
			added_blocks.append(new_child)
	if added_blocks.is_empty():
		return
	_remove_single_placeholder_pass(existing_function.structure.child_blocks, existing_function.identity.node_id)
	existing_function.structure.child_blocks.append_array(added_blocks)


## Class-level blocks dropped in a function body go to the top level below it, two blank lines apart.
func _place_inserted_nodes(
	workspace: BetterDotBlocksWorkspaceState,
	target_list: Array[BetterDotBlocksNode],
	nodes_to_insert: Array[BetterDotBlocksNode],
	container_node_id: int,
	insertion_index: int
) -> void:
	if nodes_to_insert.size() == 1 and _place_script_header(workspace, nodes_to_insert):
		return
	var placed_nodes: Array[BetterDotBlocksNode] = nodes_to_insert.duplicate()
	var effective_list: Array[BetterDotBlocksNode] = target_list
	var effective_index: int = insertion_index
	if _must_leave_body(workspace, nodes_to_insert[0], container_node_id):
		effective_list = workspace.document.root_blocks
		effective_index = _find_top_level_index_after(workspace, container_node_id)
		placed_nodes.push_front(_create_blank_line(workspace))
		placed_nodes.push_front(_create_blank_line(workspace))
	else:
		_remove_single_placeholder_pass(target_list, container_node_id)
	effective_index = settle_insertion_index(workspace, effective_list, effective_index, nodes_to_insert[0])
	_splice_nodes_into_list(effective_list, placed_nodes, effective_index)


## `@tool`, `extends`, `class_name` and the other script headers are only valid at the top of the
## script, so they go there wherever they are dropped. One already there of the same kind is
## replaced, since Godot refuses two (dropping `extends Node2D` changes the base class).
## The header placed (or the line it was merged into) becomes nodes_to_insert[0], so it is selected.
func _place_script_header(workspace: BetterDotBlocksWorkspaceState, nodes_to_insert: Array[BetterDotBlocksNode]) -> bool:
	var header_node: BetterDotBlocksNode = nodes_to_insert[0]
	var header_keyword: String = BetterDotBlocksPlacementRules.find_script_header_keyword(header_node)
	if header_keyword.is_empty():
		return false
	var root_blocks: Array[BetterDotBlocksNode] = workspace.document.root_blocks
	var combined_header: BetterDotBlocksNode = _merge_into_combined_header(root_blocks, header_node, header_keyword)
	if combined_header != null:
		nodes_to_insert[0] = combined_header
		return true
	var header_end_index: int = 0
	for root_index: int in range(root_blocks.size()):
		var existing_keyword: String = BetterDotBlocksPlacementRules.find_script_header_keyword(root_blocks[root_index])
		if existing_keyword == header_keyword:
			header_node.content.trailing_comment = root_blocks[root_index].content.trailing_comment
			root_blocks[root_index] = header_node
			return true
		if not existing_keyword.is_empty():
			header_end_index = root_index + 1
	var insertion_index: int = 0 if header_keyword == SCRIPT_FIRST_HEADER_KEYWORD else header_end_index
	_splice_nodes_into_list(root_blocks, _with_separating_blank_line(workspace, root_blocks, header_node, insertion_index), insertion_index)
	return true


## `class_name Player extends Base` declares both headers on one line, so dropping `extends` or
## `class_name` into such a script edits that line instead of adding a second declaration Godot
## would refuse, or dropping the base class along with the old name.
func _merge_into_combined_header(
	root_blocks: Array[BetterDotBlocksNode],
	header_node: BetterDotBlocksNode,
	header_keyword: String
) -> BetterDotBlocksNode:
	var combined_header: BetterDotBlocksNode = _find_combined_header(root_blocks)
	if combined_header == null or header_node.content.sockets.is_empty():
		return null
	var dropped_text: String = header_node.content.sockets[0].current_text
	var combined_socket: BetterDotBlocksSocketData = combined_header.content.sockets[0]
	var name_and_base: PackedStringArray = combined_socket.current_text.split(COMBINED_HEADER_SEPARATOR, true, 1)
	if header_keyword == EXTENDS_HEADER_KEYWORD:
		combined_socket.current_text = name_and_base[0] + COMBINED_HEADER_SEPARATOR + dropped_text
		return combined_header
	if header_keyword == CLASS_NAME_HEADER_KEYWORD and not dropped_text.contains(COMBINED_HEADER_SEPARATOR):
		combined_socket.current_text = dropped_text + COMBINED_HEADER_SEPARATOR + name_and_base[1]
		return combined_header
	return null


func _find_combined_header(root_blocks: Array[BetterDotBlocksNode]) -> BetterDotBlocksNode:
	for root_block: BetterDotBlocksNode in root_blocks:
		if root_block.identity.template_id != BetterDotBlocksPaletteCatalog.TEMPLATE_CLASS_NAME:
			continue
		if root_block.content.sockets.is_empty() or root_block.content.sockets[0].has_nested_block():
			continue
		if root_block.content.sockets[0].current_text.contains(COMBINED_HEADER_SEPARATOR):
			return root_block
	return null


## A header added above code that is not a header keeps a blank line between them, as Godot's
## own templates write it.
func _with_separating_blank_line(
	workspace: BetterDotBlocksWorkspaceState,
	root_blocks: Array[BetterDotBlocksNode],
	header_node: BetterDotBlocksNode,
	insertion_index: int
) -> Array[BetterDotBlocksNode]:
	var placed_nodes: Array[BetterDotBlocksNode] = [header_node]
	if insertion_index >= root_blocks.size():
		return placed_nodes
	var following_node: BetterDotBlocksNode = root_blocks[insertion_index]
	var is_followed_by_header: bool = not BetterDotBlocksPlacementRules.find_script_header_keyword(following_node).is_empty()
	if not following_node.structure.is_blank_line and not is_followed_by_header:
		placed_nodes.append(_create_blank_line(workspace))
	return placed_nodes


## A function, signal, event hat or other class-level block dropped inside a function body goes to
## the script's top level just below that function instead, where Godot accepts it.
func _must_leave_body(workspace: BetterDotBlocksWorkspaceState, first_node: BetterDotBlocksNode, container_node_id: int) -> bool:
	var container_node: BetterDotBlocksNode = find_node_by_id(workspace.document.root_blocks, container_node_id)
	return BetterDotBlocksPlacementRules.is_class_level(first_node) and not BetterDotBlocksPlacementRules.is_class_body(container_node)


func _find_top_level_index_after(workspace: BetterDotBlocksWorkspaceState, container_node_id: int) -> int:
	var root_blocks: Array[BetterDotBlocksNode] = workspace.document.root_blocks
	for root_index: int in range(root_blocks.size()):
		var single_root: Array[BetterDotBlocksNode] = [root_blocks[root_index]]
		if find_node_by_id(single_root, container_node_id) != null:
			return root_index + 1
	return APPEND_AT_END_INDEX


func _create_blank_line(workspace: BetterDotBlocksWorkspaceState) -> BetterDotBlocksNode:
	var blank_node: BetterDotBlocksNode = BetterDotBlocksNode.new()
	blank_node.identity.node_id = workspace.allocate_node_id()
	blank_node.identity.template_id = BetterDotBlocksPaletteCatalog.TEMPLATE_BLANK_LINE
	blank_node.identity.category_id = BetterDotBlocksPaletteCatalog.CATEGORY_STRUCTURE
	blank_node.structure.is_blank_line = true
	return blank_node


## Where blocks asked to go at requested_index land: above the script's closing newline and never
## between an `if` and its `elif` or `else`.
static func settle_insertion_index(
	workspace: BetterDotBlocksWorkspaceState,
	target_list: Array[BetterDotBlocksNode],
	requested_index: int,
	first_inserted_node: BetterDotBlocksNode
) -> int:
	var effective_index: int = keep_final_newline_last(workspace, target_list, requested_index)
	return BetterDotBlocksBranchChain.settle_insertion_index(target_list, effective_index, first_inserted_node)


## A script's last blank line is its closing newline. Blocks dropped or pasted at the very end of
## the script go above it, so the file keeps ending in a newline (Godot 4.3 cannot parse a lambda
## on a last line without one). APPEND_AT_END_INDEX and indices past the end count as the end.
static func keep_final_newline_last(
	workspace: BetterDotBlocksWorkspaceState,
	target_list: Array[BetterDotBlocksNode],
	requested_index: int
) -> int:
	var effective_index: int = requested_index
	if requested_index < 0 or requested_index > target_list.size():
		effective_index = target_list.size()
	if not is_same(target_list, workspace.document.root_blocks) or target_list.is_empty():
		return effective_index
	if not target_list.back().structure.is_blank_line:
		return effective_index
	return mini(effective_index, target_list.size() - 1)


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
	var chain_node_ids: Array[int] = _collect_chain_node_ids(workspace, dragged_node_id)
	if chain_node_ids.size() > 1:
		return BetterDotBlocksBlockGroupMover.new().relocate_group(workspace, chain_node_ids, target_container_node_id, target_insertion_index)

	var source_location: LocatedBlockParent = _locate_parent_list(
		workspace.document.root_blocks,
		dragged_node_id,
		BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID
	)
	if source_location == null:
		return _move_socket_block_to_line(workspace, dragged_node, target_container_node_id, target_insertion_index)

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
	var moved_nodes: Array[BetterDotBlocksNode] = [dragged_node]
	var destination_parent: BetterDotBlocksNode = find_node_by_id(workspace.document.root_blocks, target_container_node_id)
	if not BetterDotBlocksPlacementRules.can_place(moved_nodes, destination_parent, destination_list, clampi(adjusted_index, 0, destination_list.size())):
		source_location.parent_list.insert(source_location.index_in_parent, dragged_node)
		return false
	_remove_single_placeholder_pass(destination_list, target_container_node_id)
	var clamped_target: int = settle_insertion_index(workspace, destination_list, clampi(adjusted_index, 0, destination_list.size()), dragged_node)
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
	if _is_nestable_value_template(template):
		if _find_socket_owner(workspace, target_node_id, target_socket_index) == null:
			return false
		var value_block: BetterDotBlocksNode = BetterDotBlocksNode.create_from_template(
			workspace.allocate_node_id(),
			template
		)
		return _nest_into_socket(workspace, target_node_id, target_socket_index, value_block)
	var expression_text: String = format_template_code(template)
	if not can_serve_as_socket_expression(expression_text):
		return false
	return update_socket_value(workspace, target_node_id, target_socket_index, expression_text)


# Multi-line YAML expansions describe several lines, so they can only ever fill a socket as text.
func _is_nestable_value_template(template: BetterDotBlocksTemplate) -> bool:
	if template.identity.shape_kind != BetterDotBlocksTemplate.ShapeKind.VALUE_EXPRESSION:
		return false
	return template.format.multiline_expansion_source.is_empty()


static func format_template_code(template: BetterDotBlocksTemplate) -> String:
	var temporary_node: BetterDotBlocksNode = BetterDotBlocksNode.create_from_template(0, template)
	return BetterDotBlocksGdscriptSerializer.format_block_code(temporary_node)


# Statements such as declarations, assignments and control flow would produce invalid GDScript
# inside another block's socket, so only expression-shaped code may be dropped there.
static func can_serve_as_socket_expression(code_text: String) -> bool:
	var trimmed_code: String = code_text.strip_edges()
	if trimmed_code.is_empty() or trimmed_code.contains("\n"):
		return false
	if trimmed_code.begins_with(ANNOTATION_PREFIX) or trimmed_code.begins_with(COMMENT_PREFIX):
		return false
	if _matches_pattern(STATEMENT_KEYWORD_PATTERN, trimmed_code):
		return false
	var code_without_strings: String = _strip_string_literals(trimmed_code)
	return not _matches_pattern(ASSIGNMENT_OPERATOR_PATTERN, code_without_strings)


static func _matches_pattern(pattern: String, subject_text: String) -> bool:
	var compiled_pattern: RegEx = RegEx.create_from_string(pattern)
	return compiled_pattern.search(subject_text) != null


static func _strip_string_literals(code_text: String) -> String:
	var string_pattern: RegEx = RegEx.create_from_string(STRING_LITERAL_PATTERN)
	return string_pattern.sub(code_text, "\"\"", true)


## Moves a block into another block's socket as a nested value block. Statement blocks whose
## code is an expression (such as a call) are re-parsed into value blocks, or fill the socket as
## text when they are a single leaf such as `is_on_floor()`.
func drop_existing_node_into_socket(
	workspace: BetterDotBlocksWorkspaceState,
	dragged_node_id: int,
	target_node_id: int,
	target_socket_index: int
) -> bool:
	if workspace == null or dragged_node_id == target_node_id:
		return false
	var dragged_node: BetterDotBlocksNode = find_node_by_id(workspace.document.root_blocks, dragged_node_id)
	if dragged_node == null or dragged_node.structure.has_indent_body:
		return false
	if _contains_descendant_id(dragged_node, target_node_id):
		return false
	var target_owner: BetterDotBlocksNode = _find_socket_owner(workspace, target_node_id, target_socket_index)
	if target_owner == null or target_owner.content.sockets[target_socket_index].nested_block == dragged_node:
		return false
	var expression_text: String = BetterDotBlocksGdscriptSerializer.format_block_code(dragged_node)
	if not can_serve_as_socket_expression(expression_text):
		return false
	var value_block: BetterDotBlocksNode = _resolve_socket_value_block(workspace, dragged_node, expression_text)
	_detach_node(workspace, dragged_node_id)
	if value_block == null:
		return update_socket_value(workspace, target_node_id, target_socket_index, expression_text)
	_nest_into_socket(workspace, target_node_id, target_socket_index, value_block)
	workspace.document.selected_node_id = value_block.identity.node_id
	return true


## Nullable: the dragged value block itself, a value block parsed from a statement's code, or
## null when that code is a single leaf that can only fill the socket as text.
func _resolve_socket_value_block(
	workspace: BetterDotBlocksWorkspaceState,
	dragged_node: BetterDotBlocksNode,
	expression_text: String
) -> BetterDotBlocksNode:
	if dragged_node.content.shape_kind == BetterDotBlocksTemplate.ShapeKind.VALUE_EXPRESSION:
		return dragged_node
	var id_sequence: BetterDotBlocksExpressionParser.NodeIdSequence = (
		BetterDotBlocksExpressionParser.NodeIdSequence.new(workspace.document.next_node_id - 1)
	)
	var parsed_block: BetterDotBlocksNode = BetterDotBlocksExpressionParser.new().parse_expression(
		expression_text,
		id_sequence
	)
	workspace.document.next_node_id = id_sequence.last_allocated_node_id + 1
	return parsed_block


## Parenthesises the block when the surrounding operator would otherwise regroup it.
func _nest_into_socket(
	workspace: BetterDotBlocksWorkspaceState,
	target_node_id: int,
	target_socket_index: int,
	value_block: BetterDotBlocksNode
) -> bool:
	var target_owner: BetterDotBlocksNode = _find_socket_owner(workspace, target_node_id, target_socket_index)
	if target_owner == null:
		return false
	if BetterDotBlocksExpressionParser.needs_parentheses_in_socket(value_block, target_owner, target_socket_index):
		BetterDotBlocksExpressionParser.wrap_block_in_parentheses(value_block)
	target_owner.content.sockets[target_socket_index].nest_block(value_block)
	workspace.mode.has_unsynced_block_changes = true
	return true


## Nullable: the block owning socket_index, or null when the block or socket does not exist.
func _find_socket_owner(
	workspace: BetterDotBlocksWorkspaceState,
	owner_node_id: int,
	socket_index: int
) -> BetterDotBlocksNode:
	var owner_node: BetterDotBlocksNode = find_node_by_id(workspace.document.root_blocks, owner_node_id)
	if owner_node == null or socket_index < 0 or socket_index >= owner_node.content.sockets.size():
		return null
	return owner_node


## Takes a block out of its line list or socket; an emptied socket becomes editable text again.
func _detach_node(workspace: BetterDotBlocksWorkspaceState, node_id: int) -> bool:
	if _remove_from_list_recursive(workspace.document.root_blocks, node_id):
		return true
	var located_socket: LocatedSocket = locate_socket_holding(workspace.document.root_blocks, node_id)
	if located_socket == null:
		return false
	located_socket.get_socket().clear_nested_block()
	return true


func _move_socket_block_to_line(
	workspace: BetterDotBlocksWorkspaceState,
	dragged_node: BetterDotBlocksNode,
	target_container_node_id: int,
	target_insertion_index: int
) -> bool:
	if not _detach_node(workspace, dragged_node.identity.node_id):
		return false
	var destination_list: Array[BetterDotBlocksNode] = _resolve_insertion_list(
		workspace.document.root_blocks,
		target_container_node_id
	)
	_remove_single_placeholder_pass(destination_list, target_container_node_id)
	var requested_index: int = destination_list.size() if target_insertion_index < 0 else target_insertion_index
	var settled_index: int = settle_insertion_index(workspace, destination_list, clampi(requested_index, 0, destination_list.size()), dragged_node)
	destination_list.insert(settled_index, dragged_node)
	workspace.document.selected_node_id = dragged_node.identity.node_id
	workspace.mode.has_unsynced_block_changes = true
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
	var settled_index: int = settle_insertion_index(workspace, location.parent_list, location.index_in_parent + 1, cloned_node)
	location.parent_list.insert(settled_index, cloned_node)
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
	target_socket.nested_block = null
	target_socket.current_text = updated_text
	workspace.mode.has_unsynced_block_changes = true
	return true


func delete_node_by_id(
	workspace: BetterDotBlocksWorkspaceState,
	target_node_id: int
) -> bool:
	# Deleting an `if` takes its `elif` and `else` branches with it; alone they would not parse.
	for chain_node_id: int in _collect_chain_node_ids(workspace, target_node_id):
		if chain_node_id != target_node_id:
			_detach_node(workspace, chain_node_id)
	if not _detach_node(workspace, target_node_id):
		return false

	if workspace.document.selected_container_node_id == target_node_id:
		workspace.document.selected_container_node_id = (
			BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID
		)
	if workspace.document.selected_node_id == target_node_id:
		workspace.document.selected_node_id = BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID
	workspace.mode.has_unsynced_block_changes = true
	return true


## The node itself followed by the branches that belong to it when it is an `if`.
func _collect_chain_node_ids(workspace: BetterDotBlocksWorkspaceState, node_id: int) -> Array[int]:
	var chain_node_ids: Array[int] = [node_id]
	var location: LocatedBlockParent = locate_block_parent(workspace, node_id)
	if location == null:
		return chain_node_ids
	for follower: BetterDotBlocksNode in BetterDotBlocksBranchChain.collect_followers(location.parent_list, location.index_in_parent):
		chain_node_ids.append(follower.identity.node_id)
	return chain_node_ids


## Searches line blocks, their bodies, and value blocks nested in sockets at any depth.
func find_node_by_id(
	blocks: Array[BetterDotBlocksNode],
	target_node_id: int
) -> BetterDotBlocksNode:
	for block_node: BetterDotBlocksNode in blocks:
		var found_node: BetterDotBlocksNode = _find_in_block(block_node, target_node_id)
		if found_node != null:
			return found_node
	return null


func _find_in_block(block_node: BetterDotBlocksNode, target_node_id: int) -> BetterDotBlocksNode:
	if block_node.identity.node_id == target_node_id:
		return block_node
	for socket_entry: BetterDotBlocksSocketData in block_node.content.sockets:
		var found_in_socket: BetterDotBlocksNode = _find_in_socket(socket_entry, target_node_id)
		if found_in_socket != null:
			return found_in_socket
	if not block_node.structure.has_indent_body:
		return null
	return find_node_by_id(block_node.structure.child_blocks, target_node_id)


func _find_in_socket(socket_entry: BetterDotBlocksSocketData, target_node_id: int) -> BetterDotBlocksNode:
	if not socket_entry.has_nested_block():
		return null
	return _find_in_block(socket_entry.nested_block, target_node_id)


## Nullable: the socket holding the nested block with nested_node_id, or null for line blocks.
func locate_socket_holding(blocks: Array[BetterDotBlocksNode], nested_node_id: int) -> LocatedSocket:
	for block_node: BetterDotBlocksNode in blocks:
		var located_socket: LocatedSocket = _locate_socket_in_block(block_node, nested_node_id)
		if located_socket != null:
			return located_socket
	return null


func _locate_socket_in_block(block_node: BetterDotBlocksNode, nested_node_id: int) -> LocatedSocket:
	for socket_index: int in range(block_node.content.sockets.size()):
		var located_socket: LocatedSocket = _locate_socket_at(block_node, socket_index, nested_node_id)
		if located_socket != null:
			return located_socket
	if not block_node.structure.has_indent_body:
		return null
	return locate_socket_holding(block_node.structure.child_blocks, nested_node_id)


func _locate_socket_at(owner_node: BetterDotBlocksNode, socket_index: int, nested_node_id: int) -> LocatedSocket:
	var socket_entry: BetterDotBlocksSocketData = owner_node.content.sockets[socket_index]
	if not socket_entry.has_nested_block():
		return null
	if socket_entry.nested_block.identity.node_id != nested_node_id:
		return _locate_socket_in_block(socket_entry.nested_block, nested_node_id)
	var located_socket: LocatedSocket = LocatedSocket.new()
	located_socket.owner_node = owner_node
	located_socket.socket_index = socket_index
	return located_socket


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
	BetterDotBlocksGdscriptSerializer.adopt_indentation(parse_result.root_blocks, workspace.document.indentation_unit)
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


## Covers body children and socket-nested blocks, so no block is ever dropped into itself.
func _contains_descendant_id(root_node: BetterDotBlocksNode, candidate_id: int) -> bool:
	if candidate_id == BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID:
		return false
	if candidate_id == root_node.identity.node_id:
		return false
	return _find_in_block(root_node, candidate_id) != null


## Nullable: where a line block sits, so callers can replace it in place.
func locate_block_parent(workspace: BetterDotBlocksWorkspaceState, node_id: int) -> LocatedBlockParent:
	return _locate_parent_list(
		workspace.document.root_blocks,
		node_id,
		BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID
	)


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
	cloned_content.value_kind = original_content.value_kind
	cloned_content.label_segments = original_content.label_segments.duplicate()
	cloned_content.code_pattern = original_content.code_pattern
	cloned_content.trailing_comment = original_content.trailing_comment
	for original_socket: BetterDotBlocksSocketData in original_content.sockets:
		cloned_content.sockets.append(_clone_socket(workspace, original_socket))

	var original_structure: BetterDotBlocksNode.BlockNodeStructure = original_node.structure
	var cloned_structure: BetterDotBlocksNode.BlockNodeStructure = cloned_node.structure
	cloned_structure.has_indent_body = original_structure.has_indent_body
	cloned_structure.is_blank_line = original_structure.is_blank_line
	cloned_structure.body_indentation = original_structure.body_indentation
	cloned_structure.source_indentation = original_structure.source_indentation
	cloned_structure.source_depth = original_structure.source_depth
	for child_node: BetterDotBlocksNode in original_structure.child_blocks:
		cloned_structure.child_blocks.append(_clone_node_recursive(workspace, child_node))
	return cloned_node


func _clone_socket(
	workspace: BetterDotBlocksWorkspaceState,
	original_socket: BetterDotBlocksSocketData
) -> BetterDotBlocksSocketData:
	var cloned_socket: BetterDotBlocksSocketData = original_socket.duplicate_socket()
	if original_socket.has_nested_block():
		cloned_socket.nest_block(_clone_node_recursive(workspace, original_socket.nested_block))
	return cloned_socket


## The body list a drop into container_node_id lands in (the script root when it is not a container).
func resolve_insertion_list(
	workspace: BetterDotBlocksWorkspaceState,
	container_node_id: int
) -> Array[BetterDotBlocksNode]:
	return _resolve_insertion_list(workspace.document.root_blocks, container_node_id)


## A body that only held `pass` gets real blocks, so the placeholder goes.
func remove_placeholder_pass_before_insert(target_list: Array[BetterDotBlocksNode], container_node_id: int) -> void:
	_remove_single_placeholder_pass(target_list, container_node_id)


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
