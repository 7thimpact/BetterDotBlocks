@tool
class_name BetterDotBlocksWorkspaceState
extends RefCounted
## Root state container organized by entity.group.field paths (max 3 levels).

const DEFAULT_SELECTED_CATEGORY_ID: String = "output"
const NO_SELECTED_CONTAINER_NODE_ID: int = -1
const NO_SELECTED_NODE_ID: int = -1

const FILTER_AUTO_BY_SCRIPT: String = "auto"
const FILTER_CORE_ONLY: String = "core"
const FILTER_ALL_CATEGORIES: String = "all"

const MINIMUM_ZOOM_FRACTION: float = 0.50
const MAXIMUM_ZOOM_FRACTION: float = 2.50
const DEFAULT_ZOOM_FRACTION: float = 1.00
const ZOOM_STEP_FRACTION: float = 0.10
const ZOOM_SNAP_FRACTION: float = 0.05
## Keeps block text legible when the editor uses a very small code font or display scale.
const MINIMUM_INTERFACE_SCALE_FRACTION: float = 0.75
const MAXIMUM_RECENT_SEARCH_COUNT: int = 5


class WorkspaceModeState extends RefCounted:
	var is_block_view: bool = false
	var can_toggle_active_tab: bool = false
	var has_unsynced_block_changes: bool = false
	var is_dark_theme: bool = true
	var is_transition_animating: bool = false
	var zoom_fraction: float = DEFAULT_ZOOM_FRACTION
	var editor_scale_fraction: float = 1.0
	var base_code_font_size_pixels: int = 14


class WorkspaceDocumentState extends RefCounted:
	## Explicitly nullable because no script is open when the editor first launches.
	var active_script: Script = null
	var active_script_path: String = ""
	var detected_extends_class: String = ""
	## The script's indentation step as loaded, so pasted blocks keep it even once every block
	## that showed it has been cut away.
	var indentation_unit: String = "\t"
	var root_blocks: Array[BetterDotBlocksNode] = []
	var selected_node_id: int = NO_SELECTED_NODE_ID
	## Extra blocks picked with Shift/Ctrl/Cmd-click or a selection box; empty for a plain single selection.
	var selected_node_ids: Array[int] = []
	var selected_container_node_id: int = NO_SELECTED_CONTAINER_NODE_ID
	var next_node_id: int = 1


class WorkspacePaletteState extends RefCounted:
	var selected_category_id: String = DEFAULT_SELECTED_CATEGORY_ID
	var selected_node_filter: String = FILTER_AUTO_BY_SCRIPT
	var categories: Array[BetterDotBlocksPaletteCategory] = []
	var categories_by_id: Dictionary = {}
	var templates_by_category_id: Dictionary = {}
	var search_query: String = ""
	## Most recent first, case-insensitively unique, at most MAXIMUM_RECENT_SEARCH_COUNT.
	var recent_searches: Array[String] = []
	## In the order the user pinned them, so the Pinned category reads like a personal toolbox.
	var pinned_template_ids: Array[String] = []


var mode: WorkspaceModeState = WorkspaceModeState.new()
var document: WorkspaceDocumentState = WorkspaceDocumentState.new()
var palette: WorkspacePaletteState = WorkspacePaletteState.new()


func allocate_node_id() -> int:
	var allocated_id: int = document.next_node_id
	document.next_node_id += 1
	return allocated_id


func compute_effective_scale_fraction() -> float:
	var clamped_zoom: float = clampf(
		mode.zoom_fraction,
		MINIMUM_ZOOM_FRACTION,
		MAXIMUM_ZOOM_FRACTION
	)
	return compute_interface_scale_fraction() * clamped_zoom


## Excludes the canvas zoom so zooming the canvas does not squeeze it by growing the palette.
func compute_interface_scale_fraction() -> float:
	return maxf(MINIMUM_INTERFACE_SCALE_FRACTION, mode.editor_scale_fraction)


func set_zoom_fraction(requested_zoom_fraction: float) -> bool:
	var clamped_zoom: float = clampf(
		snappedf(requested_zoom_fraction, ZOOM_SNAP_FRACTION),
		MINIMUM_ZOOM_FRACTION,
		MAXIMUM_ZOOM_FRACTION
	)
	if is_equal_approx(clamped_zoom, mode.zoom_fraction):
		return false
	mode.zoom_fraction = clamped_zoom
	return true


func step_zoom_by_steps(step_count: int) -> bool:
	var target_zoom: float = mode.zoom_fraction + (float(step_count) * ZOOM_STEP_FRACTION)
	return set_zoom_fraction(target_zoom)


## Returns true when the list changed, so callers only persist real changes.
func record_recent_search(query: String) -> bool:
	var trimmed_query: String = query.strip_edges()
	if trimmed_query.is_empty():
		return false
	var recent_searches: Array[String] = palette.recent_searches
	if not recent_searches.is_empty() and recent_searches[0] == trimmed_query:
		return false
	for search_index: int in range(recent_searches.size() - 1, -1, -1):
		if recent_searches[search_index].to_lower() == trimmed_query.to_lower():
			recent_searches.remove_at(search_index)
	recent_searches.push_front(trimmed_query)
	if recent_searches.size() > MAXIMUM_RECENT_SEARCH_COUNT:
		recent_searches.resize(MAXIMUM_RECENT_SEARCH_COUNT)
	return true


func clear_recent_searches() -> bool:
	if palette.recent_searches.is_empty():
		return false
	palette.recent_searches.clear()
	return true


func is_template_pinned(template_id: String) -> bool:
	return palette.pinned_template_ids.has(template_id)


## Returns whether the template is pinned after the toggle.
func toggle_template_pin(template_id: String) -> bool:
	if template_id.is_empty():
		return false
	if palette.pinned_template_ids.has(template_id):
		palette.pinned_template_ids.erase(template_id)
		return false
	palette.pinned_template_ids.append(template_id)
	return true


func reset_document_blocks(
	parsed_blocks: Array[BetterDotBlocksNode],
	maximum_existing_id: int
) -> void:
	document.root_blocks = parsed_blocks
	document.selected_node_id = NO_SELECTED_NODE_ID
	document.selected_node_ids.clear()
	document.selected_container_node_id = NO_SELECTED_CONTAINER_NODE_ID
	document.next_node_id = maximum_existing_id + 1
	mode.has_unsynced_block_changes = false
	document.detected_extends_class = _detect_extends_class(parsed_blocks)
	document.indentation_unit = BetterDotBlocksGdscriptSerializer.detect_indentation_unit(parsed_blocks)


static func _detect_extends_class(blocks: Array[BetterDotBlocksNode]) -> String:
	for block_node: BetterDotBlocksNode in blocks:
		if block_node.identity.template_id != "extends_class":
			continue
		var block_sockets: Array[BetterDotBlocksSocketData] = block_node.content.sockets
		if block_sockets.is_empty():
			return ""
		return block_sockets[0].current_text.strip_edges()
	return ""
