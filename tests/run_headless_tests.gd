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
	_verify_zoom_input_interpreter()
	_verify_preset_blocks_compile()
	_verify_core_blocks_compile()
	_verify_preset_runtime_helpers()
	_verify_multi_file_preset_loading()
	_verify_variable_declaration_presets()
	_run_frame_dependent_checks.call_deferred()


func _run_frame_dependent_checks() -> void:
	await _verify_blank_lines_are_numbered()
	await _verify_canvas_zoom_event_routing()
	await preload("res://tests/sizing_theme_checks.gd").new().run(self, _assert_true, _assert_equals)
	await preload("res://tests/drag_drop_checks.gd").new().run_checks(self, _assert_true, _assert_equals)
	await preload("res://tests/expression_block_checks.gd").new().run_checks(self, _assert_true, _assert_equals)
	await preload("res://tests/palette_search_pin_checks.gd").new().run_checks(self, _assert_true, _assert_equals)
	await preload("res://tests/game_runtime_checks.gd").new().run_checks(self, _assert_true, _assert_equals)
	await preload("res://tests/issue_dot_checks.gd").new().run_checks(self, _assert_true, _assert_equals)
	preload("res://tests/variable_typing_checks.gd").new().run_checks(_assert_true, _assert_equals)
	await preload("res://tests/multi_select_checks.gd").new().run_checks(self, _assert_true, _assert_equals)
	preload("res://tests/trailing_comment_checks.gd").new().run_checks(_assert_true, _assert_equals)
	await preload("res://tests/yaml_v2_broadcast_checks.gd").new().run_checks(self, _assert_true, _assert_equals)
	preload("res://tests/preset_recognition_checks.gd").new().run_checks(_assert_true, _assert_equals)
	preload("res://tests/dropdown_option_checks.gd").new().run_checks(_assert_true, _assert_equals)
	preload("res://tests/script_structure_checks.gd").new().run_checks(_assert_true, _assert_equals)
	preload("res://tests/block_clipboard_checks.gd").new().run_checks(_assert_true, _assert_equals)
	preload("res://tests/source_fidelity_checks.gd").new().run_checks(_assert_true, _assert_equals)
	preload("res://tests/block_placement_checks.gd").new().run_checks(_assert_true, _assert_equals)
	preload("res://tests/block_keyboard_navigation_checks.gd").new().run_checks(_assert_true, _assert_equals)
	await _verify_mode_transitions()
	await _verify_error_display()
	_print_summary_and_quit()


func _print_summary_and_quit() -> void:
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
	_assert_equals(core_category_count, 7, "Six Droplet core categories plus Classes & signals registered")
	_assert_equals(registered_categories.size() > 6, true, "YAML preset categories loaded")
	workspace.document.detected_extends_class = "Node2D"
	var visible_categories: Array[BetterDotBlocksPaletteCategory] = (
		catalog.list_visible_categories_for_workspace(workspace)
	)
	_assert_equals(
		visible_categories.size(),
		1 + 7 + 9,
		"Node2D filter shows Pinned, core and nine presets"
	)
	_assert_equals(
		visible_categories[0].category_id,
		BetterDotBlocksPaletteCatalog.CATEGORY_PINNED,
		"Pinned category is listed first"
	)
	_assert_equals(workspace.palette.selected_category_id, "output", "Default selected category is output")

	var output_templates: Array[BetterDotBlocksTemplate] = catalog.list_templates_for_category("output")
	_assert_true(output_templates.size() >= 3, "Output category contains print/warning/error blocks")

	var body_lists_category: BetterDotBlocksPaletteCategory = BetterDotBlocksPaletteCategory.new(
		"lists_characterbody2d",
		"Lists CharacterBody2D",
		Color.WHITE,
		"CharacterBody2D"
	)
	_assert_true(
		body_lists_category.resolve_short_title() == "Lists"
		and body_lists_category.resolve_abbreviated_title() == "Lists CB2D",
		"Preset category titles drop or abbreviate the node-type suffix so they fit the palette grid"
	)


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


func _verify_zoom_input_interpreter() -> void:
	var interpreter: BetterDotBlocksZoomInputInterpreter = BetterDotBlocksZoomInputInterpreter.new()
	var control_wheel_up: InputEventMouseButton = _create_wheel_event(MOUSE_BUTTON_WHEEL_UP)
	control_wheel_up.ctrl_pressed = true
	_assert_equals(
		interpreter.interpret_input_event(control_wheel_up).step_count,
		1,
		"Ctrl + wheel up zooms in one step"
	)
	var command_wheel_down: InputEventMouseButton = _create_wheel_event(MOUSE_BUTTON_WHEEL_DOWN)
	command_wheel_down.meta_pressed = true
	_assert_equals(
		interpreter.interpret_input_event(command_wheel_down).step_count,
		-1,
		"Cmd (meta) + wheel down zooms out one step for macOS"
	)
	_assert_true(
		not interpreter.interpret_input_event(_create_wheel_event(MOUSE_BUTTON_WHEEL_UP)).is_zoom_request(),
		"Plain wheel without modifier still scrolls instead of zooming"
	)

	var pinch_event: InputEventMagnifyGesture = InputEventMagnifyGesture.new()
	pinch_event.factor = 1.25
	_assert_equals(
		interpreter.interpret_input_event(pinch_event).step_count,
		2,
		"Trackpad pinch-out zooms in by accumulated steps"
	)

	var control_pan: InputEventPanGesture = InputEventPanGesture.new()
	control_pan.ctrl_pressed = true
	control_pan.delta = Vector2(0.0, 1.0)
	var first_pan_request: BetterDotBlocksZoomInputInterpreter.ZoomRequest = (
		interpreter.interpret_input_event(control_pan)
	)
	var second_pan_request: BetterDotBlocksZoomInputInterpreter.ZoomRequest = (
		interpreter.interpret_input_event(control_pan)
	)
	_assert_true(
		first_pan_request.is_zoom_request() and first_pan_request.step_count == 0
		and second_pan_request.step_count == -1,
		"Ctrl + trackpad scroll accumulates fractional deltas into whole zoom steps"
	)

	var reset_key: InputEventKey = InputEventKey.new()
	reset_key.pressed = true
	reset_key.ctrl_pressed = true
	reset_key.keycode = KEY_0
	_assert_equals(
		interpreter.interpret_input_event(reset_key).kind,
		BetterDotBlocksZoomInputInterpreter.RequestKind.RESET,
		"Ctrl + 0 requests a zoom reset"
	)


func _verify_canvas_zoom_event_routing() -> void:
	var catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()
	var workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	catalog.populate_workspace_palette(workspace)
	var adapter: BetterDotBlocksGdscriptAdapter = BetterDotBlocksGdscriptAdapter.new()
	var long_source_lines: PackedStringArray = ["extends Node2D", "", "func _ready() -> void:"]
	for line_index in range(80):
		long_source_lines.append("\tprint(\"line " + str(line_index) + "\")")
	var initial_blocks: Array[BetterDotBlocksNode] = adapter.parse_source_into_blocks(
		"\n".join(long_source_lines),
		catalog
	)
	workspace.reset_document_blocks(initial_blocks, adapter.get_last_highest_node_id())

	root.size = Vector2i(1280, 720)
	var workspace_view: BetterDotBlocksWorkspaceView = BetterDotBlocksWorkspaceView.new()
	workspace_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(workspace_view)
	workspace_view.initialize_workspace(workspace, catalog)
	await process_frame
	await process_frame

	var canvas_panel: BetterDotBlocksCanvasPanel = workspace_view.get_canvas_panel()
	var scroll_area: ScrollContainer = _find_first_scroll_container(canvas_panel)
	# Start mid-document so the scroll area could consume the wheel in either direction.
	scroll_area.scroll_vertical = 200
	var canvas_center_pixels: Vector2 = canvas_panel.get_global_rect().get_center()

	var control_wheel_down: InputEventMouseButton = _create_wheel_event(MOUSE_BUTTON_WHEEL_DOWN)
	control_wheel_down.ctrl_pressed = true
	control_wheel_down.position = canvas_center_pixels
	control_wheel_down.global_position = canvas_center_pixels
	root.push_input(control_wheel_down)
	_assert_true(
		is_equal_approx(workspace.mode.zoom_fraction, 0.9) and scroll_area.scroll_vertical == 200,
		"Ctrl + wheel over a scrolled canvas zooms instead of scrolling (issue #12)"
	)

	var meta_wheel_up: InputEventMouseButton = _create_wheel_event(MOUSE_BUTTON_WHEEL_UP)
	meta_wheel_up.meta_pressed = true
	meta_wheel_up.position = canvas_center_pixels
	meta_wheel_up.global_position = canvas_center_pixels
	root.push_input(meta_wheel_up)
	root.push_input(meta_wheel_up)
	_assert_true(
		is_equal_approx(workspace.mode.zoom_fraction, 1.1) and scroll_area.scroll_vertical == 200,
		"Cmd + wheel over the canvas zooms on macOS (issue #12)"
	)

	var plain_wheel_down: InputEventMouseButton = _create_wheel_event(MOUSE_BUTTON_WHEEL_DOWN)
	plain_wheel_down.position = canvas_center_pixels
	plain_wheel_down.global_position = canvas_center_pixels
	root.push_input(plain_wheel_down)
	_assert_true(
		is_equal_approx(workspace.mode.zoom_fraction, 1.1) and scroll_area.scroll_vertical > 200,
		"Plain wheel over the canvas still scrolls without zooming"
	)
	workspace_view.free()


func _find_first_scroll_container(search_root: Node) -> ScrollContainer:
	for child_node: Node in search_root.get_children():
		if child_node is ScrollContainer:
			return child_node as ScrollContainer
		var nested_match: ScrollContainer = _find_first_scroll_container(child_node)
		if nested_match != null:
			return nested_match
	return null


func _verify_preset_blocks_compile() -> void:
	var catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()
	var checked_template_count: int = 0
	var failing_labels: Array[String] = []
	for category: BetterDotBlocksPaletteCategory in catalog.categories:
		if category.node_filter_tag == BetterDotBlocksPaletteCategory.FILTER_TAG_CORE:
			continue
		var base_class_name: String = category.node_filter_tag
		if not ClassDB.class_exists(base_class_name):
			base_class_name = "Node2D"
		for template: BetterDotBlocksTemplate in catalog.list_templates_for_category(category.category_id):
			checked_template_count += 1
			var probe_script: GDScript = GDScript.new()
			probe_script.source_code = _build_preset_probe_source(base_class_name, template)
			if probe_script.reload() != OK:
				failing_labels.append("".join(template.resolve_palette_segments()))
	_assert_true(
		checked_template_count > 600 and failing_labels.is_empty(),
		"All " + str(checked_template_count) + " preset blocks compile with default inputs (issue #9)"
		+ ("" if failing_labels.is_empty() else " | failing: " + ", ".join(failing_labels))
	)


## Dropping a core block must not turn the script red: its default inputs have to compile as-is.
func _verify_core_blocks_compile() -> void:
	var catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()
	var failing_labels: Array[String] = []
	var checked_template_count: int = 0
	for category: BetterDotBlocksPaletteCategory in catalog.categories:
		if category.node_filter_tag != BetterDotBlocksPaletteCategory.FILTER_TAG_CORE:
			continue
		for template: BetterDotBlocksTemplate in catalog.list_templates_for_category(category.category_id):
			if template.identity.template_id == BetterDotBlocksPaletteCatalog.TEMPLATE_EXTENDS:
				continue
			checked_template_count += 1
			var probe_script: GDScript = GDScript.new()
			probe_script.source_code = _build_core_probe_source(template)
			if category.category_id == BetterDotBlocksPaletteCatalog.CATEGORY_CLASSES or CLASS_PROBE_SOURCES_BY_TEMPLATE_ID.has(template.identity.template_id):
				probe_script.source_code = _build_class_probe_source(template)
			if probe_script.reload() != OK:
				failing_labels.append("".join(template.resolve_palette_segments()))
	_assert_true(
		checked_template_count > 30 and failing_labels.is_empty(),
		"All " + str(checked_template_count) + " core palette blocks compile with their default inputs"
		+ ("" if failing_labels.is_empty() else " | failing: " + ", ".join(failing_labels))
	)


func _build_core_probe_source(template: BetterDotBlocksTemplate) -> String:
	var expanded_code: String = _expand_default_code(template)
	# The assignment block's default target is the variable the "var score = 0" block declares.
	var probe_header: String = "extends Node2D\nvar score = 0\n"
	var top_level_template_ids: Array[String] = [
		BetterDotBlocksPaletteCatalog.TEMPLATE_CLASS_NAME,
		BetterDotBlocksPaletteCatalog.TEMPLATE_EXPORT_VAR,
	]
	if top_level_template_ids.has(template.identity.template_id):
		return probe_header + expanded_code + "\n"
	if expanded_code.begins_with("func "):
		return probe_header + expanded_code + "\n\tpass\n"
	var probe_body: String = "func _probe_body():\n\tfor _probe_index in range(1):\n"
	if template.identity.shape_kind == BetterDotBlocksTemplate.ShapeKind.VALUE_EXPRESSION:
		return probe_header + probe_body + "\t\tvar _probe_value = " + expanded_code + "\n"
	# elif and else are only valid right after an if, so the probe gives them one.
	if expanded_code.begins_with("elif") or expanded_code.begins_with("else"):
		probe_body += "\t\tif true:\n\t\t\tpass\n"
	probe_body += "\t\t" + expanded_code + "\n"
	if expanded_code.strip_edges().ends_with(":"):
		probe_body += "\t\t\tpass\n"
	return probe_header + probe_body


## Class-structure blocks only compile where they belong: at class level, inside a match, or
## inside a property. Each probe places the block in that context ({code} is the block).
const CLASS_PROBE_SOURCES_BY_TEMPLATE_ID: Dictionary = {
	BetterDotBlocksPaletteCatalog.TEMPLATE_ANNOTATION: "{code}\nextends Node2D\n",
	BetterDotBlocksPaletteCatalog.TEMPLATE_MATCH: "extends Node2D\nvar state = 0\nfunc _probe():\n\t{code}\n\t\t_:\n\t\t\tpass\n",
	BetterDotBlocksPaletteCatalog.TEMPLATE_MATCH_BRANCH: "extends Node2D\nenum State { IDLE }\nfunc _probe():\n\tmatch 0:\n\t\t{code}\n\t\t\tpass\n",
	BetterDotBlocksPaletteCatalog.TEMPLATE_PROPERTY: "extends Node2D\n{code}\n\tget:\n\t\treturn 0\n",
	BetterDotBlocksPaletteCatalog.TEMPLATE_ANNOTATED_PROPERTY: "extends Node2D\n{code}\n\tget:\n\t\treturn 0\n",
	BetterDotBlocksPaletteCatalog.TEMPLATE_PROPERTY_INLINE_ACCESSORS: "extends Node2D\n{code}\nfunc set_health(value: int) -> void:\n\thealth = value\n",
	BetterDotBlocksPaletteCatalog.TEMPLATE_ANNOTATED_PROPERTY_INLINE_ACCESSORS: "extends Node2D\n{code}\nfunc set_health(value: int) -> void:\n\thealth = value\n",
	BetterDotBlocksPaletteCatalog.TEMPLATE_PROPERTY_SETTER: "extends Node2D\nvar health: int = 0:\n\t{code}\n\t\tpass\n",
	BetterDotBlocksPaletteCatalog.TEMPLATE_PROPERTY_GETTER: "extends Node2D\nvar health: int = 0:\n\t{code}\n\t\treturn 0\n",
}


func _build_class_probe_source(template: BetterDotBlocksTemplate) -> String:
	var expanded_code: String = _expand_default_code(template)
	var default_probe: String = "extends Node2D\n{code}\n" + ("\tpass\n" if template.structure.has_indent_body else "")
	return str(CLASS_PROBE_SOURCES_BY_TEMPLATE_ID.get(template.identity.template_id, default_probe)).replace("{code}", expanded_code)


static func _expand_default_code(template: BetterDotBlocksTemplate) -> String:
	var expanded_code: String = template.format.code_pattern
	var default_values: Array[String] = template.format.default_socket_values
	for socket_index in range(default_values.size()):
		expanded_code = expanded_code.replace("{" + str(socket_index) + "}", default_values[socket_index])
	return expanded_code


func _build_preset_probe_source(base_class_name: String, template: BetterDotBlocksTemplate) -> String:
	var expanded_code: String = template.format.code_pattern
	var default_values: Array[String] = template.format.default_socket_values
	for socket_index in range(default_values.size()):
		expanded_code = expanded_code.replace("{" + str(socket_index) + "}", default_values[socket_index])
	# Scratch-style lists and messages are user-created; declare the default names the presets use.
	var probe_header: String = "extends " + base_class_name + "\nvar my_variable = 0\nvar my_list: Array = []\n"
	if expanded_code.begins_with("func "):
		return probe_header + expanded_code + "\n\tpass\n"
	# Wrap in a loop so loop-only blocks such as break and continue are checked in valid context, and
	# take `content` like a broadcast receiver, so the 'received content' block is checked where it is used.
	var probe_body: String = "func _probe_body(content: Variant = null) -> void:\n\tfor _probe_index in range(1):\n"
	if template.identity.shape_kind == BetterDotBlocksTemplate.ShapeKind.VALUE_EXPRESSION:
		return probe_header + probe_body + "\t\tvar _probe_value = " + expanded_code + "\n"
	for code_line: String in expanded_code.split("\n"):
		probe_body += "\t\t" + code_line + "\n"
	if expanded_code.strip_edges().ends_with(":"):
		probe_body += "\t\t\tpass\n"
	return probe_header + probe_body


func _verify_multi_file_preset_loading() -> void:
	var fixture_directory_path: String = "user://bdbc_multi_file_fixture"
	DirAccess.make_dir_recursive_absolute(fixture_directory_path.path_join("bundled"))
	_write_text_file(
		fixture_directory_path.path_join("bundled/base.yaml"),
		"BDBC: True\nCategories:\n  Tricks:\n    spin (): rotation += ([INPUT,1])\n    hop: position.y -= 10\n"
	)
	_write_text_file(
		fixture_directory_path.path_join("extra.yml"),
		"BDBC: True\nCategories:\n  Tricks:\n    spin (): rotation_degrees += ([INPUT,90])\n    wave: print(\"hi\")\n"
	)
	_write_text_file(
		fixture_directory_path.path_join("notes.yaml"),
		"Categories:\n  Ignored:\n    nothing: pass\n"
	)
	var catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()
	catalog.load_presets_from_directory(fixture_directory_path)
	var trick_templates: Array[BetterDotBlocksTemplate] = catalog.list_templates_for_category("tricks")
	var trick_patterns: Array[String] = []
	for template: BetterDotBlocksTemplate in trick_templates:
		trick_patterns.append(template.format.code_pattern)
	_assert_equals(
		trick_patterns,
		["rotation_degrees += {0}", "position.y -= 10", "print(\"hi\")"],
		"Preset files merge same-named categories, load .yml, and later files override blocks (issue #7)"
	)
	_assert_true(
		not catalog.categories_by_id.has("ignored"),
		"YAML files without BDBC: True are ignored"
	)


func _verify_variable_declaration_presets() -> void:
	var catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()
	var declaring_category_count: int = 0
	for category_id: String in [
		"variables_node2d", "variables_characterbody2d", "variables_node3d", "variables_characterbody3d",
		"lists_node2d", "lists_characterbody2d", "lists_node3d", "lists_characterbody3d",
	]:
		var first_template: BetterDotBlocksTemplate = catalog.list_templates_for_category(category_id)[0]
		if first_template.format.code_pattern.begins_with("var {0}"):
			declaring_category_count += 1
	_assert_equals(
		declaring_category_count,
		8,
		"Every Scratch Variables/Lists category starts with a block that declares the variable or list"
	)


func _verify_blank_lines_are_numbered() -> void:
	var catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()
	var workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	catalog.populate_workspace_palette(workspace)
	var adapter: BetterDotBlocksGdscriptAdapter = BetterDotBlocksGdscriptAdapter.new()
	var initial_blocks: Array[BetterDotBlocksNode] = adapter.parse_source_into_blocks(
		"extends Node2D\n\nfunc _ready() -> void:\n\tprint(1)\n\n\tprint(2)",
		catalog
	)
	workspace.reset_document_blocks(initial_blocks, adapter.get_last_highest_node_id())
	root.size = Vector2i(1280, 720)
	var workspace_view: BetterDotBlocksWorkspaceView = BetterDotBlocksWorkspaceView.new()
	workspace_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(workspace_view)
	workspace_view.initialize_workspace(workspace, catalog)
	await process_frame
	await process_frame
	var gutter: Control = _find_gutter(workspace_view.get_canvas_panel())
	var numbered_lines: Array[int] = []
	for marker: BetterDotBlocksBlockWidget.LineNumberMarker in gutter.get("_markers"):
		numbered_lines.append(marker.line_number)
	numbered_lines.sort()
	_assert_equals(
		numbered_lines,
		[1, 2, 3, 4, 5, 6],
		"Blank lines between blocks keep their line numbers, top level and nested"
	)
	workspace_view.free()


func _find_gutter(search_root: Node) -> Control:
	for child_node: Node in search_root.get_children():
		if child_node is BetterDotBlocksCanvasPanel.LineNumberGutter:
			return child_node as Control
		var nested_match: Control = _find_gutter(child_node)
		if nested_match != null:
			return nested_match
	return null


func _write_text_file(file_path: String, file_text: String) -> void:
	var file_handle: FileAccess = FileAccess.open(file_path, FileAccess.WRITE)
	file_handle.store_string(file_text)
	file_handle.close()


func _verify_preset_runtime_helpers() -> void:
	_assert_equals(
		BetterDotBlocksListLibrary.reversed_copy([1, 2, 3]),
		[3, 2, 1],
		"List reverse helper returns a reversed copy"
	)
	_assert_equals(
		BetterDotBlocksOperatorLibrary.evaluate_expression("1 + 1"),
		2,
		"Expression helper parses and evaluates GDScript expressions"
	)
	_assert_equals(
		BetterDotBlocksOperatorLibrary.letters_from_to("hello", 2, 4),
		"ell",
		"letters_from_to uses 1-based inclusive Scratch indexing"
	)
	_assert_true(
		is_equal_approx(BetterDotBlocksOperatorLibrary.sin_deg(90.0), 1.0),
		"Degree-based trig helpers match Scratch semantics"
	)


func _create_wheel_event(wheel_button: MouseButton) -> InputEventMouseButton:
	var wheel_event: InputEventMouseButton = InputEventMouseButton.new()
	wheel_event.button_index = wheel_button
	wheel_event.pressed = true
	wheel_event.factor = 1.0
	return wheel_event


func _verify_mode_transitions() -> void:
	var transition_checks: RefCounted = preload("res://tests/transition_checks.gd").new(self)
	await transition_checks.run_all_checks()
	_passed_assertion_count += transition_checks.passed_assertion_count
	_failed_assertion_count += transition_checks.failed_assertion_count


func _verify_error_display() -> void:
	var error_display_checks: RefCounted = preload("res://tests/error_display_checks.gd").new(self)
	await error_display_checks.run_all_checks()
	_passed_assertion_count += error_display_checks.passed_assertion_count
	_failed_assertion_count += error_display_checks.failed_assertion_count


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
