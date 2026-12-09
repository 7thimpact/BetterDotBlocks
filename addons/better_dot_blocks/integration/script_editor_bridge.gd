@tool
class_name BetterDotBlocksScriptEditorBridge
extends RefCounted
## Bridges BetterDotBlocksWorkspaceView and a mode-swap button into Godot 4's ScriptEditor.

const SHOW_BLOCKS_BUTTON_TEXT: String = "Show Blocks"
const SHOW_TEXT_BUTTON_TEXT: String = "Show Text"
const ONLINE_DOCUMENTATION_LABEL: String = "Online Docs"
const STARTING_BLOCK_NODE_ID: int = 1
const NEXT_SIBLING_INDEX_OFFSET: int = 1

var _script_editor: ScriptEditor = null
var _toolbar_container: HBoxContainer = null
var _tab_container: TabContainer = null
var _toolbar_separator: VSeparator = null
var _swap_mode_button: Button = null
var _workspace_view: BetterDotBlocksWorkspaceView = null
var _bound_code_edit: CodeEdit = null

var _workspace_state: BetterDotBlocksWorkspaceState = null
var _palette_catalog: BetterDotBlocksPaletteCatalog = null
var _gdscript_adapter: BetterDotBlocksGdscriptAdapter = BetterDotBlocksGdscriptAdapter.new()
var _is_synchronizing_code: bool = false


func attach_to_script_editor(
	script_editor: ScriptEditor,
	workspace_state: BetterDotBlocksWorkspaceState,
	palette_catalog: BetterDotBlocksPaletteCatalog
) -> bool:
	if not is_instance_valid(script_editor) or workspace_state == null or palette_catalog == null:
		return false

	detach_from_script_editor()

	var discovered_toolbar: HBoxContainer = _discover_toolbar_container(script_editor)
	var discovered_tabs: TabContainer = _discover_tab_container(script_editor)
	if discovered_toolbar == null or discovered_tabs == null or discovered_tabs.get_parent() == null:
		return false

	_script_editor = script_editor
	_toolbar_container = discovered_toolbar
	_tab_container = discovered_tabs
	_workspace_state = workspace_state
	_palette_catalog = palette_catalog

	_mount_toolbar_controls()
	_mount_workspace_view()
	_connect_editor_signals()
	_evaluate_active_editor_tab()
	return true


func toggle_editor_mode() -> void:
	if _workspace_state == null:
		return
	var should_enable_blocks: bool = not _workspace_state.mode.is_block_view
	set_block_mode_enabled(should_enable_blocks)


func set_block_mode_enabled(enable_blocks: bool) -> void:
	if _workspace_state == null:
		return
	if enable_blocks:
		_enable_block_mode()
		return
	_disable_block_mode()


func flush_blocks_to_code_edit() -> void:
	if _is_synchronizing_code or _workspace_state == null:
		return
	if not is_instance_valid(_bound_code_edit):
		return

	_is_synchronizing_code = true
	var document_state: BetterDotBlocksWorkspaceState.WorkspaceDocumentState = _workspace_state.document
	var serialized_source: String = _gdscript_adapter.serialize_blocks_into_source(
		document_state.root_blocks
	)
	if _bound_code_edit.text != serialized_source:
		_bound_code_edit.text = serialized_source
		_bound_code_edit.text_changed.emit()
	_workspace_state.mode.has_unsynced_block_changes = false
	_is_synchronizing_code = false


func reload_blocks_from_active_script() -> void:
	if _workspace_state == null or _palette_catalog == null:
		return
	var active_script: Script = _resolve_active_script()
	var active_code_edit: CodeEdit = _resolve_active_code_edit()
	if not _gdscript_adapter.supports_script(active_script) or active_code_edit == null:
		return

	_bound_code_edit = active_code_edit
	var source_code: String = _extract_active_source_code(active_code_edit, active_script)
	var parsed_blocks: Array[BetterDotBlocksNode] = _gdscript_adapter.parse_source_into_blocks(
		source_code,
		_palette_catalog,
		STARTING_BLOCK_NODE_ID
	)
	var highest_node_id: int = _gdscript_adapter.get_last_highest_node_id()
	_workspace_state.reset_document_blocks(parsed_blocks, highest_node_id)
	_refresh_workspace_view_safely()


func get_swap_mode_button() -> Button:
	return _swap_mode_button


func get_workspace_view() -> Control:
	return _workspace_view


func detach_from_script_editor() -> void:
	if _has_unsynced_block_changes():
		flush_blocks_to_code_edit()

	_disconnect_editor_signals()

	if is_instance_valid(_tab_container):
		_tab_container.visible = true
	if _workspace_state != null:
		_workspace_state.mode.is_block_view = false

	_remove_and_free_control(_workspace_view)
	_remove_and_free_control(_swap_mode_button)
	_remove_and_free_control(_toolbar_separator)

	_workspace_view = null
	_swap_mode_button = null
	_toolbar_separator = null
	_bound_code_edit = null
	_tab_container = null
	_toolbar_container = null
	_script_editor = null


func _enable_block_mode() -> void:
	_refresh_active_tab_metadata()
	if not _workspace_state.mode.can_toggle_active_tab:
		_update_swap_button_appearance()
		return
	if not is_instance_valid(_bound_code_edit):
		return

	_workspace_state.mode.is_block_view = true
	reload_blocks_from_active_script()
	_apply_panel_visibility(true)
	_update_swap_button_appearance()


func _disable_block_mode() -> void:
	if _has_unsynced_block_changes():
		flush_blocks_to_code_edit()

	_workspace_state.mode.is_block_view = false
	_apply_panel_visibility(false)
	_update_swap_button_appearance()
	if is_instance_valid(_bound_code_edit) and _bound_code_edit.is_visible_in_tree():
		_bound_code_edit.grab_focus()


func _handle_active_tab_switched() -> void:
	if _has_unsynced_block_changes():
		flush_blocks_to_code_edit()
	_evaluate_active_editor_tab()


func _evaluate_active_editor_tab() -> void:
	if _workspace_state == null:
		return

	_refresh_active_tab_metadata()
	if not _workspace_state.mode.is_block_view:
		_apply_panel_visibility(false)
		_update_swap_button_appearance()
		return

	if not _workspace_state.mode.can_toggle_active_tab:
		_workspace_state.mode.is_block_view = false
		_apply_panel_visibility(false)
		_update_swap_button_appearance()
		return

	reload_blocks_from_active_script()
	_apply_panel_visibility(true)
	_update_swap_button_appearance()


func _refresh_active_tab_metadata() -> void:
	var active_script: Script = _resolve_active_script()
	var active_code_edit: CodeEdit = _resolve_active_code_edit()
	var is_supported_script: bool = _gdscript_adapter.supports_script(active_script)
	var can_toggle_tab: bool = is_supported_script and active_code_edit != null

	var document_state: BetterDotBlocksWorkspaceState.WorkspaceDocumentState = _workspace_state.document
	document_state.active_script = active_script
	document_state.active_script_path = active_script.resource_path if active_script != null else ""
	_workspace_state.mode.can_toggle_active_tab = can_toggle_tab
	_bound_code_edit = active_code_edit if can_toggle_tab else null


func _apply_panel_visibility(show_blocks: bool) -> void:
	if is_instance_valid(_tab_container):
		_tab_container.visible = not show_blocks
	if is_instance_valid(_workspace_view):
		_workspace_view.visible = show_blocks


func _update_swap_button_appearance() -> void:
	if not is_instance_valid(_swap_mode_button) or _workspace_state == null:
		return
	var is_showing_blocks: bool = _workspace_state.mode.is_block_view
	_swap_mode_button.text = SHOW_TEXT_BUTTON_TEXT if is_showing_blocks else SHOW_BLOCKS_BUTTON_TEXT
	_swap_mode_button.disabled = not _workspace_state.mode.can_toggle_active_tab


func _refresh_workspace_view_safely() -> void:
	if not is_instance_valid(_workspace_view):
		return
	var was_synchronizing: bool = _is_synchronizing_code
	_is_synchronizing_code = true
	_workspace_view.refresh_document_view()
	_is_synchronizing_code = was_synchronizing


func _has_unsynced_block_changes() -> bool:
	if _workspace_state == null:
		return false
	return _workspace_state.mode.has_unsynced_block_changes


func _resolve_active_script() -> Script:
	if not is_instance_valid(_script_editor):
		return null
	return _script_editor.get_current_script()


func _resolve_active_code_edit() -> CodeEdit:
	if not is_instance_valid(_script_editor):
		return null
	var current_editor: ScriptEditorBase = _script_editor.get_current_editor()
	if not is_instance_valid(current_editor):
		return null
	var base_editor_control: Control = current_editor.get_base_editor()
	if base_editor_control is CodeEdit:
		return base_editor_control as CodeEdit
	return null


func _extract_active_source_code(code_edit: CodeEdit, active_script: Script) -> String:
	if not code_edit.text.is_empty():
		return code_edit.text
	if active_script != null and not active_script.source_code.is_empty():
		return active_script.source_code
	return ""


func _mount_toolbar_controls() -> void:
	var insertion_index: int = _find_toolbar_insertion_index(_toolbar_container)
	_toolbar_separator = VSeparator.new()
	_swap_mode_button = Button.new()
	_swap_mode_button.text = SHOW_BLOCKS_BUTTON_TEXT
	_swap_mode_button.disabled = true
	_swap_mode_button.focus_mode = Control.FOCUS_NONE

	_toolbar_container.add_child(_toolbar_separator)
	_toolbar_container.move_child(_toolbar_separator, insertion_index)
	_toolbar_container.add_child(_swap_mode_button)
	_toolbar_container.move_child(_swap_mode_button, insertion_index + NEXT_SIBLING_INDEX_OFFSET)


func _mount_workspace_view() -> void:
	_workspace_view = BetterDotBlocksWorkspaceView.new()
	_workspace_view.visible = false
	_workspace_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_workspace_view.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var editor_column_parent: Node = _tab_container.get_parent()
	var target_index: int = _tab_container.get_index() + NEXT_SIBLING_INDEX_OFFSET
	editor_column_parent.add_child(_workspace_view)
	editor_column_parent.move_child(_workspace_view, target_index)
	_workspace_view.initialize_workspace(_workspace_state, _palette_catalog)


func _connect_editor_signals() -> void:
	if is_instance_valid(_script_editor) and not _script_editor.editor_script_changed.is_connected(_on_editor_script_changed):
		_script_editor.editor_script_changed.connect(_on_editor_script_changed)
	if is_instance_valid(_tab_container) and not _tab_container.tab_changed.is_connected(_on_editor_tab_changed):
		_tab_container.tab_changed.connect(_on_editor_tab_changed)
	if is_instance_valid(_swap_mode_button) and not _swap_mode_button.pressed.is_connected(_on_swap_mode_button_pressed):
		_swap_mode_button.pressed.connect(_on_swap_mode_button_pressed)
	if is_instance_valid(_workspace_view) and not _workspace_view.blocks_modified.is_connected(_on_workspace_blocks_modified):
		_workspace_view.blocks_modified.connect(_on_workspace_blocks_modified)


func _disconnect_editor_signals() -> void:
	if is_instance_valid(_script_editor) and _script_editor.editor_script_changed.is_connected(_on_editor_script_changed):
		_script_editor.editor_script_changed.disconnect(_on_editor_script_changed)
	if is_instance_valid(_tab_container) and _tab_container.tab_changed.is_connected(_on_editor_tab_changed):
		_tab_container.tab_changed.disconnect(_on_editor_tab_changed)
	if is_instance_valid(_swap_mode_button) and _swap_mode_button.pressed.is_connected(_on_swap_mode_button_pressed):
		_swap_mode_button.pressed.disconnect(_on_swap_mode_button_pressed)
	if is_instance_valid(_workspace_view) and _workspace_view.blocks_modified.is_connected(_on_workspace_blocks_modified):
		_workspace_view.blocks_modified.disconnect(_on_workspace_blocks_modified)


func _remove_and_free_control(target_control: Control) -> void:
	if not is_instance_valid(target_control):
		return
	var parent_node: Node = target_control.get_parent()
	if is_instance_valid(parent_node):
		parent_node.remove_child(target_control)
	target_control.queue_free()


func _on_editor_script_changed(_changed_script: Script) -> void:
	_handle_active_tab_switched()


func _on_editor_tab_changed(_tab_index: int) -> void:
	_handle_active_tab_switched()


func _on_swap_mode_button_pressed() -> void:
	toggle_editor_mode()


func _on_workspace_blocks_modified() -> void:
	if _is_synchronizing_code or _workspace_state == null:
		return
	if not _workspace_state.mode.is_block_view:
		return
	_workspace_state.mode.has_unsynced_block_changes = true
	flush_blocks_to_code_edit()


func _discover_toolbar_container(script_editor: ScriptEditor) -> HBoxContainer:
	var main_vertical_container: VBoxContainer = _find_main_vertical_container(script_editor)
	if main_vertical_container == null:
		return _find_descendant_menu_toolbar(script_editor)
	var direct_toolbar: HBoxContainer = _find_direct_menu_toolbar(main_vertical_container)
	if direct_toolbar != null:
		return direct_toolbar
	return _find_descendant_menu_toolbar(main_vertical_container)


func _discover_tab_container(script_editor: ScriptEditor) -> TabContainer:
	var main_split_container: HSplitContainer = _find_main_split_container(script_editor)
	if main_split_container != null:
		return _find_descendant_tab_container(main_split_container)
	return _find_descendant_tab_container(script_editor)


func _find_main_vertical_container(script_editor: ScriptEditor) -> VBoxContainer:
	for child_node in script_editor.get_children():
		if child_node is VBoxContainer:
			return child_node as VBoxContainer
	return null


func _find_main_split_container(script_editor: ScriptEditor) -> HSplitContainer:
	var main_vertical_container: VBoxContainer = _find_main_vertical_container(script_editor)
	var search_parent: Node = main_vertical_container if main_vertical_container != null else script_editor
	for child_node in search_parent.get_children():
		if child_node is HSplitContainer:
			return child_node as HSplitContainer
	return null


func _find_direct_menu_toolbar(parent_node: Node) -> HBoxContainer:
	for child_node in parent_node.get_children():
		if child_node is HBoxContainer and _contains_menu_button(child_node):
			return child_node as HBoxContainer
	return null


func _find_descendant_menu_toolbar(root_node: Node) -> HBoxContainer:
	var pending_nodes: Array[Node] = [root_node]
	while not pending_nodes.is_empty():
		var current_node: Node = pending_nodes.pop_front()
		if current_node is HBoxContainer and _contains_menu_button(current_node):
			return current_node as HBoxContainer
		pending_nodes.append_array(current_node.get_children())
	return null


func _find_descendant_tab_container(root_node: Node) -> TabContainer:
	var pending_nodes: Array[Node] = [root_node]
	while not pending_nodes.is_empty():
		var current_node: Node = pending_nodes.pop_front()
		if current_node is TabContainer:
			return current_node as TabContainer
		pending_nodes.append_array(current_node.get_children())
	return null


func _contains_menu_button(container_node: Node) -> bool:
	for child_node in container_node.get_children():
		if child_node is MenuButton:
			return true
	return false


func _find_toolbar_insertion_index(toolbar_container: HBoxContainer) -> int:
	for child_node in toolbar_container.get_children():
		if _is_online_documentation_button(child_node):
			return child_node.get_index()
	return toolbar_container.get_child_count()


func _is_online_documentation_button(candidate_node: Node) -> bool:
	if not (candidate_node is Button):
		return false
	var toolbar_button: Button = candidate_node as Button
	return toolbar_button.text == ONLINE_DOCUMENTATION_LABEL
