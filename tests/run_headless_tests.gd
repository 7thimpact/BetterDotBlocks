extends SceneTree
## Headless Godot 4 verification suite for BetterDotBlocks state, catalog, parser, serializer, and UI.

var _passed_assertion_count: int = 0
var _failed_assertion_count: int = 0


func _init() -> void:
	print("=== BetterDotBlocks Headless Verification Suite ===")
	_verify_palette_catalog()
	_verify_parser_and_serializer_round_trip()
	_verify_lossless_raw_fallback()
	_verify_tree_editor_mutations()
	_verify_polygon_geometry()
	_verify_workspace_ui_components()
	await _verify_mode_transitions()

	print(
		"=== Summary: ",
		_passed_assertion_count,
		" passed, ",
		_failed_assertion_count,
		" failed ==="
	)
	var exit_code: int = 0 if _failed_assertion_count == 0 else 1
	quit(exit_code)


func _verify_palette_catalog() -> void:
	var catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()
	var workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	catalog.populate_workspace_palette(workspace)

	var registered_categories: Array[BetterDotBlocksPaletteCategory] = workspace.palette.categories
	var core_category_count: int = 0
	for category: BetterDotBlocksPaletteCategory in registered_categories:
		if category.node_filter_tag == BetterDotBlocksPaletteCategory.FILTER_TAG_CORE:
			core_category_count += 1
	_assert_equals(core_category_count, 6, "Six Droplet core categories registered")
	_assert_equals(registered_categories.size() > 6, true, "YAML preset categories loaded")
	workspace.document.detected_extends_class = "Node2D"
	var visible_categories: Array[BetterDotBlocksPaletteCategory] = (
		catalog.list_visible_categories_for_workspace(workspace)
	)
	_assert_equals(visible_categories.size(), 6 + 9, "Node2D filter shows core plus nine presets")
	_assert_equals(workspace.palette.selected_category_id, "output", "Default selected category is output")

	var output_templates: Array[BetterDotBlocksTemplate] = catalog.list_templates_for_category("output")
	_assert_true(output_templates.size() >= 3, "Output category contains print/warning/error blocks")


func _verify_parser_and_serializer_round_trip() -> void:
	var catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()
	var adapter: BetterDotBlocksGdscriptAdapter = BetterDotBlocksGdscriptAdapter.new()
	var sample_source: String = "\n".join([
		"extends CharacterBody2D",
		"",
		"@export var max_health = 100",
		"var move_speed_pixels: float = 220.0",
		"const GRAVITY_PIXELS = 980.0",
		"",
		"func _ready() -> void:",
		"\tprint(\"player ready\")",
		"",
		"func _physics_process(delta_seconds: float) -> void:",
		"\tif is_on_floor():",
		"\t\tvelocity.x = move_speed_pixels",
		"\telse:",
		"\t\tvelocity.y = velocity.y + GRAVITY_PIXELS * delta_seconds",
		"\tmove_and_slide()",
	])

	var parsed_blocks: Array[BetterDotBlocksNode] = adapter.parse_source_into_blocks(sample_source, catalog)
	_assert_true(parsed_blocks.size() >= 5, "Sample GDScript parsed into top-level block nodes")

	var serialized_source: String = adapter.serialize_blocks_into_source(parsed_blocks)
	_assert_equals(serialized_source, sample_source, "Standard GDScript round-trips byte-for-byte")


func _verify_lossless_raw_fallback() -> void:
	var catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()
	var adapter: BetterDotBlocksGdscriptAdapter = BetterDotBlocksGdscriptAdapter.new()
	var advanced_source: String = "\n".join([
		"@tool",
		"extends Node",
		"",
		"var tuning_table: Dictionary = {",
		"\t\"jump_pixels\": 320,",
		"\t\"dash_pixels\": 500,",
		"}",
		"",
		"func evaluate_state(state_name: String) -> void:",
		"\tmatch state_name:",
		"\t\t\"idle\":",
		"\t\t\tprint(\"standing\")",
	])

	var parsed_blocks: Array[BetterDotBlocksNode] = adapter.parse_source_into_blocks(advanced_source, catalog)
	var serialized_source: String = adapter.serialize_blocks_into_source(parsed_blocks)
	_assert_equals(serialized_source, advanced_source, "Advanced and multiline GDScript round-trips losslessly")


func _verify_tree_editor_mutations() -> void:
	var catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()
	var workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	var tree_editor: BetterDotBlocksTreeEditor = BetterDotBlocksTreeEditor.new()
	var adapter: BetterDotBlocksGdscriptAdapter = BetterDotBlocksGdscriptAdapter.new()

	var ready_template: BetterDotBlocksTemplate = catalog.find_template_by_id(
		BetterDotBlocksPaletteCatalog.TEMPLATE_FUNC_READY
	)
	var print_template: BetterDotBlocksTemplate = catalog.find_template_by_id(
		BetterDotBlocksPaletteCatalog.TEMPLATE_PRINT
	)
	var ready_node: BetterDotBlocksNode = tree_editor.insert_template_into_workspace(workspace, ready_template)
	var empty_ready_code: String = adapter.serialize_blocks_into_source(workspace.document.root_blocks)
	_assert_equals(empty_ready_code, "func _ready() -> void:\n\tpass", "Empty compound block emits valid pass body")

	var print_node: BetterDotBlocksNode = tree_editor.insert_template_into_workspace(
		workspace,
		print_template,
		ready_node.identity.node_id
	)
	tree_editor.update_socket_value(workspace, print_node.identity.node_id, 0, "\"hello godot\"")
	var populated_code: String = adapter.serialize_blocks_into_source(workspace.document.root_blocks)
	_assert_equals(
		populated_code,
		"func _ready() -> void:\n\tprint(\"hello godot\")",
		"Nested insertion and socket editing produce expected GDScript"
	)


func _verify_polygon_geometry() -> void:
	var statement_points: PackedVector2Array = BetterDotBlocksPolygonGeometry.build_statement_polygon(180.0, 34.0)
	var value_points: PackedVector2Array = BetterDotBlocksPolygonGeometry.build_value_polygon(140.0, 28.0)
	var compound_points: PackedVector2Array = BetterDotBlocksPolygonGeometry.build_compound_polygon(
		220.0,
		34.0,
		48.0,
		140.0
	)
	_assert_true(
		not Geometry2D.triangulate_polygon(statement_points).is_empty(),
		"Statement block polygon triangulates cleanly"
	)
	_assert_true(
		not Geometry2D.triangulate_polygon(value_points).is_empty(),
		"Value block polygon triangulates cleanly"
	)
	_assert_true(
		not Geometry2D.triangulate_polygon(compound_points).is_empty(),
		"Compound C-block polygon triangulates cleanly"
	)


func _verify_workspace_ui_components() -> void:
	var catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()
	var workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	catalog.populate_workspace_palette(workspace)

	var adapter: BetterDotBlocksGdscriptAdapter = BetterDotBlocksGdscriptAdapter.new()
	var initial_blocks: Array[BetterDotBlocksNode] = adapter.parse_source_into_blocks(
		"extends Node2D\n\nfunc _ready() -> void:\n\tprint(\"hello\")",
		catalog
	)
	workspace.reset_document_blocks(initial_blocks, adapter.get_last_highest_node_id())

	var workspace_view: BetterDotBlocksWorkspaceView = BetterDotBlocksWorkspaceView.new()
	root.add_child(workspace_view)
	workspace_view.initialize_workspace(workspace, catalog)
	workspace_view.refresh_document_view()
	_assert_true(workspace_view.get_child_count() >= 2, "Workspace split view builds palette and canvas panels")
	workspace_view.free()


func _verify_mode_transitions() -> void:
	var transition_checks: RefCounted = preload("res://tests/transition_checks.gd").new(self)
	await transition_checks.run_all_checks()
	_passed_assertion_count += transition_checks.passed_assertion_count
	_failed_assertion_count += transition_checks.failed_assertion_count


func _assert_true(condition: bool, description: String) -> void:
	if condition:
		_passed_assertion_count += 1
		print("  [PASS] ", description)
		return
	_failed_assertion_count += 1
	printerr("  [FAIL] ", description)


func _assert_equals(actual_value: Variant, expected_value: Variant, description: String) -> void:
	if actual_value == expected_value:
		_passed_assertion_count += 1
		print("  [PASS] ", description)
		return
	_failed_assertion_count += 1
	printerr("  [FAIL] ", description, " | expected=", expected_value, " actual=", actual_value)
