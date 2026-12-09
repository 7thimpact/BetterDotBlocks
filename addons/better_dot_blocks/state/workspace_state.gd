@tool
class_name BetterDotBlocksWorkspaceState
extends RefCounted
## Root state container organized by entity.group.field paths (max 3 levels).

const DEFAULT_SELECTED_CATEGORY_ID: String = "output"
const NO_SELECTED_CONTAINER_NODE_ID: int = -1


class WorkspaceModeState extends RefCounted:
	var is_block_view: bool = false
	var can_toggle_active_tab: bool = false
	var has_unsynced_block_changes: bool = false


class WorkspaceDocumentState extends RefCounted:
	## Explicitly nullable because no script is open when the editor first launches.
	var active_script: Script = null
	var active_script_path: String = ""
	var root_blocks: Array[BetterDotBlocksNode] = []
	var selected_container_node_id: int = NO_SELECTED_CONTAINER_NODE_ID
	var next_node_id: int = 1


class WorkspacePaletteState extends RefCounted:
	var selected_category_id: String = DEFAULT_SELECTED_CATEGORY_ID
	var categories: Array[BetterDotBlocksPaletteCategory] = []
	var categories_by_id: Dictionary = {}
	var templates_by_category_id: Dictionary = {}


var mode: WorkspaceModeState = WorkspaceModeState.new()
var document: WorkspaceDocumentState = WorkspaceDocumentState.new()
var palette: WorkspacePaletteState = WorkspacePaletteState.new()


func allocate_node_id() -> int:
	var allocated_id: int = document.next_node_id
	document.next_node_id += 1
	return allocated_id


func reset_document_blocks(parsed_blocks: Array[BetterDotBlocksNode], maximum_existing_id: int) -> void:
	document.root_blocks = parsed_blocks
	document.selected_container_node_id = NO_SELECTED_CONTAINER_NODE_ID
	document.next_node_id = maximum_existing_id + 1
	mode.has_unsynced_block_changes = false
