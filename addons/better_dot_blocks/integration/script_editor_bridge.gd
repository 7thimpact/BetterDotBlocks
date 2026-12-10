@tool
class_name BetterDotBlocksScriptEditorBridge
extends RefCounted
## Bridges BetterDotBlocksWorkspaceView, mode-swap transitions, and theme/scale sync into Godot 4's ScriptEditor.

const SHOW_BLOCKS_BUTTON_TEXT: String = "Show Blocks"
const SHOW_TEXT_BUTTON_TEXT: String = "Show Text"
const ONLINE_DOCUMENTATION_LABEL: String = "Online Docs"
const STARTING_BLOCK_NODE_ID: int = 1
const NEXT_SIBLING_INDEX_OFFSET: int = 1
const SECOND_SIBLING_INDEX_OFFSET: int = 2

const DEFAULT_MINIMUM_VIEWPORT_WIDTH_PIXELS: float = 520.0
const DEFAULT_MINIMUM_VIEWPORT_HEIGHT_PIXELS: float = 340.0
const FALLBACK_VIEWPORT_WIDTH_PIXELS: float = 760.0
const FALLBACK_VIEWPORT_HEIGHT_PIXELS: float = 460.0
const DEFAULT_STRETCH_RATIO_FRACTION: float = 1.0

const WORKSPACE_METHOD_APPLY_THEME: String = "apply_theme_and_scale"


class MountedBridgeControls extends RefCounted:
	var toolbar_separator: VSeparator = null
	var swap_mode_button: Button = null
	var workspace_view: BetterDotBlocksWorkspaceView = null
	var transition_animator: BetterDotBlocksTransitionAnimator = null
	var error_monitor: BetterDotBlocksScriptErrorMonitor = null


class LiveEditorSignalSources extends RefCounted:
	var base_control: Control = null
	var editor_settings: EditorSettings = null


var _script_editor: ScriptEditor = null
var _toolbar_container: HBoxContainer = null
var _tab_container: TabContainer = null
var _bound_code_edit: CodeEdit = null

var _mounted: MountedBridgeControls = MountedBridgeControls.new()
var _signal_sources: LiveEditorSignalSources = LiveEditorSignalSources.new()

var _workspace_state: BetterDotBlocksWorkspaceState = null
var _palette_catalog: BetterDotBlocksPaletteCatalog = null
## Set by the plugin before attaching; null keeps searches and pins for this session only.
var palette_memory_store: BetterDotBlocksPaletteMemoryStore = null
var _gdscript_adapter: BetterDotBlocksGdscriptAdapter = BetterDotBlocksGdscriptAdapter.new()
var _theme_detector: BetterDotBlocksThemeDetector = BetterDotBlocksThemeDetector.new()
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
	if discovered_toolbar == null or discovered_tabs == null:
		return false
	_script_editor = script_editor
	return attach_to_editor_containers(discovered_toolbar, discovered_tabs, workspace_state, palette_catalog)


## Mounts into an already-discovered toolbar and script TabContainer; also lets
## headless tests drive the real toggle flow without a live ScriptEditor.
func attach_to_editor_containers(
	toolbar_container: HBoxContainer,
	tab_container: TabContainer,
	workspace_state: BetterDotBlocksWorkspaceState,
	palette_catalog: BetterDotBlocksPaletteCatalog
) -> bool:
	if toolbar_container == null or tab_container == null or tab_container.get_parent() == null:
		return false
	if workspace_state == null or palette_catalog == null:
		return false
	_toolbar_container = toolbar_container
	_tab_container = tab_container
	_workspace_state = workspace_state
	_palette_catalog = palette_catalog

	_theme_detector.synchronize_workspace_theme_and_scale(
		_workspace_state,
		_resolve_active_code_edit()
	)
	_mount_toolbar_controls()
	_mount_workspace_view()
	_mount_error_monitor()
	_mount_transition_animator()
	refresh_editor_theme_and_scale()
	_connect_editor_signals()
	_evaluate_active_editor_tab()
	return true


func toggle_editor_mode() -> void:
	if _workspace_state == null:
		return
	var is_enabling_blocks: bool = not _workspace_state.mode.is_block_view
	if _try_reverse_running_transition(is_enabling_blocks):
		return
	_complete_active_transition_immediately()
	_switch_block_mode(is_enabling_blocks, true)


func set_block_mode_enabled(is_block_mode_enabled: bool) -> void:
	if _workspace_state == null:
		return
	_complete_active_transition_immediately()
	_switch_block_mode(is_block_mode_enabled, false)


func refresh_editor_theme_and_scale() -> void:
	if _workspace_state == null:
		return
	var active_code_edit: CodeEdit = (
		_bound_code_edit
		if is_instance_valid(_bound_code_edit)
		else _resolve_active_code_edit()
	)
	_theme_detector.synchronize_workspace_theme_and_scale(
		_workspace_state,
		active_code_edit
	)
	_update_workspace_viewport_sizing()
	_apply_workspace_theme_and_scale()


func flush_blocks_to_code_edit() -> void:
	if _is_synchronizing_code or _workspace_state == null:
		return
	if not is_instance_valid(_bound_code_edit):
		return

	_is_synchronizing_code = true
	var document_state: BetterDotBlocksWorkspaceState.WorkspaceDocumentState = (
		_workspace_state.document
	)
	var serialized_source: String = _gdscript_adapter.serialize_blocks_into_source(
		document_state.root_blocks
	)
	var has_patched_text: bool = BetterDotBlocksCodeEditPatcher.apply_source_text(_bound_code_edit, serialized_source)
	_workspace_state.mode.has_unsynced_block_changes = false
	_is_synchronizing_code = false
	if has_patched_text and is_instance_valid(_mounted.error_monitor):
		_mounted.error_monitor.request_validation()


func reload_blocks_from_active_script() -> void:
	if _workspace_state == null or _palette_catalog == null:
		return
	var active_script: Script = _resolve_active_script()
	var active_code_edit: CodeEdit = _resolve_active_code_edit()
	if not _gdscript_adapter.supports_script(active_script) or active_code_edit == null:
		return

	_bound_code_edit = active_code_edit
	_bind_error_monitor()
	_reload_blocks_from_source(_extract_active_source_code(active_code_edit, active_script))


## Undo can legitimately empty the editor, so this never falls back to the saved script source.
func _reload_blocks_from_source(source_code: String) -> void:
	var parsed_blocks: Array[BetterDotBlocksNode] = _gdscript_adapter.parse_source_into_blocks(
		source_code,
		_palette_catalog,
		STARTING_BLOCK_NODE_ID
	)
	var highest_node_id: int = _gdscript_adapter.get_last_highest_node_id()
	_workspace_state.reset_document_blocks(parsed_blocks, highest_node_id)
	_refresh_workspace_view_safely()


func get_swap_mode_button() -> Button:
	return _mounted.swap_mode_button


func get_workspace_view() -> Control:
	return _mounted.workspace_view


func get_transition_animator() -> BetterDotBlocksTransitionAnimator:
	return _mounted.transition_animator


func get_theme_detector() -> BetterDotBlocksThemeDetector:
	return _theme_detector


func get_error_monitor() -> BetterDotBlocksScriptErrorMonitor:
	return _mounted.error_monitor


func detach_from_script_editor() -> void:
	_complete_active_transition_immediately()
	if _has_unsynced_block_changes():
		flush_blocks_to_code_edit()

	_disconnect_editor_signals()

	if is_instance_valid(_tab_container):
		_tab_container.visible = true
	if _workspace_state != null:
		_workspace_state.mode.is_block_view = false
		_workspace_state.mode.is_transition_animating = false

	if is_instance_valid(_mounted.error_monitor):
		_mounted.error_monitor.unbind_code_edit()
	_remove_and_free_control(_mounted.transition_animator)
	_remove_and_free_control(_mounted.workspace_view)
	_remove_and_free_control(_mounted.swap_mode_button)
	_remove_and_free_control(_mounted.toolbar_separator)

	_mounted.transition_animator = null
	_mounted.error_monitor = null
	_mounted.workspace_view = null
	_mounted.swap_mode_button = null
	_mounted.toolbar_separator = null
	_signal_sources.base_control = null
	_signal_sources.editor_settings = null
	_bound_code_edit = null
	_tab_container = null
	_toolbar_container = null
	_script_editor = null


func _switch_block_mode(
	is_block_mode_requested: bool,
	is_animated_toggle: bool
) -> void:
	if is_block_mode_requested:
		_enable_block_mode(is_animated_toggle)
		return
	_disable_block_mode(is_animated_toggle)


## The real views switch immediately in both directions; the animator is only a
## cosmetic overlay on top, so a skipped or interrupted animation can never leave
## the editor showing the wrong view.
func _enable_block_mode(is_animated_toggle: bool) -> void:
	_refresh_active_tab_metadata()
	if not _workspace_state.mode.can_toggle_active_tab:
		_update_swap_button_appearance()
		return
	if not is_instance_valid(_bound_code_edit):
		return

	refresh_editor_theme_and_scale()
	var animator: BetterDotBlocksTransitionAnimator = _resolve_playable_animator(is_animated_toggle)
	if animator != null:
		animator.play_freeze_transition(
			_workspace_state,
			_mounted.workspace_view,
			_bound_code_edit,
			_capture_active_viewport_bounds(),
			_on_freeze_transition_completed
		)
	var active_code_edit: CodeEdit = _resolve_active_code_edit()
	var caret_code_edit: CodeEdit = active_code_edit if active_code_edit != null else _bound_code_edit
	var caret_line_number: int = caret_code_edit.get_caret_line() + 1
	_workspace_state.mode.is_block_view = true
	_update_swap_button_appearance()
	reload_blocks_from_active_script()
	_apply_panel_visibility(true)
	_select_block_at_line(caret_line_number)


func _disable_block_mode(is_animated_toggle: bool) -> void:
	var animator: BetterDotBlocksTransitionAnimator = _resolve_playable_animator(is_animated_toggle)
	if animator != null:
		animator.play_melt_transition(
			_workspace_state,
			_mounted.workspace_view,
			_bound_code_edit,
			_capture_active_viewport_bounds(),
			_on_melt_transition_completed
		)
	if _has_unsynced_block_changes():
		flush_blocks_to_code_edit()
	_place_caret_at_selected_block()

	_workspace_state.mode.is_block_view = false
	_update_swap_button_appearance()
	_apply_panel_visibility(false)
	if animator == null or not animator.is_transition_running():
		_focus_bound_code_edit()


## Switching views keeps the user's place: the text caret lands on the selected block's first
## line, and the block the caret was in is selected when the blocks come back.
func _place_caret_at_selected_block() -> void:
	var selected_node_id: int = _workspace_state.document.selected_node_id
	if selected_node_id == BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID or not is_instance_valid(_bound_code_edit):
		return
	_record_block_line_numbers()
	var line_number: int = BetterDotBlocksBlockLineLocator.find_line_of_node(_workspace_state.document.root_blocks, selected_node_id)
	if line_number == BetterDotBlocksBlockLineLocator.NO_LINE_NUMBER or line_number > _bound_code_edit.get_line_count():
		return
	var line_index: int = line_number - 1
	_bound_code_edit.set_caret_line(line_index)
	_bound_code_edit.set_caret_column(_bound_code_edit.get_first_non_whitespace_column(line_index))
	_bound_code_edit.center_viewport_to_caret()


func _select_block_at_line(line_number: int) -> void:
	var workspace_view: BetterDotBlocksWorkspaceView = _mounted.workspace_view
	if not is_instance_valid(workspace_view):
		return
	_record_block_line_numbers()
	var node_id: int = BetterDotBlocksBlockLineLocator.find_node_id_at_line(_workspace_state.document.root_blocks, line_number)
	if node_id != BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID:
		workspace_view.select_and_reveal_block(node_id)


## Writing the blocks out records the line each one starts on.
func _record_block_line_numbers() -> void:
	_gdscript_adapter.serialize_blocks_into_source(_workspace_state.document.root_blocks)


func _resolve_playable_animator(is_animated_toggle: bool) -> BetterDotBlocksTransitionAnimator:
	var animator: BetterDotBlocksTransitionAnimator = _mounted.transition_animator
	if not is_animated_toggle or not is_instance_valid(animator):
		return null
	if not animator.can_animate_asynchronously():
		return null
	return animator


func _try_reverse_running_transition(is_enabling_blocks: bool) -> bool:
	var animator: BetterDotBlocksTransitionAnimator = _mounted.transition_animator
	if not is_instance_valid(animator) or not animator.can_reverse_transition():
		return false
	if is_enabling_blocks and not _workspace_state.mode.can_toggle_active_tab:
		return false
	var completion_callback: Callable = (
		_on_freeze_transition_completed
		if is_enabling_blocks
		else _on_melt_transition_completed
	)
	if not animator.reverse_transition(completion_callback):
		return false
	_workspace_state.mode.is_block_view = is_enabling_blocks
	_update_swap_button_appearance()
	_apply_panel_visibility(is_enabling_blocks)
	return true


func _on_freeze_transition_completed() -> void:
	if _workspace_state == null or not _workspace_state.mode.is_block_view:
		return
	_apply_panel_visibility(true)


func _on_melt_transition_completed() -> void:
	if _workspace_state == null or _workspace_state.mode.is_block_view:
		return
	_apply_panel_visibility(false)
	_focus_bound_code_edit()


func _focus_bound_code_edit() -> void:
	if is_instance_valid(_bound_code_edit) and _bound_code_edit.is_visible_in_tree():
		_bound_code_edit.grab_focus()


func _complete_active_transition_immediately() -> void:
	var animator: BetterDotBlocksTransitionAnimator = _mounted.transition_animator
	if is_instance_valid(animator) and animator.is_transition_running():
		animator.complete_transition_immediately()


func _handle_active_tab_switched() -> void:
	_complete_active_transition_immediately()
	if _has_unsynced_block_changes():
		flush_blocks_to_code_edit()
	_evaluate_active_editor_tab()


func _evaluate_active_editor_tab() -> void:
	if _workspace_state == null:
		return

	_refresh_active_tab_metadata()
	refresh_editor_theme_and_scale()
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

	var document_state: BetterDotBlocksWorkspaceState.WorkspaceDocumentState = (
		_workspace_state.document
	)
	document_state.active_script = active_script
	document_state.active_script_path = (
		active_script.resource_path
		if active_script != null
		else ""
	)
	_workspace_state.mode.can_toggle_active_tab = can_toggle_tab
	_bound_code_edit = active_code_edit if can_toggle_tab else null
	_bind_error_monitor()


## Rebinding also re-reads the report, so errors introduced in text view show on Freeze.
func _bind_error_monitor() -> void:
	var error_monitor: BetterDotBlocksScriptErrorMonitor = _mounted.error_monitor
	if not is_instance_valid(error_monitor):
		return
	error_monitor.bind_code_edit(_bound_code_edit)
	error_monitor.read_report_now()


func _apply_panel_visibility(is_showing_blocks: bool) -> void:
	var animator: BetterDotBlocksTransitionAnimator = _mounted.transition_animator
	if is_instance_valid(animator) and not animator.is_transition_running():
		animator.visible = false
	if is_instance_valid(_tab_container):
		_tab_container.visible = not is_showing_blocks
	var workspace_view: BetterDotBlocksWorkspaceView = _mounted.workspace_view
	if is_instance_valid(workspace_view):
		workspace_view.visible = is_showing_blocks


func _update_swap_button_appearance() -> void:
	var swap_button: Button = _mounted.swap_mode_button
	if not is_instance_valid(swap_button) or _workspace_state == null:
		return
	var is_showing_blocks: bool = _workspace_state.mode.is_block_view
	swap_button.text = (
		SHOW_TEXT_BUTTON_TEXT
		if is_showing_blocks
		else SHOW_BLOCKS_BUTTON_TEXT
	)
	swap_button.disabled = not _workspace_state.mode.can_toggle_active_tab


func _refresh_workspace_view_safely() -> void:
	var workspace_view: BetterDotBlocksWorkspaceView = _mounted.workspace_view
	if not is_instance_valid(workspace_view):
		return
	var was_synchronizing: bool = _is_synchronizing_code
	_is_synchronizing_code = true
	workspace_view.refresh_palette_categories()
	workspace_view.refresh_document_view()
	_is_synchronizing_code = was_synchronizing


func _apply_workspace_theme_and_scale() -> void:
	var workspace_view: BetterDotBlocksWorkspaceView = _mounted.workspace_view
	if not is_instance_valid(workspace_view):
		return
	if workspace_view.has_method(WORKSPACE_METHOD_APPLY_THEME):
		workspace_view.call(WORKSPACE_METHOD_APPLY_THEME)


func _capture_active_viewport_bounds() -> Rect2:
	var workspace_view: BetterDotBlocksWorkspaceView = _mounted.workspace_view
	if is_instance_valid(workspace_view) and workspace_view.visible and workspace_view.size.x > 1.0:
		return workspace_view.get_global_rect()
	if is_instance_valid(_tab_container) and _tab_container.size.x > 1.0:
		return _tab_container.get_global_rect()
	if is_instance_valid(workspace_view) and workspace_view.size.x > 1.0:
		return workspace_view.get_global_rect()
	return Rect2(
		Vector2.ZERO,
		Vector2(FALLBACK_VIEWPORT_WIDTH_PIXELS, FALLBACK_VIEWPORT_HEIGHT_PIXELS)
	)


func _update_workspace_viewport_sizing() -> void:
	var workspace_view: BetterDotBlocksWorkspaceView = _mounted.workspace_view
	if not is_instance_valid(workspace_view):
		return
	var target_stretch_ratio_fraction: float = DEFAULT_STRETCH_RATIO_FRACTION
	if is_instance_valid(_tab_container):
		target_stretch_ratio_fraction = maxf(
			DEFAULT_STRETCH_RATIO_FRACTION,
			_tab_container.size_flags_stretch_ratio
		)
	workspace_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	workspace_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	workspace_view.size_flags_stretch_ratio = target_stretch_ratio_fraction
	workspace_view.custom_minimum_size = Vector2(
		DEFAULT_MINIMUM_VIEWPORT_WIDTH_PIXELS,
		DEFAULT_MINIMUM_VIEWPORT_HEIGHT_PIXELS
	)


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
	var separator: VSeparator = VSeparator.new()
	var swap_button: Button = Button.new()
	swap_button.text = SHOW_BLOCKS_BUTTON_TEXT
	swap_button.disabled = true
	swap_button.focus_mode = Control.FOCUS_NONE

	_toolbar_container.add_child(separator)
	_toolbar_container.move_child(separator, insertion_index)
	_toolbar_container.add_child(swap_button)
	_toolbar_container.move_child(swap_button, insertion_index + NEXT_SIBLING_INDEX_OFFSET)

	_mounted.toolbar_separator = separator
	_mounted.swap_mode_button = swap_button


func _mount_workspace_view() -> void:
	var workspace_view: BetterDotBlocksWorkspaceView = BetterDotBlocksWorkspaceView.new()
	workspace_view.visible = false
	workspace_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	workspace_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	workspace_view.custom_minimum_size = Vector2(
		DEFAULT_MINIMUM_VIEWPORT_WIDTH_PIXELS,
		DEFAULT_MINIMUM_VIEWPORT_HEIGHT_PIXELS
	)

	var editor_column_parent: Node = _tab_container.get_parent()
	var target_index: int = _tab_container.get_index() + NEXT_SIBLING_INDEX_OFFSET
	editor_column_parent.add_child(workspace_view)
	editor_column_parent.move_child(workspace_view, target_index)
	_mounted.workspace_view = workspace_view
	workspace_view.set_palette_memory_store(palette_memory_store)
	workspace_view.initialize_workspace(_workspace_state, _palette_catalog)


## The monitor lives under the workspace view so it is freed with it on detach.
func _mount_error_monitor() -> void:
	var error_monitor: BetterDotBlocksScriptErrorMonitor = BetterDotBlocksScriptErrorMonitor.new()
	error_monitor.report_changed.connect(_on_script_error_report_changed)
	_mounted.workspace_view.add_child(error_monitor)
	_mounted.error_monitor = error_monitor


## The animator is a top-level overlay, so the split container never lays it out
## and both real views keep their exact geometry underneath it.
func _mount_transition_animator() -> void:
	var animator: BetterDotBlocksTransitionAnimator = BetterDotBlocksTransitionAnimator.new()
	animator.visible = false

	var editor_column_parent: Node = _tab_container.get_parent()
	var target_index: int = mini(
		editor_column_parent.get_child_count(),
		_tab_container.get_index() + SECOND_SIBLING_INDEX_OFFSET
	)
	editor_column_parent.add_child(animator)
	if target_index < editor_column_parent.get_child_count():
		editor_column_parent.move_child(animator, target_index)
	_mounted.transition_animator = animator


func _connect_editor_signals() -> void:
	if is_instance_valid(_script_editor) and not _script_editor.editor_script_changed.is_connected(_on_editor_script_changed):
		_script_editor.editor_script_changed.connect(_on_editor_script_changed)
	if is_instance_valid(_tab_container) and not _tab_container.tab_changed.is_connected(_on_editor_tab_changed):
		_tab_container.tab_changed.connect(_on_editor_tab_changed)

	var swap_button: Button = _mounted.swap_mode_button
	if is_instance_valid(swap_button) and not swap_button.pressed.is_connected(_on_swap_mode_button_pressed):
		swap_button.pressed.connect(_on_swap_mode_button_pressed)

	var workspace_view: BetterDotBlocksWorkspaceView = _mounted.workspace_view
	if is_instance_valid(workspace_view) and not workspace_view.blocks_modified.is_connected(_on_workspace_blocks_modified):
		workspace_view.blocks_modified.connect(_on_workspace_blocks_modified)
	if is_instance_valid(workspace_view) and not workspace_view.history_step_requested.is_connected(_on_workspace_history_step_requested):
		workspace_view.history_step_requested.connect(_on_workspace_history_step_requested)

	_connect_theme_and_settings_signals()


func _connect_theme_and_settings_signals() -> void:
	var live_base_control: Control = _theme_detector.fetch_live_base_control()
	if is_instance_valid(live_base_control):
		_signal_sources.base_control = live_base_control
		if not live_base_control.theme_changed.is_connected(_on_editor_theme_or_settings_changed):
			live_base_control.theme_changed.connect(_on_editor_theme_or_settings_changed)

	var live_settings: EditorSettings = _theme_detector.fetch_live_editor_settings()
	if live_settings != null:
		_signal_sources.editor_settings = live_settings
		if not live_settings.settings_changed.is_connected(_on_editor_theme_or_settings_changed):
			live_settings.settings_changed.connect(_on_editor_theme_or_settings_changed)


func _disconnect_editor_signals() -> void:
	if is_instance_valid(_script_editor) and _script_editor.editor_script_changed.is_connected(_on_editor_script_changed):
		_script_editor.editor_script_changed.disconnect(_on_editor_script_changed)
	if is_instance_valid(_tab_container) and _tab_container.tab_changed.is_connected(_on_editor_tab_changed):
		_tab_container.tab_changed.disconnect(_on_editor_tab_changed)

	var swap_button: Button = _mounted.swap_mode_button
	if is_instance_valid(swap_button) and swap_button.pressed.is_connected(_on_swap_mode_button_pressed):
		swap_button.pressed.disconnect(_on_swap_mode_button_pressed)

	var workspace_view: BetterDotBlocksWorkspaceView = _mounted.workspace_view
	if is_instance_valid(workspace_view) and workspace_view.blocks_modified.is_connected(_on_workspace_blocks_modified):
		workspace_view.blocks_modified.disconnect(_on_workspace_blocks_modified)
	if is_instance_valid(workspace_view) and workspace_view.history_step_requested.is_connected(_on_workspace_history_step_requested):
		workspace_view.history_step_requested.disconnect(_on_workspace_history_step_requested)

	_disconnect_theme_and_settings_signals()


func _disconnect_theme_and_settings_signals() -> void:
	var live_base_control: Control = _signal_sources.base_control
	if is_instance_valid(live_base_control) and live_base_control.theme_changed.is_connected(_on_editor_theme_or_settings_changed):
		live_base_control.theme_changed.disconnect(_on_editor_theme_or_settings_changed)

	var live_settings: EditorSettings = _signal_sources.editor_settings
	if live_settings != null and live_settings.settings_changed.is_connected(_on_editor_theme_or_settings_changed):
		live_settings.settings_changed.disconnect(_on_editor_theme_or_settings_changed)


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


func _on_editor_theme_or_settings_changed() -> void:
	refresh_editor_theme_and_scale()


func _on_script_error_report_changed(report: BetterDotBlocksScriptErrorReport) -> void:
	var workspace_view: BetterDotBlocksWorkspaceView = _mounted.workspace_view
	if is_instance_valid(workspace_view):
		workspace_view.display_script_error_report(report)


func _on_workspace_blocks_modified() -> void:
	if _is_synchronizing_code or _workspace_state == null:
		return
	if not _workspace_state.mode.is_block_view:
		return
	_workspace_state.mode.has_unsynced_block_changes = true
	flush_blocks_to_code_edit()


## Every block edit is one CodeEdit undo step (see BetterDotBlocksCodeEditPatcher), so stepping the
## CodeEdit history and reparsing gives block view the same undo history as text view.
func _on_workspace_history_step_requested(is_redo: bool) -> void:
	if _workspace_state == null or not _workspace_state.mode.is_block_view:
		return
	if not is_instance_valid(_bound_code_edit):
		return
	if _has_unsynced_block_changes():
		flush_blocks_to_code_edit()
	var can_step: bool = _bound_code_edit.has_redo() if is_redo else _bound_code_edit.has_undo()
	if not can_step:
		return
	if is_redo:
		_bound_code_edit.redo()
	else:
		_bound_code_edit.undo()
	_reload_blocks_from_source(_bound_code_edit.text)
	if is_instance_valid(_mounted.error_monitor):
		_mounted.error_monitor.request_validation()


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
	for child_node: Node in script_editor.get_children():
		if child_node is VBoxContainer:
			return child_node as VBoxContainer
	return null


func _find_main_split_container(script_editor: ScriptEditor) -> HSplitContainer:
	var main_vertical_container: VBoxContainer = _find_main_vertical_container(script_editor)
	var search_parent: Node = (
		main_vertical_container
		if main_vertical_container != null
		else script_editor
	)
	for child_node: Node in search_parent.get_children():
		if child_node is HSplitContainer:
			return child_node as HSplitContainer
	return null


func _find_direct_menu_toolbar(parent_node: Node) -> HBoxContainer:
	for child_node: Node in parent_node.get_children():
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
	for child_node: Node in container_node.get_children():
		if child_node is MenuButton:
			return true
	return false


func _find_toolbar_insertion_index(toolbar_container: HBoxContainer) -> int:
	for child_node: Node in toolbar_container.get_children():
		if _is_online_documentation_button(child_node):
			return child_node.get_index()
	return toolbar_container.get_child_count()


func _is_online_documentation_button(candidate_node: Node) -> bool:
	if not (candidate_node is Button):
		return false
	var toolbar_button: Button = candidate_node as Button
	return toolbar_button.text == ONLINE_DOCUMENTATION_LABEL
