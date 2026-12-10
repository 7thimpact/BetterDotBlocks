extends RefCounted
## Headless checks for switching var/const blocks between `=`, `:=` and `: Type =`.

const FUNCTION_SOURCE: String = "func _ready() -> void:\n\tvar score = clampi(10 + 5, 0, 100)\n\tprint(score)\n"

var _assert_true: Callable
var _assert_equals: Callable
var _catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()


func run_checks(assert_true: Callable, assert_equals: Callable) -> void:
	_assert_true = assert_true
	_assert_equals = assert_equals
	_verify_type_guessing()
	_verify_retype_round_trip()
	_verify_type_menu_contents()
	_verify_inferred_palette_template()


func _verify_type_guessing() -> void:
	var guessed_names: Array[String] = []
	for value_code: String in ["0", "1.5", "true", "\"hi\"", "[1]", "{}", "Vector2(1, 2)", "Node2D.new()", "speed * 2"]:
		guessed_names.append(BetterDotBlocksVariableTypingEditor.guess_type_name(value_code))
	_assert_equals.call(
		guessed_names,
		["int", "float", "bool", "String", "Array", "Dictionary", "Vector2", "Node2D", "Variant"],
		"Typed menu guesses a value's type"
	)


func _verify_retype_round_trip() -> void:
	var workspace: BetterDotBlocksWorkspaceState = _build_workspace(FUNCTION_SOURCE)
	var typing_editor: BetterDotBlocksVariableTypingEditor = BetterDotBlocksVariableTypingEditor.new()
	var expected_lines_by_typing: Dictionary = {
		":=": "\tvar score := clampi(10 + 5, 0, 100)",
		"int": "\tvar score: int = clampi(10 + 5, 0, 100)",
		"=": "\tvar score = clampi(10 + 5, 0, 100)",
	}
	for typing: String in expected_lines_by_typing:
		var variable_node: BetterDotBlocksNode = workspace.document.root_blocks[0].structure.child_blocks[0]
		_assert_true.call(BetterDotBlocksVariableTypingEditor.is_retypable(variable_node), "var block is retypable")
		var has_changed: bool = typing_editor.retype_variable(
			workspace, variable_node.identity.node_id, typing, _catalog
		)
		_assert_true.call(has_changed, "Retyping to %s changes the block" % typing)
		var serialized_lines: PackedStringArray = _serialize(workspace).split("\n")
		_assert_equals.call(serialized_lines[1], expected_lines_by_typing[typing], "Retyped line for %s" % typing)
		_assert_equals.call(serialized_lines[2], "\tprint(score)", "Sibling blocks are kept when retyping")
	var unchanged_node: BetterDotBlocksNode = workspace.document.root_blocks[0].structure.child_blocks[0]
	_assert_true.call(
		not typing_editor.retype_variable(workspace, unchanged_node.identity.node_id, "=", _catalog),
		"Retyping to the current typing is a no-op"
	)


func _verify_type_menu_contents() -> void:
	var workspace: BetterDotBlocksWorkspaceState = _build_workspace("var label_text := \"hi\"\n")
	var variable_node: BetterDotBlocksNode = workspace.document.root_blocks[0]
	var type_menu: PopupMenu = BetterDotBlocksBlockWidget.build_variable_type_menu(variable_node)
	var typings: Array[String] = []
	var checked_typings: Array[String] = []
	for item_index: int in range(type_menu.item_count):
		if type_menu.is_item_separator(item_index):
			continue
		var typing: String = str(type_menu.get_item_metadata(item_index))
		typings.append(typing)
		if type_menu.is_item_checked(item_index):
			checked_typings.append(typing)
	type_menu.free()
	_assert_equals.call(typings.slice(0, 3), ["=", ":=", "String"], "Type menu offers =, := then the guessed type")
	_assert_equals.call(typings.count("String"), 1, "Guessed type is not listed twice")
	_assert_equals.call(checked_typings, [":="], "Type menu checks the current typing")


func _verify_inferred_palette_template() -> void:
	var template: BetterDotBlocksTemplate = _catalog.find_template_by_id(
		BetterDotBlocksPaletteCatalog.TEMPLATE_VAR_INFERRED
	)
	_assert_true.call(template != null, "Palette has a `var () := ()` block")


func _build_workspace(source_code: String) -> BetterDotBlocksWorkspaceState:
	var workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	var parse_result: BetterDotBlocksGdscriptParser.ParseResult = BetterDotBlocksGdscriptParser.new().parse_source(
		source_code, _catalog, 1
	)
	workspace.document.root_blocks = parse_result.root_blocks
	workspace.document.next_node_id = parse_result.highest_node_id + 1
	return workspace


func _serialize(workspace: BetterDotBlocksWorkspaceState) -> String:
	return BetterDotBlocksGdscriptSerializer.new().serialize_blocks(workspace.document.root_blocks)
