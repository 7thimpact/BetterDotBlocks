@tool
class_name BetterDotBlocksWorkspaceView
extends HSplitContainer
## Split-pane Droplet workspace pairing the 2-column category palette with the line-numbered canvas.

signal blocks_modified()

const FALLBACK_INTERFACE_SCALE_FRACTION: float = 1.0


class TemplateInsertionSlot extends RefCounted:
	var container_node_id: int = BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID
	var insertion_index: int = BetterDotBlocksTreeEditor.APPEND_AT_END_INDEX
	var can_redirect_to_selected_container: bool = true


class WorkspaceChildControls extends RefCounted:
	var palette_column: VBoxContainer = null
	var category_header: BetterDotBlocksCategoryHeader = null
	var palette_drawer: BetterDotBlocksPaletteDrawer = null
	var canvas_panel: BetterDotBlocksCanvasPanel = null


var _controls: WorkspaceChildControls = WorkspaceChildControls.new()
var _tree_editor: BetterDotBlocksTreeEditor = BetterDotBlocksTreeEditor.new()
## Nullable until initialize_workspace binds the plugin's shared workspace state and catalog.
var _workspace_state: BetterDotBlocksWorkspaceState = null
var _palette_catalog: BetterDotBlocksPaletteCatalog = null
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
	_display_category_templates(selected_category_id)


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

	category_header.canvas_block_trashed.connect(_handle_block_delete_requested)

	var palette_drawer: BetterDotBlocksPaletteDrawer = BetterDotBlocksPaletteDrawer.new()
	palette_drawer.template_activated.connect(_handle_palette_template_activated)
	palette_drawer.canvas_block_trashed.connect(_handle_block_delete_requested)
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
	canvas_panel.block_duplicate_requested.connect(_handle_block_duplicate_requested)
	canvas_panel.block_delete_requested.connect(_handle_block_delete_requested)
	canvas_panel.zoom_step_requested.connect(_handle_zoom_step_requested)
	canvas_panel.zoom_reset_requested.connect(_handle_zoom_reset_requested)
	return canvas_panel


func _display_category_templates(category_id: String) -> void:
	if _palette_catalog == null or _controls.palette_drawer == null:
		return
	var category_templates: Array[BetterDotBlocksTemplate] = (
		_palette_catalog.list_templates_for_category(category_id)
	)
	var palette_drawer: BetterDotBlocksPaletteDrawer = _controls.palette_drawer
	palette_drawer.show_templates(category_templates)


func _handle_category_selected(category_id: String) -> void:
	if _workspace_state != null:
		_workspace_state.palette.selected_category_id = category_id
	_display_category_templates(category_id)


func _handle_palette_template_activated(template_id: String) -> void:
	var click_slot: TemplateInsertionSlot = TemplateInsertionSlot.new()
	click_slot.can_redirect_to_selected_container = true
	_insert_template_by_id(template_id, click_slot)


func _handle_canvas_template_dropped(
	template_id: String,
	target_container_node_id: int,
	insertion_index: int
) -> void:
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
	_workspace_state.document.selected_node_id = node_id
	_controls.canvas_panel.update_selection_highlight(node_id)


func _handle_block_duplicate_requested(node_id: int) -> void:
	if _workspace_state == null:
		return
	var duplicated_node: BetterDotBlocksNode = _tree_editor.duplicate_node_by_id(
		_workspace_state,
		node_id
	)
	if duplicated_node != null:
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
