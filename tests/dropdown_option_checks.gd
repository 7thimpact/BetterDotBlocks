extends RefCounted
## Headless checks for dropdown inputs: YAML `options:` become dropdown sockets that show the
## chosen option's label, write its code, and come back when a script is reopened.

const SAMPLE_OPTIONS_TEXT: String = (
	"BDBC: 2\n"
	+ "category: Aim\n"
	+ "node_types: [Node2D, Node3D, CharacterBody3D]\n"
	+ "blocks:\n"
	+ "  aim at (target) with (speed):\n"
	+ "    inputs: {speed: 2}\n"
	+ "    code: look_toward({target}, {speed})\n"
	+ "    options:\n"
	+ "      target:\n"
	+ "        mouse-pointer: get_global_mouse_position()\n"
	+ "        \"center: screen\": get_viewport_rect().size / 2.0\n"
	+ "    Node3D:\n"
	+ "      code: look_toward({target}, {speed})\n"
	+ "      options:\n"
	+ "        target: {origin: Vector3.ZERO, up: Vector3.UP}\n"
)
const MOUSE_POINTER_LABEL: String = "mouse-pointer"
const RANDOM_POSITION_LABEL: String = "random position"

var _assert_true: Callable
var _assert_equals: Callable
var _catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()


func run_checks(assert_true: Callable, assert_equals: Callable) -> void:
	_assert_true = assert_true
	_assert_equals = assert_equals
	_verify_options_loading()
	_verify_preset_dropdowns()
	_verify_reopened_dropdown_stays_dropdown()
	_verify_dropdown_widget()


func _verify_options_loading() -> void:
	var result: BetterDotBlocksYamlParser.ParsedPresetResult = BetterDotBlocksYamlParser.new().parse_yaml_text(SAMPLE_OPTIONS_TEXT, "sample")
	var templates_by_node_type: Dictionary = {}
	for group: BetterDotBlocksYamlParser.ParsedCategoryGroup in result.category_groups:
		templates_by_node_type[group.display_title.trim_prefix("Aim ")] = group.templates[0]
	var node2d_aim: BetterDotBlocksTemplate = templates_by_node_type["Node2D"]
	_assert_equals.call(
		node2d_aim.format.socket_option_sets_by_index.get(0),
		{"mouse-pointer": "get_global_mouse_position()", "center: screen": "get_viewport_rect().size / 2.0"},
		"`options:` turns an input into a dropdown of label -> code"
	)
	_assert_equals.call(node2d_aim.format.default_socket_values[0], "get_global_mouse_position()", "A dropdown starts on its first option")
	_assert_true.call(not node2d_aim.format.socket_option_sets_by_index.has(1), "Inputs without options stay plain sockets")
	var body3d_aim: BetterDotBlocksTemplate = templates_by_node_type["CharacterBody3D"]
	_assert_equals.call(body3d_aim.format.socket_option_sets_by_index.get(0, {}).keys(), ["origin", "up"], "A node-type entry overrides the options")
	_assert_equals.call(body3d_aim.format.default_socket_values[0], "Vector3.ZERO", "The overridden dropdown starts on its own first option")


func _verify_preset_dropdowns() -> void:
	var go_to_template: BetterDotBlocksTemplate = _find_preset_template("motion_node2d", "go to ()")
	_assert_true.call(go_to_template != null, "The Motion preset has a go to () block")
	if go_to_template == null:
		return
	var target_options: Dictionary = go_to_template.format.socket_option_sets_by_index.get(0, {})
	_assert_true.call(target_options.has(MOUSE_POINTER_LABEL) and target_options.has(RANDOM_POSITION_LABEL), "go to () offers Scratch's targets")
	var created_node: BetterDotBlocksNode = BetterDotBlocksNode.create_from_template(1, go_to_template)
	_assert_equals.call(created_node.content.sockets[0].find_selected_option_label(), MOUSE_POINTER_LABEL, "A new block shows its default option")
	_assert_true.call(created_node.content.sockets[0].duplicate_socket().has_options(), "Duplicated sockets keep their options")


func _verify_reopened_dropdown_stays_dropdown() -> void:
	var source: String = "extends Node2D\nfunc _probe() -> void:\n\tposition = get_global_mouse_position()\n"
	var parse_result: BetterDotBlocksGdscriptParser.ParseResult = BetterDotBlocksGdscriptParser.new().parse_source(source, _catalog, 1)
	var go_to_node: BetterDotBlocksNode = parse_result.root_blocks[1].structure.child_blocks[0]
	var target_socket: BetterDotBlocksSocketData = go_to_node.content.sockets[0]
	_assert_equals.call(target_socket.find_selected_option_label(), MOUSE_POINTER_LABEL, "A reopened script shows the chosen option")
	_assert_true.call(not target_socket.has_nested_block(), "A chosen option is not split into expression blocks")


func _verify_dropdown_widget() -> void:
	var go_to_template: BetterDotBlocksTemplate = _find_preset_template("motion_node2d", "go to ()")
	if go_to_template == null:
		return
	var go_to_node: BetterDotBlocksNode = BetterDotBlocksNode.create_from_template(7, go_to_template)
	var widget: BetterDotBlocksBlockWidget = BetterDotBlocksBlockWidget.new()
	widget.configure_for_canvas_node(go_to_node, BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID)
	var option_pickers: Array[Node] = widget.find_children("*", "BetterDotBlocksSocketOptionPicker", true, false)
	_assert_equals.call(option_pickers.size(), 1, "A dropdown socket renders as a dropdown")
	if option_pickers.is_empty():
		widget.free()
		return
	var option_picker: BetterDotBlocksSocketOptionPicker = option_pickers[0]
	var text_field: LineEdit = option_picker.find_children("*", "LineEdit", true, false)[0]
	_assert_equals.call(option_picker.get_choice_button().text, MOUSE_POINTER_LABEL + " ▾", "The dropdown shows the option label, not its code")
	_assert_true.call(not text_field.visible, "The code field is hidden while an option is chosen")
	var edits: Array[String] = []
	widget.socket_edited.connect(func(_node_id: int, _socket_index: int, updated_text: String) -> void: edits.append(updated_text))
	option_picker.choose_option(RANDOM_POSITION_LABEL)
	_assert_equals.call(edits, [str(go_to_template.format.socket_option_sets_by_index[0][RANDOM_POSITION_LABEL])] as Array[String], "Choosing an option writes its code")
	_assert_equals.call(option_picker.get_choice_button().text, RANDOM_POSITION_LABEL + " ▾", "The dropdown shows the new choice")
	option_picker.reveal_text_field()
	_assert_true.call(text_field.visible, "Type a value… reveals the code field for custom code")
	widget.free()


func _find_preset_template(category_id: String, display_key: String) -> BetterDotBlocksTemplate:
	return _catalog.templates_by_id.get(BetterDotBlocksYamlParser.build_template_id(category_id, display_key))
