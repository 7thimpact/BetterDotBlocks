@tool
class_name BetterDotBlocksWorkspaceView
extends HSplitContainer
## Split-pane Droplet workspace pairing the 2-column category palette with the line-numbered canvas.

signal blocks_modified()
## Block view has no history of its own: the bridge steps the script's CodeEdit history instead.
signal history_step_requested(is_redo: bool)

const FALLBACK_INTERFACE_SCALE_FRACTION: float = 1.0
const HISTORY_DIRECTION_NONE: int = 0
const HISTORY_DIRECTION_UNDO: int = 1
const HISTORY_DIRECTION_REDO: int = 2
const EMPTY_PINNED_MESSAGE: String = "Nothing pinned yet. Right-click any block and choose \"Pin to Pinned\" to keep it here."
const NO_SEARCH_RESULTS_MESSAGE_FORMAT: String = "No blocks match \"%s\"."


class TemplateInsertionSlot extends RefCounted:
	var container_node_id: int = BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID
	var insertion_index: int = BetterDotBlocksTreeEditor.APPEND_AT_END_INDEX
	var can_redirect_to_selected_container: bool = true


class WorkspaceChildControls extends RefCounted:
	var palette_column: VBoxContainer = null
	var category_header: BetterDotBlocksCategoryHeader = null
	var search_bar: BetterDotBlocksPaletteSearchBar = null
	var palette_drawer: BetterDotBlocksPaletteDrawer = null
	var canvas_panel: BetterDotBlocksCanvasPanel = null


var _controls: WorkspaceChildControls = WorkspaceChildControls.new()
var _tree_editor: BetterDotBlocksTreeEditor = BetterDotBlocksTreeEditor.new()
var _clipboard_transfer: BetterDotBlocksBlockClipboardTransfer = BetterDotBlocksBlockClipboardTransfer.new()
var _group_mover: BetterDotBlocksBlockGroupMover = BetterDotBlocksBlockGroupMover.new()
var _keyboard_navigator: BetterDotBlocksBlockKeyboardNavigator = BetterDotBlocksBlockKeyboardNavigator.new()
## Nullable until initialize_workspace binds the plugin's shared workspace state and catalog.
var _workspace_state: BetterDotBlocksWorkspaceState = null
var _palette_catalog: BetterDotBlocksPaletteCatalog = null
## Nullable: without a store, searches and pins still work but last only for this session.
var _palette_memory_store: BetterDotBlocksPaletteMemoryStore = null
## Once the user drags the divider, window resizes stop overriding their chosen palette width.
var _has_user_resized_palette: bool = false


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	split_offset = BetterDotBlocksPaletteTheme.PALETTE_DEFAULT_WIDTH_PIXELS
	dragged.connect(_handle_divider_dragged)
	_build_split_columns()


func _notification(what_notification: int) -> void:
	if what_notification == NOTIFICATION_RESIZED:
		_update_palette_split()


## Runs in _input because the editor's own Find, Undo and Delete shortcuts would otherwise take
## these keys while the hidden script text editor still owns them.
func _input(input_event: InputEvent) -> void:
	if _workspace_state == null or not is_visible_in_tree():
		return
	var key_event: InputEventKey = input_event as InputEventKey
	if key_event == null or not key_event.pressed:
		return
	if _handle_workspace_shortcut(key_event):
		get_viewport().set_input_as_handled()


func _handle_workspace_shortcut(key_event: InputEventKey) -> bool:
	if _is_search_shortcut(key_event) and _is_pointer_or_focus_inside():
		focus_palette_search()
		return true
	# Editing keys only act on blocks once the user is working in the block view, and never
	# while a socket or the search field is focused, which keep their own text undo and delete.
	if not _is_focus_inside() or _is_text_field_focused():
		return false
	var history_direction: int = resolve_history_direction(key_event)
	if history_direction != HISTORY_DIRECTION_NONE:
		history_step_requested.emit(history_direction == HISTORY_DIRECTION_REDO)
		return true
	if _is_delete_key(key_event):
		return _delete_selected_block()
	if _handle_navigation_shortcut(key_event):
		return true
	return _handle_clipboard_shortcut(key_event)


## Arrows walk the blocks, Alt+arrows move the selected one, Enter or F2 starts typing in its first
## socket and Escape drops the selection, so blocks can be edited without reaching for the mouse.
func _handle_navigation_shortcut(key_event: InputEventKey) -> bool:
	if key_event.is_command_or_control_pressed() or key_event.shift_pressed:
		return false
	# A focused palette list, button or dropdown keeps its own arrow, Enter and Escape keys.
	if not _is_canvas_focused():
		return false
	match key_event.keycode:
		KEY_UP:
			return _handle_vertical_arrow(key_event, BetterDotBlocksBlockKeyboardNavigator.DIRECTION_UP)
		KEY_DOWN:
			return _handle_vertical_arrow(key_event, BetterDotBlocksBlockKeyboardNavigator.DIRECTION_DOWN)
		KEY_ENTER, KEY_KP_ENTER, KEY_F2:
			return not key_event.echo and _focus_selected_block_socket()
		KEY_ESCAPE:
			return not key_event.echo and _clear_block_selection()
	return false


func _handle_vertical_arrow(key_event: InputEventKey, direction: int) -> bool:
	if key_event.alt_pressed:
		return _move_selected_block(direction)
	return _select_neighbour_block(direction)


## Holding the arrow at the first or last block still counts as handled, so the canvas does not
## scroll away from the selection.
func _select_neighbour_block(direction: int) -> bool:
	var selected_node_id: int = _workspace_state.document.selected_node_id
	if selected_node_id == BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID:
		return false
	var neighbour_node_id: int = _keyboard_navigator.find_neighbour_block_id(_workspace_state, selected_node_id, direction)
	if neighbour_node_id == BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID:
		return true
	var no_group_node_ids: Array[int] = []
	_apply_selection(neighbour_node_id, no_group_node_ids)
	_controls.canvas_panel.scroll_block_into_view(neighbour_node_id)
	return true


## Only a single selection moves: a group has no one sibling to swap with.
func _move_selected_block(direction: int) -> bool:
	var selected_node_id: int = _workspace_state.document.selected_node_id
	if selected_node_id == BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID:
		return false
	if _workspace_state.document.selected_node_ids.size() > 1:
		return false
	if _keyboard_navigator.move_block_among_siblings(_workspace_state, selected_node_id, direction):
		_commit_block_change()
		# The canvas lays out the rebuilt blocks at the end of the frame, so scroll after that.
		_controls.canvas_panel.scroll_block_into_view.call_deferred(selected_node_id)
	return true


func _focus_selected_block_socket() -> bool:
	var selected_node_id: int = _workspace_state.document.selected_node_id
	if selected_node_id == BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID:
		return false
	var block_widget: BetterDotBlocksBlockWidget = _controls.canvas_panel.find_block_widget(selected_node_id)
	return block_widget != null and block_widget.focus_first_socket_field()


func _clear_block_selection() -> bool:
	if _list_current_selection().is_empty():
		return false
	var no_node_ids: Array[int] = []
	_apply_selection(BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID, no_node_ids)
	return true


## Ctrl+C, Ctrl+X, Ctrl+V and Ctrl+D (Cmd on macOS) copy, cut, paste and duplicate line blocks as
## GDScript text, so a copied stack also pastes into the text editor or another script.
func _handle_clipboard_shortcut(key_event: InputEventKey) -> bool:
	if key_event.echo or not key_event.is_command_or_control_pressed() or key_event.shift_pressed:
		return false
	match key_event.keycode:
		KEY_C:
			return _copy_selection_to_clipboard()
		KEY_X:
			return _copy_selection_to_clipboard() and _delete_selected_block()
		KEY_V:
			return _paste_clipboard_blocks()
		KEY_D:
			return _commit_if_any(_clipboard_transfer.duplicate_selection(_workspace_state, _palette_catalog))
	return false


## The right-clicked block joins the action: it copies the whole selection when it is part of it,
## otherwise just itself, and pastes go straight below it.
func _handle_block_clipboard_action_requested(node_id: int, action_id: int) -> void:
	if _workspace_state == null:
		return
	if not _list_current_selection().has(node_id):
		var single_selection: Array[int] = [node_id]
		_apply_selection(node_id, single_selection)
	if action_id == BetterDotBlocksBlockWidget.CONTEXT_ACTION_COPY_ID:
		_copy_selection_to_clipboard()
		return
	_workspace_state.document.selected_node_id = node_id
	_paste_clipboard_blocks()


func _copy_selection_to_clipboard() -> bool:
	var copied_source: String = _clipboard_transfer.copy_selection_as_source(_workspace_state)
	if copied_source.is_empty():
		return false
	DisplayServer.clipboard_set(copied_source)
	return true


func _paste_clipboard_blocks() -> bool:
	var clipboard_text: String = DisplayServer.clipboard_get()
	return _commit_if_any(_clipboard_transfer.paste_source(_workspace_state, clipboard_text, _palette_catalog))


func _commit_if_any(changed_nodes: Array[BetterDotBlocksNode]) -> bool:
	if changed_nodes.is_empty():
		return false
	_commit_block_change()
	return true


## Ctrl+Z undoes; Ctrl+Shift+Z and Ctrl+Y redo (Cmd on macOS), matching Godot's script editor.
static func resolve_history_direction(key_event: InputEventKey) -> int:
	if key_event.echo or not key_event.is_command_or_control_pressed():
		return HISTORY_DIRECTION_NONE
	if key_event.keycode == KEY_Z:
		return HISTORY_DIRECTION_REDO if key_event.shift_pressed else HISTORY_DIRECTION_UNDO
	if key_event.keycode == KEY_Y:
		return HISTORY_DIRECTION_REDO
	return HISTORY_DIRECTION_NONE


static func _is_delete_key(key_event: InputEventKey) -> bool:
	if key_event.echo:
		return false
	return key_event.keycode == KEY_DELETE or key_event.keycode == KEY_BACKSPACE


func _delete_selected_block() -> bool:
	if _workspace_state.document.selected_node_ids.size() > 1:
		if _group_mover.delete_group(_workspace_state, _workspace_state.document.selected_node_ids):
			_commit_block_change()
		return true
	var selected_node_id: int = _workspace_state.document.selected_node_id
	if selected_node_id == BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID:
		return false
	_handle_block_delete_requested(selected_node_id)
	return true


func _is_focus_inside() -> bool:
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	return focus_owner != null and (focus_owner == self or is_ancestor_of(focus_owner))


func _is_canvas_focused() -> bool:
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	var canvas_panel: Control = _controls.canvas_panel
	if focus_owner == null or canvas_panel == null:
		return false
	return focus_owner == self or focus_owner == canvas_panel or canvas_panel.is_ancestor_of(focus_owner)


func _is_text_field_focused() -> bool:
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	return focus_owner is LineEdit or focus_owner is TextEdit


func set_palette_memory_store(palette_memory_store: BetterDotBlocksPaletteMemoryStore) -> void:
	_palette_memory_store = palette_memory_store


func focus_palette_search() -> void:
	if _controls.search_bar != null:
		_controls.search_bar.focus_search_field()


static func _is_search_shortcut(input_event: InputEvent) -> bool:
	var key_event: InputEventKey = input_event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return false
	return key_event.keycode == KEY_F and key_event.is_command_or_control_pressed()


func _is_pointer_or_focus_inside() -> bool:
	if get_global_rect().has_point(get_global_mouse_position()):
		return true
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	return focus_owner != null and is_ancestor_of(focus_owner)


func initialize_workspace(
	workspace_state: BetterDotBlocksWorkspaceState,
	palette_catalog: BetterDotBlocksPaletteCatalog
) -> void:
	_workspace_state = workspace_state
	_palette_catalog = palette_catalog
	if _workspace_state == null or _palette_catalog == null:
		return

	var current_categories: Array[BetterDotBlocksPaletteCategory] = (
		_workspace_state.palette.categories
	)
	if current_categories.is_empty():
		_palette_catalog.populate_workspace_palette(_workspace_state)

	_connect_filter_signal_once()
	_sync_palette_memory_controls()
	refresh_palette_categories()
	apply_theme_and_scale()
	refresh_document_view()


func apply_theme_and_scale() -> void:
	if _workspace_state == null:
		return
	var is_dark_theme: bool = _workspace_state.mode.is_dark_theme
	var interface_scale_fraction: float = _workspace_state.compute_interface_scale_fraction()
	var canvas_scale_fraction: float = _workspace_state.compute_effective_scale_fraction()
	if _controls.category_header != null:
		_controls.category_header.apply_visual_theme(is_dark_theme, interface_scale_fraction)
	if _controls.search_bar != null:
		_controls.search_bar.apply_visual_theme(is_dark_theme, interface_scale_fraction)
	if _controls.palette_drawer != null:
		_controls.palette_drawer.apply_visual_theme(is_dark_theme, interface_scale_fraction)
	if _controls.canvas_panel != null:
		var canvas_panel: BetterDotBlocksCanvasPanel = _controls.canvas_panel
		canvas_panel.apply_toolbar_scale(interface_scale_fraction)
		canvas_panel.apply_visual_theme(is_dark_theme, canvas_scale_fraction)
		canvas_panel.set_zoom_display(_workspace_state.mode.zoom_fraction)
	_update_palette_split()


func get_palette_column_width_pixels() -> float:
	var palette_column: VBoxContainer = _controls.palette_column
	if palette_column != null and palette_column.size.x > 1.0:
		return palette_column.size.x
	return BetterDotBlocksPaletteTheme.compute_palette_width_pixels(
		size.x,
		_resolve_interface_scale_fraction()
	)


func _update_palette_split() -> void:
	var palette_column: VBoxContainer = _controls.palette_column
	if palette_column == null:
		return
	var interface_scale_fraction: float = _resolve_interface_scale_fraction()
	palette_column.custom_minimum_size.x = (
		BetterDotBlocksPaletteTheme.compute_palette_minimum_width_pixels(
			size.x,
			interface_scale_fraction
		)
	)
	if _has_user_resized_palette or size.x <= 0.0:
		return
	split_offset = roundi(
		BetterDotBlocksPaletteTheme.compute_palette_width_pixels(size.x, interface_scale_fraction)
	)


func _resolve_interface_scale_fraction() -> float:
	if _workspace_state == null:
		return FALLBACK_INTERFACE_SCALE_FRACTION
	return _workspace_state.compute_interface_scale_fraction()


func _handle_divider_dragged(_offset_pixels: int) -> void:
	_has_user_resized_palette = true


func _handle_zoom_step_requested(step_count: int) -> void:
	if _workspace_state == null:
		return
	if _workspace_state.step_zoom_by_steps(step_count):
		apply_theme_and_scale()


func _handle_zoom_reset_requested() -> void:
	if _workspace_state == null:
		return
	if _workspace_state.set_zoom_fraction(BetterDotBlocksWorkspaceState.DEFAULT_ZOOM_FRACTION):
		apply_theme_and_scale()


func refresh_palette_categories() -> void:
	if _workspace_state == null or _palette_catalog == null:
		return
	var category_header: BetterDotBlocksCategoryHeader = _controls.category_header
	if category_header == null:
		return
	var visible_categories: Array[BetterDotBlocksPaletteCategory] = (
		_palette_catalog.list_visible_categories_for_workspace(_workspace_state)
	)
	var selected_category_id: String = _resolve_visible_selected_category(visible_categories)
	_workspace_state.palette.selected_category_id = selected_category_id
	category_header.configure_categories(visible_categories, selected_category_id)
	_refresh_palette_drawer()


func _resolve_visible_selected_category(
	visible_categories: Array[BetterDotBlocksPaletteCategory]
) -> String:
	var current_id: String = _workspace_state.palette.selected_category_id
	for category: BetterDotBlocksPaletteCategory in visible_categories:
		if category.category_id == current_id:
			return current_id
	if visible_categories.is_empty():
		return ""
	return visible_categories[0].category_id


func _connect_filter_signal_once() -> void:
	var category_header: BetterDotBlocksCategoryHeader = _controls.category_header
	if category_header == null:
		return
	if category_header.node_filter_changed.is_connected(_handle_node_filter_changed):
		return
	category_header.node_filter_changed.connect(_handle_node_filter_changed)


func _handle_node_filter_changed(filter_tag: String) -> void:
	_workspace_state.palette.selected_node_filter = filter_tag
	refresh_palette_categories()


func refresh_document_view() -> void:
	if _workspace_state == null or _controls.canvas_panel == null:
		return
	_clear_missing_selected_container()
	var root_blocks: Array[BetterDotBlocksNode] = _workspace_state.document.root_blocks
	var selected_container_id: int = _workspace_state.document.selected_container_node_id
	var selected_node_id: int = _workspace_state.document.selected_node_id
	var canvas_panel: BetterDotBlocksCanvasPanel = _controls.canvas_panel
	_prune_missing_multi_selection()
	canvas_panel.update_multi_selection_highlight(_workspace_state.document.selected_node_ids)
	canvas_panel.render_document_blocks(root_blocks, selected_container_id, selected_node_id)


func get_category_header() -> BetterDotBlocksCategoryHeader:
	return _controls.category_header


func get_palette_drawer() -> BetterDotBlocksPaletteDrawer:
	return _controls.palette_drawer


func get_canvas_panel() -> BetterDotBlocksCanvasPanel:
	return _controls.canvas_panel


func collect_visible_transition_snapshots(maximum_snapshot_count: int) -> Array[Dictionary]:
	if _controls.canvas_panel == null:
		return []
	return _controls.canvas_panel.collect_visible_transition_snapshots(maximum_snapshot_count)


func display_script_error_report(report: BetterDotBlocksScriptErrorReport) -> void:
	if _controls.canvas_panel != null:
		_controls.canvas_panel.display_script_error_report(report)


func scroll_canvas_to_line_number(line_number: int) -> void:
	if _controls.canvas_panel != null:
		_controls.canvas_panel.scroll_to_line_number(line_number)


func get_palette_column_global_rect() -> Rect2:
	if _controls.palette_column == null:
		return Rect2()
	return _controls.palette_column.get_global_rect()


## Slides the real palette left by offset_pixels for the Freeze transition; zero restores the layout.
func set_palette_slide_offset_pixels(offset_pixels: float) -> void:
	if _controls.palette_column == null:
		return
	var is_sliding: bool = offset_pixels > 0.0
	clip_contents = is_sliding
	if not is_sliding:
		queue_sort()
		return
	_controls.palette_column.position.x = -offset_pixels


func get_canvas_gutter_global_rect() -> Rect2:
	if _controls.canvas_panel == null:
		return Rect2()
	return _controls.canvas_panel.get_gutter_global_rect()


func _build_split_columns() -> void:
	var palette_column: VBoxContainer = VBoxContainer.new()
	palette_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	palette_column.custom_minimum_size = Vector2(
		float(BetterDotBlocksPaletteTheme.PALETTE_MINIMUM_WIDTH_PIXELS),
		0.0
	)
	palette_column.add_theme_constant_override("separation", 0)
	add_child(palette_column)
	_controls.palette_column = palette_column

	var category_header: BetterDotBlocksCategoryHeader = BetterDotBlocksCategoryHeader.new()
	category_header.category_selected.connect(_handle_category_selected)
	palette_column.add_child(category_header)
	_controls.category_header = category_header

	category_header.canvas_blocks_trashed.connect(_handle_blocks_trashed)

	var search_bar: BetterDotBlocksPaletteSearchBar = BetterDotBlocksPaletteSearchBar.new()
	search_bar.search_query_changed.connect(_handle_search_query_changed)
	search_bar.search_submitted.connect(_handle_search_submitted)
	search_bar.recent_searches_clear_requested.connect(_handle_recent_searches_clear_requested)
	palette_column.add_child(search_bar)
	_controls.search_bar = search_bar

	var palette_drawer: BetterDotBlocksPaletteDrawer = BetterDotBlocksPaletteDrawer.new()
	palette_drawer.template_activated.connect(_handle_palette_template_activated)
	palette_drawer.template_pin_toggled.connect(_handle_template_pin_toggled)
	palette_drawer.canvas_blocks_trashed.connect(_handle_blocks_trashed)
	palette_column.add_child(palette_drawer)
	_controls.palette_drawer = palette_drawer

	var canvas_panel: BetterDotBlocksCanvasPanel = _create_canvas_panel()
	add_child(canvas_panel)
	_controls.canvas_panel = canvas_panel


func _create_canvas_panel() -> BetterDotBlocksCanvasPanel:
	var canvas_panel: BetterDotBlocksCanvasPanel = BetterDotBlocksCanvasPanel.new()
	canvas_panel.template_dropped.connect(_handle_canvas_template_dropped)
	canvas_panel.block_relocation_requested.connect(_handle_block_relocation_requested)
	canvas_panel.socket_drop_requested.connect(_handle_socket_drop_requested)
	canvas_panel.socket_value_changed.connect(_handle_socket_value_changed)
	canvas_panel.container_target_toggled.connect(_handle_container_target_toggled)
	canvas_panel.target_reset_requested.connect(_handle_target_reset_requested)
	canvas_panel.block_selected.connect(_handle_block_selected)
	canvas_panel.block_selection_toggled.connect(_handle_block_selection_toggled)
	canvas_panel.box_selection_finished.connect(_handle_box_selection_finished)
	canvas_panel.block_group_relocation_requested.connect(_handle_block_group_relocation_requested)
	canvas_panel.drag_group_resolver = _resolve_drag_group
	canvas_panel.block_duplicate_requested.connect(_handle_block_duplicate_requested)
	canvas_panel.block_delete_requested.connect(_handle_block_delete_requested)
	canvas_panel.block_clipboard_action_requested.connect(_handle_block_clipboard_action_requested)
	canvas_panel.variable_typing_requested.connect(_handle_variable_typing_requested)
	canvas_panel.zoom_step_requested.connect(_handle_zoom_step_requested)
	canvas_panel.zoom_reset_requested.connect(_handle_zoom_reset_requested)
	return canvas_panel


## Shows search results while a query is typed, otherwise the selected category.
func _refresh_palette_drawer() -> void:
	if _workspace_state == null or _palette_catalog == null or _controls.palette_drawer == null:
		return
	var search_query: String = _workspace_state.palette.search_query.strip_edges()
	if search_query.is_empty():
		_display_category_templates(_workspace_state.palette.selected_category_id)
		return
	_controls.palette_drawer.show_search_results(
		_palette_catalog.search_templates(search_query, _workspace_state),
		_palette_catalog.categories_by_id,
		NO_SEARCH_RESULTS_MESSAGE_FORMAT % search_query
	)


func _display_category_templates(category_id: String) -> void:
	if _workspace_state == null or _palette_catalog == null or _controls.palette_drawer == null:
		return
	var category_templates: Array[BetterDotBlocksTemplate] = (
		_palette_catalog.list_templates_for_workspace_category(_workspace_state, category_id)
	)
	var empty_message: String = (
		EMPTY_PINNED_MESSAGE
		if category_id == BetterDotBlocksPaletteCatalog.CATEGORY_PINNED
		else ""
	)
	_controls.palette_drawer.show_templates(category_templates, empty_message)


## Picking a category means the user is browsing again, so an active search is cleared.
func _handle_category_selected(category_id: String) -> void:
	if _workspace_state == null:
		return
	_workspace_state.palette.selected_category_id = category_id
	if _controls.search_bar != null and not _controls.search_bar.get_query_text().is_empty():
		_controls.search_bar.set_query_text("")
		return
	_display_category_templates(category_id)


func _handle_search_query_changed(query: String) -> void:
	if _workspace_state == null:
		return
	_workspace_state.palette.search_query = query
	_refresh_palette_drawer()


## Enter inserts the best match exactly like clicking it, then the search counts as used.
func _handle_search_submitted(query: String) -> void:
	if _workspace_state == null or _palette_catalog == null:
		return
	var search_results: Array[BetterDotBlocksTemplate] = _palette_catalog.search_templates(
		query,
		_workspace_state
	)
	if search_results.is_empty():
		return
	_handle_palette_template_activated(search_results[0].identity.template_id)


func _handle_recent_searches_clear_requested() -> void:
	if _workspace_state == null or not _workspace_state.clear_recent_searches():
		return
	_save_palette_memory()
	_sync_palette_memory_controls()


func _handle_template_pin_toggled(template_id: String) -> void:
	if _workspace_state == null:
		return
	_workspace_state.toggle_template_pin(template_id)
	_save_palette_memory()
	_sync_palette_memory_controls()
	var is_showing_pinned: bool = (
		_workspace_state.palette.selected_category_id == BetterDotBlocksPaletteCatalog.CATEGORY_PINNED
	)
	if is_showing_pinned and _workspace_state.palette.search_query.strip_edges().is_empty():
		_display_category_templates(BetterDotBlocksPaletteCatalog.CATEGORY_PINNED)


## A search counts as recent once one of its results is actually used, not on every keystroke.
func _record_active_search() -> void:
	if _workspace_state == null:
		return
	if not _workspace_state.record_recent_search(_workspace_state.palette.search_query):
		return
	_save_palette_memory()
	_sync_palette_memory_controls()


func _save_palette_memory() -> void:
	if _palette_memory_store != null:
		_palette_memory_store.save_from_workspace(_workspace_state)


func _sync_palette_memory_controls() -> void:
	if _workspace_state == null:
		return
	if _controls.search_bar != null:
		_controls.search_bar.set_recent_searches(_workspace_state.palette.recent_searches)
	if _controls.palette_drawer != null:
		_controls.palette_drawer.set_pinned_template_ids(_workspace_state.palette.pinned_template_ids)


func _handle_palette_template_activated(template_id: String) -> void:
	_record_active_search()
	var click_slot: TemplateInsertionSlot = TemplateInsertionSlot.new()
	click_slot.can_redirect_to_selected_container = true
	_insert_template_by_id(template_id, click_slot)


func _handle_canvas_template_dropped(
	template_id: String,
	target_container_node_id: int,
	insertion_index: int
) -> void:
	_record_active_search()
	var drop_slot: TemplateInsertionSlot = TemplateInsertionSlot.new()
	drop_slot.container_node_id = target_container_node_id
	drop_slot.insertion_index = insertion_index
	drop_slot.can_redirect_to_selected_container = false
	_insert_template_by_id(template_id, drop_slot)


func _insert_template_by_id(template_id: String, insertion_slot: TemplateInsertionSlot) -> void:
	if _workspace_state == null or _palette_catalog == null:
		return
	var selected_template: BetterDotBlocksTemplate = _palette_catalog.find_template_by_id(
		template_id
	)
	if selected_template == null:
		return
	# The catalog is passed so YAML multi-line expansions and companion else blocks materialize.
	var inserted_nodes: Array[BetterDotBlocksNode] = _tree_editor.insert_template_at_position(
		_workspace_state,
		selected_template,
		insertion_slot.container_node_id,
		insertion_slot.insertion_index,
		_palette_catalog,
		insertion_slot.can_redirect_to_selected_container
	)
	if inserted_nodes.is_empty():
		return
	_commit_block_change()


func _handle_block_relocation_requested(
	node_id: int,
	target_container_node_id: int,
	insertion_index: int
) -> void:
	if _workspace_state == null:
		return
	var has_relocated_block: bool = _tree_editor.relocate_existing_node(
		_workspace_state,
		node_id,
		target_container_node_id,
		insertion_index
	)
	if has_relocated_block:
		_commit_block_change()


func _handle_socket_drop_requested(
	drag_payload: Dictionary,
	target_node_id: int,
	socket_index: int
) -> void:
	if _workspace_state == null or _palette_catalog == null:
		return
	var has_filled_socket: bool = false
	if BetterDotBlocksBlockWidget.is_palette_template_drag_data(drag_payload):
		var template_id: String = BetterDotBlocksBlockWidget.extract_dragged_template_id(drag_payload)
		_record_active_search()
		has_filled_socket = _tree_editor.drop_template_into_socket(
			_workspace_state,
			_palette_catalog.find_template_by_id(template_id),
			target_node_id,
			socket_index
		)
	if BetterDotBlocksBlockWidget.is_canvas_block_drag_data(drag_payload):
		has_filled_socket = _tree_editor.drop_existing_node_into_socket(
			_workspace_state,
			BetterDotBlocksBlockWidget.extract_dragged_node_id(drag_payload),
			target_node_id,
			socket_index
		)
	if has_filled_socket:
		_commit_block_change()


func _handle_block_selected(node_id: int) -> void:
	if _workspace_state == null or _controls.canvas_panel == null:
		return
	var no_group_node_ids: Array[int] = []
	_apply_selection(node_id, no_group_node_ids)
	# Moves keyboard focus into the block view so Delete and Ctrl+Z act on blocks, not another dock;
	# a socket being typed in keeps its focus.
	if is_inside_tree() and not _is_text_field_focused():
		_controls.canvas_panel.grab_focus()


## The first toggle keeps the block that was already selected, so Shift-click grows a selection.
func _handle_block_selection_toggled(node_id: int) -> void:
	if _workspace_state == null or _controls.canvas_panel == null:
		return
	var selected_node_ids: Array[int] = _list_current_selection()
	if selected_node_ids.has(node_id):
		selected_node_ids.erase(node_id)
	else:
		selected_node_ids.append(node_id)
	selected_node_ids = _group_mover.order_and_normalize_group(_workspace_state, selected_node_ids)
	var primary_node_id: int = node_id if selected_node_ids.has(node_id) else _first_or_none(selected_node_ids)
	_apply_selection(primary_node_id, selected_node_ids)


func _handle_box_selection_finished(node_ids: Array[int], is_additive: bool) -> void:
	if _workspace_state == null or _controls.canvas_panel == null:
		return
	var selected_node_ids: Array[int] = []
	if is_additive:
		selected_node_ids = _list_current_selection()
	selected_node_ids.append_array(node_ids)
	selected_node_ids = _group_mover.order_and_normalize_group(_workspace_state, selected_node_ids)
	_apply_selection(_first_or_none(selected_node_ids), selected_node_ids)
	if is_inside_tree() and not selected_node_ids.is_empty():
		_controls.canvas_panel.grab_focus()


func _list_current_selection() -> Array[int]:
	var selected_node_ids: Array[int] = _workspace_state.document.selected_node_ids.duplicate()
	var primary_node_id: int = _workspace_state.document.selected_node_id
	if primary_node_id != BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID and not selected_node_ids.has(primary_node_id):
		selected_node_ids.append(primary_node_id)
	return selected_node_ids


## A one-block selection is kept as the plain single selection, so only real groups show as such.
## Selects one block and scrolls to it once the canvas has laid it out; used to land on the block
## the text caret was in when the view switches to blocks.
func select_and_reveal_block(node_id: int) -> void:
	var no_group_node_ids: Array[int] = []
	_apply_selection(node_id, no_group_node_ids)
	_controls.canvas_panel.scroll_block_into_view.call_deferred(node_id)


func _apply_selection(primary_node_id: int, selected_node_ids: Array[int]) -> void:
	_workspace_state.document.selected_node_id = primary_node_id
	var group_node_ids: Array[int] = []
	if selected_node_ids.size() > 1:
		group_node_ids = selected_node_ids
	_workspace_state.document.selected_node_ids = group_node_ids
	_controls.canvas_panel.update_multi_selection_highlight(_workspace_state.document.selected_node_ids)
	_controls.canvas_panel.update_selection_highlight(primary_node_id)


static func _first_or_none(node_ids: Array[int]) -> int:
	if node_ids.is_empty():
		return BetterDotBlocksWorkspaceState.NO_SELECTED_NODE_ID
	return node_ids[0]


func _prune_missing_multi_selection() -> void:
	var selected_node_ids: Array[int] = _workspace_state.document.selected_node_ids
	if selected_node_ids.is_empty():
		return
	var remaining_ids: Array[int] = _group_mover.order_and_normalize_group(_workspace_state, selected_node_ids)
	if remaining_ids.size() < 2:
		remaining_ids.clear()
	_workspace_state.document.selected_node_ids = remaining_ids


func _resolve_drag_group(node_id: int, is_single_block_drag: bool) -> Array[int]:
	var single_group: Array[int] = [node_id]
	if _workspace_state == null:
		return single_group
	return _group_mover.resolve_drag_group(_workspace_state, node_id, is_single_block_drag)


func _handle_block_group_relocation_requested(
	node_ids: Array[int],
	target_container_node_id: int,
	insertion_index: int
) -> void:
	if _workspace_state == null:
		return
	if _group_mover.relocate_group(_workspace_state, node_ids, target_container_node_id, insertion_index):
		_commit_block_change()


func _handle_block_duplicate_requested(node_id: int) -> void:
	if _workspace_state == null:
		return
	var duplicated_node: BetterDotBlocksNode = _tree_editor.duplicate_node_by_id(
		_workspace_state,
		node_id
	)
	if duplicated_node != null:
		_commit_block_change()


func _handle_variable_typing_requested(node_id: int, typing: String) -> void:
	if _workspace_state == null:
		return
	var typing_editor: BetterDotBlocksVariableTypingEditor = BetterDotBlocksVariableTypingEditor.new()
	if typing_editor.retype_variable(_workspace_state, node_id, typing, _palette_catalog):
		_commit_block_change()


func _commit_block_change() -> void:
	refresh_document_view()
	blocks_modified.emit()


func _handle_socket_value_changed(
	node_id: int,
	socket_index: int,
	updated_text: String
) -> void:
	if _workspace_state == null:
		return
	var has_updated_socket: bool = _tree_editor.update_socket_value(
		_workspace_state,
		node_id,
		socket_index,
		updated_text
	)
	if not has_updated_socket:
		return
	if _controls.canvas_panel != null:
		var canvas_panel: BetterDotBlocksCanvasPanel = _controls.canvas_panel
		canvas_panel.refresh_line_numbers(_workspace_state.document.root_blocks)
	blocks_modified.emit()


func _handle_container_target_toggled(node_id: int) -> void:
	if _workspace_state == null:
		return
	var current_target_id: int = _workspace_state.document.selected_container_node_id
	var is_same_target: bool = current_target_id == node_id
	_workspace_state.document.selected_container_node_id = (
		BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID
		if is_same_target
		else node_id
	)
	refresh_document_view()


func _handle_target_reset_requested() -> void:
	if _workspace_state == null:
		return
	if (
		_workspace_state.document.selected_container_node_id
		== BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID
	):
		return
	_workspace_state.document.selected_container_node_id = (
		BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID
	)
	refresh_document_view()


func _handle_blocks_trashed(node_ids: Array[int]) -> void:
	if _workspace_state == null:
		return
	if _group_mover.delete_group(_workspace_state, node_ids):
		_commit_block_change()


func _handle_block_delete_requested(node_id: int) -> void:
	if _workspace_state == null:
		return
	var has_deleted_block: bool = _tree_editor.delete_node_by_id(
		_workspace_state,
		node_id
	)
	if has_deleted_block:
		_commit_block_change()


func _clear_missing_selected_container() -> void:
	if _workspace_state == null:
		return
	var selected_id: int = _workspace_state.document.selected_container_node_id
	if selected_id == BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID:
		return
	var found_container: BetterDotBlocksNode = _tree_editor.find_node_by_id(
		_workspace_state.document.root_blocks,
		selected_id
	)
	if found_container == null or not found_container.structure.has_indent_body:
		_workspace_state.document.selected_container_node_id = (
			BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID
		)
