extends RefCounted
## Headless checks for palette block search, the five most recent searches, and the Pinned
## category, including persistence between editor sessions. Run from run_headless_tests.gd.

const FIXTURE_STORAGE_FILE_PATH: String = "user://bdbc_palette_memory_fixture.cfg"
const SETTLE_FRAME_COUNT: int = 3
const SAMPLE_SOURCE: String = "extends CharacterBody2D\n\nfunc _ready() -> void:\n\tpass\n"
const PIN_TEMPLATE_ID: String = BetterDotBlocksPaletteCatalog.TEMPLATE_PRINT
const SECOND_PIN_TEMPLATE_ID: String = BetterDotBlocksPaletteCatalog.TEMPLATE_IF
const FOREIGN_NODE_TAGS: Array[String] = ["Node2D", "Node3D", "CharacterBody3D"]

var _scene_tree: SceneTree = null
var _assert_true: Callable
var _assert_equals: Callable


class MountedWorkspace extends RefCounted:
	var catalog: BetterDotBlocksPaletteCatalog = null
	var workspace: BetterDotBlocksWorkspaceState = null
	var view: BetterDotBlocksWorkspaceView = null


func run_checks(scene_tree: SceneTree, assert_true: Callable, assert_equals: Callable) -> void:
	_scene_tree = scene_tree
	_assert_true = assert_true
	_assert_equals = assert_equals
	_remove_fixture_file()
	_verify_recent_search_list_rules()
	_verify_pin_toggling_keeps_order()
	_verify_memory_store_round_trip()
	var catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()
	_verify_search_ranking(catalog)
	_verify_pinned_category_listing(catalog)
	await _verify_search_and_pin_in_mounted_palette()
	_remove_fixture_file()


func _verify_recent_search_list_rules() -> void:
	var workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	for query: String in ["move", "turn", "say", "key pressed", "costume", "glide", "  "]:
		workspace.record_recent_search(query)
	_assert_equals.call(
		workspace.palette.recent_searches,
		["glide", "costume", "key pressed", "say", "turn"],
		"Only the five most recent searches are kept, newest first, blanks ignored"
	)
	_assert_true.call(
		workspace.record_recent_search("  SAY "),
		"Repeating an older search moves it to the front"
	)
	_assert_equals.call(
		workspace.palette.recent_searches,
		["SAY", "glide", "costume", "key pressed", "turn"],
		"A repeated search is not duplicated, whatever its letter case"
	)
	_assert_true.call(
		not workspace.record_recent_search("SAY"),
		"Searching the newest entry again reports no change, so nothing is re-saved"
	)
	_assert_true.call(
		workspace.clear_recent_searches() and workspace.palette.recent_searches.is_empty(),
		"Clear forgets every recent search"
	)


func _verify_pin_toggling_keeps_order() -> void:
	var workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	_assert_true.call(workspace.toggle_template_pin("first"), "Pinning reports pinned")
	workspace.toggle_template_pin("second")
	workspace.toggle_template_pin("third")
	_assert_true.call(not workspace.toggle_template_pin("second"), "Pinning again unpins")
	_assert_equals.call(
		workspace.palette.pinned_template_ids,
		["first", "third"],
		"Pins keep the order they were added in"
	)
	_assert_true.call(not workspace.toggle_template_pin(""), "An empty template id is never pinned")


func _verify_memory_store_round_trip() -> void:
	var store: BetterDotBlocksPaletteMemoryStore = BetterDotBlocksPaletteMemoryStore.new(
		FIXTURE_STORAGE_FILE_PATH
	)
	var fresh_workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	_assert_true.call(
		not store.load_into_workspace(fresh_workspace),
		"Loading before anything was saved leaves the workspace untouched"
	)
	var saved_workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	saved_workspace.record_recent_search("jump")
	saved_workspace.record_recent_search("gravity")
	saved_workspace.toggle_template_pin(PIN_TEMPLATE_ID)
	_assert_true.call(store.save_from_workspace(saved_workspace), "Palette memory saves")
	var loaded_workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	store.load_into_workspace(loaded_workspace)
	_assert_equals.call(
		loaded_workspace.palette.recent_searches,
		["gravity", "jump"],
		"Recent searches survive a restart"
	)
	_assert_equals.call(
		loaded_workspace.palette.pinned_template_ids,
		[PIN_TEMPLATE_ID],
		"Pinned blocks survive a restart"
	)
	_verify_store_tolerates_bad_file(store)
	_assert_true.call(
		not BetterDotBlocksPaletteMemoryStore.new().save_from_workspace(saved_workspace),
		"A store without a path never writes, so tests cannot touch real editor files"
	)


func _verify_store_tolerates_bad_file(store: BetterDotBlocksPaletteMemoryStore) -> void:
	var damaged_file: ConfigFile = ConfigFile.new()
	damaged_file.set_value("palette", "recent_searches", 42)
	damaged_file.set_value("palette", "pinned_template_ids", ["a", "", "a", "b"])
	damaged_file.save(FIXTURE_STORAGE_FILE_PATH)
	var loaded_workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	store.load_into_workspace(loaded_workspace)
	_assert_true.call(
		loaded_workspace.palette.recent_searches.is_empty(),
		"A non-list recent-search value reads as empty instead of failing"
	)
	_assert_equals.call(
		loaded_workspace.palette.pinned_template_ids,
		["a", "b"],
		"Blank and duplicate pin entries are dropped on load"
	)


func _verify_search_ranking(catalog: BetterDotBlocksPaletteCatalog) -> void:
	var workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	workspace.palette.selected_node_filter = "CharacterBody2D"
	var key_results: Array[BetterDotBlocksTemplate] = catalog.search_templates("key pressed", workspace)
	_assert_true.call(not key_results.is_empty(), "Searching \"key pressed\" finds blocks")
	if key_results.is_empty():
		return
	var best_label: String = " ".join(key_results[0].resolve_palette_segments())
	_assert_true.call(
		best_label.begins_with("CB2D key") and best_label.contains("pressed?"),
		"The CharacterBody2D \"key () pressed?\" block ranks first (got \"%s\")" % best_label
	)
	_assert_true.call(
		not _has_template_from_node_tags(catalog, key_results, FOREIGN_NODE_TAGS),
		"Search only returns blocks from categories the node filter shows"
	)
	_assert_true.call(
		_are_categories_contiguous(key_results),
		"Search results come grouped by category so each group gets one heading"
	)
	var print_results: Array[BetterDotBlocksTemplate] = catalog.search_templates("PRINT", workspace)
	_assert_equals.call(
		print_results[0].identity.template_id if not print_results.is_empty() else "",
		BetterDotBlocksPaletteCatalog.TEMPLATE_PRINT,
		"Search ignores letter case and ranks the core print block first"
	)
	var code_results: Array[BetterDotBlocksTemplate] = catalog.search_templates("is_key_pressed", workspace)
	_assert_true.call(
		not code_results.is_empty(),
		"Search also matches the generated GDScript, so typing the API name works"
	)
	_assert_true.call(
		catalog.search_templates("   ", workspace).is_empty()
		and catalog.search_templates("zzqqxx", workspace).is_empty(),
		"Blank or unmatched queries return no results"
	)
	_assert_true.call(
		catalog.search_templates("e", workspace).size()
		<= BetterDotBlocksPaletteCatalog.MAXIMUM_SEARCH_RESULT_COUNT,
		"Very broad searches are capped so the drawer stays responsive"
	)


func _verify_pinned_category_listing(catalog: BetterDotBlocksPaletteCatalog) -> void:
	var workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	workspace.toggle_template_pin(SECOND_PIN_TEMPLATE_ID)
	workspace.toggle_template_pin("removed_preset::gone")
	workspace.toggle_template_pin(PIN_TEMPLATE_ID)
	var pinned_templates: Array[BetterDotBlocksTemplate] = catalog.list_templates_for_workspace_category(
		workspace,
		BetterDotBlocksPaletteCatalog.CATEGORY_PINNED
	)
	_assert_equals.call(
		_collect_template_ids(pinned_templates),
		[SECOND_PIN_TEMPLATE_ID, PIN_TEMPLATE_ID],
		"Pinned category lists pins in order and skips blocks that no longer exist"
	)
	_assert_true.call(
		workspace.palette.pinned_template_ids.has("removed_preset::gone"),
		"A pin for a missing block is kept, so it returns if the preset comes back"
	)


func _verify_search_and_pin_in_mounted_palette() -> void:
	var mounted: MountedWorkspace = await _mount_workspace()
	var search_bar: BetterDotBlocksPaletteSearchBar = _find_search_bar(mounted.view)
	var drawer: BetterDotBlocksPaletteDrawer = mounted.view.get_palette_drawer()
	_assert_true.call(search_bar != null, "The palette shows a search bar above the blocks")
	if search_bar == null:
		mounted.view.free()
		return
	await _verify_typing_and_enter(mounted, search_bar, drawer)
	_verify_recent_chips(mounted, search_bar, drawer)
	_verify_pinning_from_drawer(mounted, drawer)
	_verify_search_shortcut(mounted, search_bar)
	mounted.view.free()


func _verify_typing_and_enter(
	mounted: MountedWorkspace,
	search_bar: BetterDotBlocksPaletteSearchBar,
	drawer: BetterDotBlocksPaletteDrawer
) -> void:
	search_bar.set_query_text("key pressed")
	await _settle_frames()
	var expected_results: Array[BetterDotBlocksTemplate] = mounted.catalog.search_templates(
		"key pressed",
		mounted.workspace
	)
	_assert_equals.call(
		_collect_template_ids(drawer.list_displayed_templates()),
		_collect_template_ids(expected_results),
		"Typing a query shows the search results in the drawer"
	)
	_assert_true.call(
		mounted.workspace.palette.recent_searches.is_empty(),
		"Typing alone does not add to recent searches"
	)
	var block_count_before: int = _count_blocks(mounted.workspace.document.root_blocks)
	search_bar.get_search_field().text_submitted.emit("key pressed")
	_assert_equals.call(
		_count_blocks(mounted.workspace.document.root_blocks),
		block_count_before + 1,
		"Enter inserts exactly one block, the best match"
	)
	_assert_equals.call(
		mounted.workspace.palette.recent_searches,
		["key pressed"],
		"A search whose result was used becomes a recent search"
	)
	_assert_true.call(
		FileAccess.file_exists(FIXTURE_STORAGE_FILE_PATH),
		"Using a search saves palette memory to disk"
	)


func _verify_recent_chips(
	mounted: MountedWorkspace,
	search_bar: BetterDotBlocksPaletteSearchBar,
	drawer: BetterDotBlocksPaletteDrawer
) -> void:
	search_bar.set_query_text("")
	var selected_templates: Array[BetterDotBlocksTemplate] = (
		mounted.catalog.list_templates_for_workspace_category(
			mounted.workspace,
			mounted.workspace.palette.selected_category_id
		)
	)
	_assert_equals.call(
		_collect_template_ids(drawer.list_displayed_templates()),
		_collect_template_ids(selected_templates),
		"Clearing the query shows the selected category again"
	)
	var chip_buttons: Array[Button] = search_bar.list_recent_chip_buttons()
	_assert_true.call(
		chip_buttons.size() == 1 and chip_buttons[0].get_parent().visible,
		"Recent searches show as chips while the field is empty"
	)
	if chip_buttons.is_empty():
		return
	chip_buttons[0].pressed.emit()
	_assert_equals.call(
		search_bar.get_query_text(),
		"key pressed",
		"Clicking a recent-search chip runs that search again"
	)
	mounted.view.get_category_header().category_selected.emit(
		BetterDotBlocksPaletteCatalog.CATEGORY_LOGIC
	)
	_assert_true.call(
		search_bar.get_query_text().is_empty(),
		"Choosing a category clears the search"
	)


func _verify_pinning_from_drawer(
	mounted: MountedWorkspace,
	drawer: BetterDotBlocksPaletteDrawer
) -> void:
	var pin_menu: PopupMenu = drawer.open_template_context_menu(PIN_TEMPLATE_ID)
	_assert_equals.call(
		pin_menu.get_item_text(0),
		BetterDotBlocksPaletteDrawer.CONTEXT_LABEL_PIN,
		"Right-clicking an unpinned palette block offers Pin"
	)
	drawer.choose_context_action(BetterDotBlocksPaletteDrawer.CONTEXT_ACTION_TOGGLE_PIN_ID)
	mounted.view.get_category_header().category_selected.emit(
		BetterDotBlocksPaletteCatalog.CATEGORY_PINNED
	)
	_assert_equals.call(
		_collect_template_ids(drawer.list_displayed_templates()),
		[PIN_TEMPLATE_ID],
		"A pinned block appears in the Pinned category"
	)
	var unpin_menu: PopupMenu = drawer.open_template_context_menu(PIN_TEMPLATE_ID)
	_assert_equals.call(
		unpin_menu.get_item_text(0),
		BetterDotBlocksPaletteDrawer.CONTEXT_LABEL_UNPIN,
		"Right-clicking a pinned block offers Unpin"
	)
	var reloaded_workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	BetterDotBlocksPaletteMemoryStore.new(FIXTURE_STORAGE_FILE_PATH).load_into_workspace(
		reloaded_workspace
	)
	_assert_equals.call(
		reloaded_workspace.palette.pinned_template_ids,
		[PIN_TEMPLATE_ID],
		"Pinning from the palette is saved straight away"
	)
	drawer.choose_context_action(BetterDotBlocksPaletteDrawer.CONTEXT_ACTION_TOGGLE_PIN_ID)
	_assert_true.call(
		drawer.list_displayed_templates().is_empty(),
		"Unpinning while viewing Pinned removes the block from the drawer at once"
	)


func _verify_search_shortcut(
	mounted: MountedWorkspace,
	search_bar: BetterDotBlocksPaletteSearchBar
) -> void:
	var shortcut_event: InputEventKey = InputEventKey.new()
	shortcut_event.keycode = KEY_F
	shortcut_event.pressed = true
	shortcut_event.command_or_control_autoremap = true
	_assert_true.call(
		BetterDotBlocksWorkspaceView._is_search_shortcut(shortcut_event),
		"Ctrl+F (Cmd+F on macOS) is recognised as the block search shortcut"
	)
	mounted.view.focus_palette_search()
	_assert_true.call(
		search_bar.get_search_field().has_focus(),
		"The search shortcut puts the cursor in the block search field"
	)


func _mount_workspace() -> MountedWorkspace:
	var mounted: MountedWorkspace = MountedWorkspace.new()
	mounted.catalog = BetterDotBlocksPaletteCatalog.new()
	mounted.workspace = BetterDotBlocksWorkspaceState.new()
	mounted.catalog.populate_workspace_palette(mounted.workspace)
	var adapter: BetterDotBlocksGdscriptAdapter = BetterDotBlocksGdscriptAdapter.new()
	var parsed_blocks: Array[BetterDotBlocksNode] = adapter.parse_source_into_blocks(
		SAMPLE_SOURCE,
		mounted.catalog
	)
	mounted.workspace.reset_document_blocks(parsed_blocks, adapter.get_last_highest_node_id())
	mounted.view = BetterDotBlocksWorkspaceView.new()
	mounted.view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mounted.view.set_palette_memory_store(
		BetterDotBlocksPaletteMemoryStore.new(FIXTURE_STORAGE_FILE_PATH)
	)
	_scene_tree.root.add_child(mounted.view)
	mounted.view.initialize_workspace(mounted.workspace, mounted.catalog)
	await _settle_frames()
	return mounted


func _find_search_bar(root_node: Node) -> BetterDotBlocksPaletteSearchBar:
	var matches: Array[Node] = root_node.find_children("*", "BetterDotBlocksPaletteSearchBar", true, false)
	if matches.is_empty():
		return null
	return matches[0] as BetterDotBlocksPaletteSearchBar


func _has_template_from_node_tags(
	catalog: BetterDotBlocksPaletteCatalog,
	templates: Array[BetterDotBlocksTemplate],
	node_tags: Array[String]
) -> bool:
	for template: BetterDotBlocksTemplate in templates:
		var category: BetterDotBlocksPaletteCategory = catalog.categories_by_id[template.identity.category_id]
		if node_tags.has(category.node_filter_tag):
			return true
	return false


static func _are_categories_contiguous(templates: Array[BetterDotBlocksTemplate]) -> bool:
	var finished_category_ids: Dictionary = {}
	var previous_category_id: String = ""
	for template: BetterDotBlocksTemplate in templates:
		var category_id: String = template.identity.category_id
		if category_id != previous_category_id and finished_category_ids.has(category_id):
			return false
		finished_category_ids[previous_category_id] = true
		previous_category_id = category_id
	return true


static func _collect_template_ids(templates: Array[BetterDotBlocksTemplate]) -> Array[String]:
	var template_ids: Array[String] = []
	for template: BetterDotBlocksTemplate in templates:
		template_ids.append(template.identity.template_id)
	return template_ids


static func _count_blocks(blocks: Array[BetterDotBlocksNode]) -> int:
	var block_count: int = blocks.size()
	for block_node: BetterDotBlocksNode in blocks:
		block_count += _count_blocks(block_node.structure.child_blocks)
	return block_count


func _settle_frames() -> void:
	for _frame_index: int in range(SETTLE_FRAME_COUNT):
		await _scene_tree.process_frame


func _remove_fixture_file() -> void:
	if FileAccess.file_exists(FIXTURE_STORAGE_FILE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(FIXTURE_STORAGE_FILE_PATH))
