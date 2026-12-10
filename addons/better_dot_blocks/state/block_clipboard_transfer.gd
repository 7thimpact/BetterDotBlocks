@tool
class_name BetterDotBlocksBlockClipboardTransfer
extends RefCounted
## Copies, pastes and duplicates line blocks as GDScript text, so blocks move between scripts, the
## text editor and other programs through the ordinary system clipboard.

const PLACEHOLDER_PASS_TEMPLATE_ID: String = "control_pass"

var _tree_editor: BetterDotBlocksTreeEditor = BetterDotBlocksTreeEditor.new()
var _group_mover: BetterDotBlocksBlockGroupMover = BetterDotBlocksBlockGroupMover.new()
var _serializer: BetterDotBlocksGdscriptSerializer = BetterDotBlocksGdscriptSerializer.new()


## The selected line blocks, in script order, written as unindented GDScript; empty when none.
func copy_selection_as_source(workspace: BetterDotBlocksWorkspaceState) -> String:
	var line_nodes: Array[BetterDotBlocksNode] = _collect_selected_line_nodes(workspace)
	if line_nodes.is_empty():
		return ""
	return _serializer.serialize_blocks(line_nodes).strip_edges(false, true) + "\n"


## Parses source_code into blocks and places them after the selected line block, or at the end
## of the script when nothing is selected. The pasted blocks become the new selection.
func paste_source(
	workspace: BetterDotBlocksWorkspaceState,
	source_code: String,
	palette_catalog: BetterDotBlocksPaletteCatalog
) -> Array[BetterDotBlocksNode]:
	var pasted_nodes: Array[BetterDotBlocksNode] = []
	if workspace == null or palette_catalog == null or source_code.strip_edges().is_empty():
		return pasted_nodes
	pasted_nodes = _parse_detached_blocks(workspace, source_code.dedent(), palette_catalog)
	if pasted_nodes.is_empty():
		return pasted_nodes
	_insert_after_selection(workspace, pasted_nodes)
	_select_nodes(workspace, pasted_nodes)
	workspace.mode.has_unsynced_block_changes = true
	return pasted_nodes


## Copies the selection and pastes the copy straight after it, leaving the clipboard alone.
func duplicate_selection(
	workspace: BetterDotBlocksWorkspaceState,
	palette_catalog: BetterDotBlocksPaletteCatalog
) -> Array[BetterDotBlocksNode]:
	var copied_source: String = copy_selection_as_source(workspace)
	var line_nodes: Array[BetterDotBlocksNode] = _collect_selected_line_nodes(workspace)
	if copied_source.is_empty() or line_nodes.is_empty():
		return [] as Array[BetterDotBlocksNode]
	# Pasting lands after the primary selection, so point it at the last copied block first.
	workspace.document.selected_node_id = line_nodes.back().identity.node_id
	return paste_source(workspace, copied_source, palette_catalog)


func _collect_selected_line_nodes(workspace: BetterDotBlocksWorkspaceState) -> Array[BetterDotBlocksNode]:
	var line_nodes: Array[BetterDotBlocksNode] = []
	if workspace == null:
		return line_nodes
	var requested_ids: Array[int] = workspace.document.selected_node_ids.duplicate()
	var primary_node_id: int = workspace.document.selected_node_id
	if primary_node_id != BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID and not requested_ids.has(primary_node_id):
		requested_ids.append(primary_node_id)
	for node_id: int in _group_mover.order_and_normalize_group(workspace, requested_ids):
		# Value blocks nested in sockets are not lines of their own, so only line blocks copy.
		var location: BetterDotBlocksTreeEditor.LocatedBlockParent = _tree_editor.locate_block_parent(workspace, node_id)
		if location != null:
			line_nodes.append(location.parent_list[location.index_in_parent])
	return line_nodes


func _parse_detached_blocks(
	workspace: BetterDotBlocksWorkspaceState,
	source_code: String,
	palette_catalog: BetterDotBlocksPaletteCatalog
) -> Array[BetterDotBlocksNode]:
	var parser: BetterDotBlocksGdscriptParser = BetterDotBlocksGdscriptParser.new()
	var parse_result: BetterDotBlocksGdscriptParser.ParseResult = parser.parse_source(
		source_code,
		palette_catalog,
		workspace.document.next_node_id
	)
	workspace.document.next_node_id = maxi(workspace.document.next_node_id, parse_result.highest_node_id + 1)
	# Code from elsewhere may indent with spaces; pasted blocks take this script's indentation.
	BetterDotBlocksGdscriptSerializer.adopt_indentation(parse_result.root_blocks, workspace.document.indentation_unit)
	var meaningful_nodes: Array[BetterDotBlocksNode] = []
	for parsed_node: BetterDotBlocksNode in parse_result.root_blocks:
		if not parsed_node.structure.is_blank_line or not meaningful_nodes.is_empty():
			meaningful_nodes.append(parsed_node)
	while not meaningful_nodes.is_empty() and meaningful_nodes.back().structure.is_blank_line:
		meaningful_nodes.pop_back()
	return meaningful_nodes


func _insert_after_selection(
	workspace: BetterDotBlocksWorkspaceState,
	pasted_nodes: Array[BetterDotBlocksNode]
) -> void:
	var location: BetterDotBlocksTreeEditor.LocatedBlockParent = _tree_editor.locate_block_parent(
		workspace,
		workspace.document.selected_node_id
	)
	if location == null:
		var end_index: int = BetterDotBlocksTreeEditor.keep_final_newline_last(
			workspace, workspace.document.root_blocks, BetterDotBlocksTreeEditor.APPEND_AT_END_INDEX
		)
		for offset_index: int in range(pasted_nodes.size()):
			workspace.document.root_blocks.insert(end_index + offset_index, pasted_nodes[offset_index])
		return
	var insertion_index: int = keep_final_newline_after(workspace, location, location.index_in_parent + 1)
	if _is_lone_placeholder_pass(location):
		location.parent_list.clear()
		insertion_index = 0
	for offset_index: int in range(pasted_nodes.size()):
		location.parent_list.insert(insertion_index + offset_index, pasted_nodes[offset_index])


## Pasting below the script's closing blank line still lands above it.
static func keep_final_newline_after(
	workspace: BetterDotBlocksWorkspaceState,
	location: BetterDotBlocksTreeEditor.LocatedBlockParent,
	requested_index: int
) -> int:
	return BetterDotBlocksTreeEditor.keep_final_newline_last(workspace, location.parent_list, requested_index)


## A body holding only `pass` gets real blocks, so the placeholder goes, as with palette drops.
static func _is_lone_placeholder_pass(location: BetterDotBlocksTreeEditor.LocatedBlockParent) -> bool:
	if location.parent_container_id == BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID:
		return false
	if location.parent_list.size() != 1:
		return false
	return location.parent_list[0].identity.template_id == PLACEHOLDER_PASS_TEMPLATE_ID


static func _select_nodes(workspace: BetterDotBlocksWorkspaceState, selected_nodes: Array[BetterDotBlocksNode]) -> void:
	var selected_ids: Array[int] = []
	for selected_node: BetterDotBlocksNode in selected_nodes:
		selected_ids.append(selected_node.identity.node_id)
	workspace.document.selected_node_id = selected_ids[0]
	workspace.document.selected_node_ids.clear()
	if selected_ids.size() > 1:
		workspace.document.selected_node_ids.assign(selected_ids)
