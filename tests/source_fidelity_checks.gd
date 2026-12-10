extends RefCounted
## Headless checks that real-world formatting survives the trip through blocks: unusual body
## indentation, space-indented scripts, comments at any column and multi-line strings.

const ROUND_TRIP_SOURCES_BY_NAME: Dictionary = {
	"over-indented body": "func toggled(on: bool) -> void:\n\t\tAudioServer.set_bus_mute(0, on)\n\n\nfunc other() -> void:\n\tpass\n",
	"column-0 comment inside a function": "func check() -> bool:\n\tvar text := \"\"\n#\tif disabled:\n#\t\ttext += \"x\"\n\n\tif text.length() == 0:\n\t\treturn true\n\treturn false\n",
	"mixed-whitespace comment": "func step() -> void:\n\tvar delta := 0.1\n\n \t# Apply gravity.\n\tdelta += 1.0\n",
	"triple-quoted text with blank lines": "func _process(_delta: float) -> void:\n\t$Label.text = \"\"\"%d FPS\n\nRendering:\n%d objects\"\"\" % [1, 2]\n\tpass\n",
	"space-indented script": "extends Node\n\nfunc _ready() -> void:\n    if true:\n        print(\"hi\")\n    # note\n\nclass Inner:\n  var size := 2\n",
	"whitespace-only blank line": "func a() -> void:\n\tpass\n\t\n\tpass\n",
	"comments without a space, region markers and a non-breaking space": "#region Movement\nfunc a() -> void:\n\t#\u00a0note\n\t#_old_call()\n\tpass\n#endregion\n",
	"comment ending in a backslash": "func a() -> void:\n\t# path\\\n\tpass\n",
	"statement terminators": "func a() -> void:\n\tset_physics_process(true);\n\tprint(1); # done\n\tvar a = 1; var b = 2\n",
	"commented-out header over indented code": "var x = 1\n#func old():\n\tprint(2)\n",
	"annotated property with accessors": "@export var count: int = 0:\n\tset(value):\n\t\tcount = value\n@export var active: bool = true: set = set_active\nvar speed := 1.0: get = get_speed\n",
	"statements over several lines": "func a() -> void:\n\tvar stats := {\n\t\t\"hp\": 1,\n\t}\n\tprint(\"a\",\n\t\t\"b\")\n\tif ready and \\\n\t\t\tvisible:\n\t\tpass\n",
	"trailing spaces": "func a() -> void:   \n\tpass  \n\tprint(1) \t# note\n",
	"names in other scripts": "var größe := 1\nfunc 移動() -> void:\n\tgröße += 1\n",
	"trailing comment at the end of a body": "func a() -> void:\n\tif true:\n\t\tpass\n\t\t# old code\n\tprint(1)\n",
	"comments inside a statement": "const COLORS: Array[Color] = [\n\tColor.WHITE, # Player one's color.\n\tColor(\"ff8f02\"),\n] # One per player.\nfunc a() -> void:\n\ttext +=\" - pose\\n\"\n\ttotal = (\n\t\t\tfirst\n\t\t\t# Half \"mix\" offset.\n\t\t\t- second\n\t)\n",
	"annotations and lambdas": "@rpc(\"any_peer\") func hit(amount: int) -> void:\n\tvar on_done = func():\n\t\tprint(amount)\n\ton_done.call()\n\n\n@rpc func sync():\n\tpass\n",
	"one-line compound statements": "func a() -> void: pass\nstatic func b() -> int: return 1\nfunc c(value := Vector2(1, 2)): print(value)\nstatic func d(): pass\nfunc e() -> void:\n\twhile is_running: step()\n\tfor item: int in items: print(item)\n\tif x > 2: print(3)\n\telif x > 1: print(2)\n\telse: print(1)\n",
}

var _assert_true: Callable
var _assert_equals: Callable
var _catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()
var _adapter: BetterDotBlocksGdscriptAdapter = BetterDotBlocksGdscriptAdapter.new()


func run_checks(assert_true: Callable, assert_equals: Callable) -> void:
	_assert_true = assert_true
	_assert_equals = assert_equals
	for case_name: String in ROUND_TRIP_SOURCES_BY_NAME:
		var source: String = ROUND_TRIP_SOURCES_BY_NAME[case_name]
		_assert_equals.call(_round_trip(source), source, "Formatting round-trips exactly: " + case_name)
	_verify_column_zero_comment_keeps_function_whole()
	_verify_triple_quoted_text_is_one_block()
	_verify_new_blocks_follow_space_indentation()
	_verify_line_scan()
	_verify_new_block_kinds()
	_verify_multi_line_code_area()
	_verify_moves_keep_closing_newline()
	_verify_cut_and_paste_keeps_every_script_whole()
	_verify_unit_ignores_over_indented_bodies()


## Cutting each top-level block and pasting it back where it was leaves the script untouched,
## even a space-indented one whose only function is the block being moved.
func _verify_cut_and_paste_keeps_every_script_whole() -> void:
	var sources: PackedStringArray = [
		"extends Node\n\n\nfunc _input(event):\n    if event is InputEventKey:\n        # Move\n        print(event)\n",
		ROUND_TRIP_SOURCES_BY_NAME["over-indented body"],
		ROUND_TRIP_SOURCES_BY_NAME["column-0 comment inside a function"],
		"var a = 1\n\nfunc step() -> void:\n\tvar delta := 0.1\n\n \t# Apply gravity.\n\tdelta += 1.0\n",
	]
	for source: String in sources:
		_assert_equals.call(_cut_and_paste_every_root_block(source), source, "Cut and paste in place keeps the script exact")


func _cut_and_paste_every_root_block(source: String) -> String:
	var workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	workspace.reset_document_blocks(_parse(source), _adapter.get_last_highest_node_id())
	var transfer: BetterDotBlocksBlockClipboardTransfer = BetterDotBlocksBlockClipboardTransfer.new()
	var root_blocks: Array[BetterDotBlocksNode] = workspace.document.root_blocks
	for root_index: int in range(1, root_blocks.size()):
		if root_blocks[root_index].structure.is_blank_line:
			continue
		workspace.document.selected_node_id = root_blocks[root_index].identity.node_id
		var copied_source: String = transfer.copy_selection_as_source(workspace)
		BetterDotBlocksTreeEditor.new().delete_node_by_id(workspace, root_blocks[root_index].identity.node_id)
		workspace.document.selected_node_id = root_blocks[root_index - 1].identity.node_id
		transfer.paste_source(workspace, copied_source, _catalog)
	return _adapter.serialize_blocks_into_source(root_blocks)


## A few over-indented bodies do not make new code indent twice as deep, and a four-space paste
## into a tab script becomes tabs.
func _verify_unit_ignores_over_indented_bodies() -> void:
	var source: String = "func a() -> void:\n\t\tpass\n\n\nfunc b() -> void:\n\t\tpass\n\n\nfunc c() -> void:\n\tif true:\n\t\tpass\n"
	var workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	workspace.reset_document_blocks(_parse(source), _adapter.get_last_highest_node_id())
	_assert_equals.call(workspace.document.indentation_unit, "\t", "The indentation step is the one every body is a multiple of")
	workspace.document.selected_node_id = _find_last_root_body_owner(workspace).structure.child_blocks[0].identity.node_id
	BetterDotBlocksBlockClipboardTransfer.new().paste_source(workspace, "while true:\n    if false:\n        break\n", _catalog)
	var written_source: String = _adapter.serialize_blocks_into_source(workspace.document.root_blocks)
	_assert_true.call(written_source.contains("\n\twhile true:\n\t\tif false:\n\t\t\tbreak\n"), "A space-indented paste into a tab script is re-indented with tabs")


## Dragging a function to the bottom keeps the file ending in a newline.
func _verify_moves_keep_closing_newline() -> void:
	var workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	var source: String = "func a() -> void:\n\tpass\n\n\nfunc b() -> void:\n\tvar call := func(): print(1)\n"
	workspace.reset_document_blocks(_parse(source), _adapter.get_last_highest_node_id())
	var first_function_id: int = workspace.document.root_blocks[0].identity.node_id
	BetterDotBlocksTreeEditor.new().relocate_existing_node(workspace, first_function_id, BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID, BetterDotBlocksTreeEditor.APPEND_AT_END_INDEX)
	var moved_source: String = _adapter.serialize_blocks_into_source(workspace.document.root_blocks)
	_assert_true.call(moved_source.ends_with("func a() -> void:\n\tpass\n"), "A function dragged to the end goes above the closing newline")
	var print_template: BetterDotBlocksTemplate = _catalog.find_template_by_id(BetterDotBlocksPaletteCatalog.TEMPLATE_PRINT)
	BetterDotBlocksTreeEditor.new().insert_template_at_position(workspace, print_template, BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID, BetterDotBlocksTreeEditor.APPEND_AT_END_INDEX, _catalog, false)
	_assert_true.call(_adapter.serialize_blocks_into_source(workspace.document.root_blocks).ends_with("print(\"hello\")\n"), "A block added at the end keeps the closing newline")


## Multi-line statements are edited in a code area that keeps their lines and numbers each one.
func _verify_multi_line_code_area() -> void:
	var code_area: BetterDotBlocksSocketCodeArea = BetterDotBlocksSocketCodeArea.new()
	code_area.configure("enum Mode {\n\tPATROL,\n}", ThemeDB.fallback_font, 14, true)
	_assert_equals.call(code_area.get_line_count(), 3, "The code area shows every line of the statement")
	var markers: Array[BetterDotBlocksBlockWidget.LineNumberMarker] = []
	code_area.collect_line_markers(4, markers)
	_assert_equals.call(markers.size(), 3, "Each line of a multi-line statement gets its own gutter number")
	_assert_true.call(markers[2].line_number == 6 and markers[2].vertical_center_global_pixels > markers[0].vertical_center_global_pixels, "Gutter numbers count down the lines in order")
	var emitted_texts: Array[String] = []
	code_area.code_changed.connect(func(updated_text: String) -> void: emitted_texts.append(updated_text))
	code_area.text = "enum Mode {\n\tPATROL,\n\tCHASE,\n}"
	code_area.text_changed.emit()
	_assert_true.call(emitted_texts.size() == 1 and emitted_texts[0].contains("\n\tCHASE,"), "Edits keep newlines and tabs")
	_assert_true.call(code_area.custom_minimum_size.x > 0.0, "The code area sizes itself to its longest line")
	code_area.free()


## Lines that used to fall back to raw code now get real blocks.
func _verify_new_block_kinds() -> void:
	var expected_template_ids_by_line: Dictionary = {
		"#region Movement": BetterDotBlocksPaletteCatalog.TEMPLATE_COMMENT_TIGHT,
		"set_physics_process(true);": "call_statement",
		"@export var active: bool = true: set = set_active": BetterDotBlocksPaletteCatalog.TEMPLATE_ANNOTATED_PROPERTY_INLINE_ACCESSORS,
		"var speed := 1.0: get = get_speed": BetterDotBlocksPaletteCatalog.TEMPLATE_PROPERTY_INLINE_ACCESSORS,
		"$Buttons/Button_Screen1.hide()": "chained_call_statement",
		"print(1)   ": BetterDotBlocksPaletteCatalog.TEMPLATE_PRINT,
		"var größe := 1": "declare_inferred_variable",
		"x **= 2": "compound_assign_other",
		"flags &= ~MASK": "compound_assign_other",
		"bits <<= 1": "compound_assign_other",
		"@abstract class_name Shape": BetterDotBlocksPaletteCatalog.TEMPLATE_ANNOTATED_DECLARATION,
		"名前 = \"x\"": "assign_variable",
		"func a() -> void: pass": BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_FUNC_TYPED,
		"func c(value := Vector2(1, 2)): print(value)": BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_FUNC,
		"static func b() -> int: return 1": BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_STATIC_FUNC_TYPED,
		"static func d(): pass": BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_STATIC_FUNC,
		"while is_running: step()": BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_WHILE,
		"for item in items: print(item)": BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_FOR,
		"elif x > 1: print(2)": BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_ELIF,
	}
	for line_text: String in expected_template_ids_by_line:
		var root_blocks: Array[BetterDotBlocksNode] = _parse(line_text + "\n")
		_assert_equals.call(root_blocks[0].identity.template_id, expected_template_ids_by_line[line_text], "Parses into a real block: " + line_text)
	var wrapped_body: Array[BetterDotBlocksNode] = _parse(ROUND_TRIP_SOURCES_BY_NAME["statements over several lines"])[0].structure.child_blocks
	_assert_equals.call(wrapped_body[0].identity.template_id, "declare_inferred_variable", "A dictionary over several lines is a variable block")
	_assert_true.call(wrapped_body[0].content.sockets[1].current_text.contains("\n"), "Its value socket keeps the lines")
	_assert_equals.call(wrapped_body[1].identity.template_id, BetterDotBlocksPaletteCatalog.TEMPLATE_PRINT, "A call with wrapped arguments is its real block")
	_assert_equals.call(wrapped_body[2].identity.template_id, BetterDotBlocksPaletteCatalog.TEMPLATE_IF, "A condition continued with a backslash is an if block")
	var annotated_blocks: Array[BetterDotBlocksNode] = _parse(ROUND_TRIP_SOURCES_BY_NAME["annotated property with accessors"])
	_assert_equals.call(annotated_blocks[0].identity.template_id, BetterDotBlocksPaletteCatalog.TEMPLATE_ANNOTATED_PROPERTY, "An @export property with set/get bodies is one block")
	_verify_one_line_compound_rules()
	_verify_comments_inside_statements()
	_verify_annotations_and_lambdas()


## `@rpc func` is a function block, and a lambda with a body is not mistaken for a property whose
## accessors would refuse ordinary statements.
func _verify_annotations_and_lambdas() -> void:
	var root_blocks: Array[BetterDotBlocksNode] = _parse(ROUND_TRIP_SOURCES_BY_NAME["annotations and lambdas"])
	_assert_equals.call(root_blocks[0].identity.template_id, BetterDotBlocksPaletteCatalog.TEMPLATE_ANNOTATED_FUNC_TYPED, "@rpc(...) func with a return type is an annotated function block")
	_assert_equals.call(root_blocks[3].identity.template_id, BetterDotBlocksPaletteCatalog.TEMPLATE_ANNOTATED_FUNC, "@rpc func is an annotated function block")
	var lambda_block: BetterDotBlocksNode = root_blocks[0].structure.child_blocks[0]
	_assert_equals.call(lambda_block.identity.template_id, BetterDotBlocksPaletteCatalog.TEMPLATE_LAMBDA_BLOCK, "var on_done = func(): with a body is a lambda block")
	_assert_true.call(BetterDotBlocksPlacementRules.can_place([lambda_block.structure.child_blocks[0]], lambda_block, lambda_block.structure.child_blocks, 0), "A statement can go inside a lambda body")
	_assert_true.call(not BetterDotBlocksPlacementRules.is_class_level(lambda_block), "A lambda block can stay in a function")


## A comment inside a multi-line statement, even with quotes in its prose, no longer turns the
## statement into a raw line, and a comment after its closing line is its trailing comment.
func _verify_comments_inside_statements() -> void:
	var root_blocks: Array[BetterDotBlocksNode] = _parse(ROUND_TRIP_SOURCES_BY_NAME["comments inside a statement"])
	_assert_true.call(root_blocks[0].identity.template_id != BetterDotBlocksPaletteCatalog.TEMPLATE_RAW_CODE, "A list with comments between its items is a real block")
	_assert_equals.call(root_blocks[0].content.trailing_comment, " # One per player.", "The comment after the closing bracket is the trailing comment")
	var function_body: Array[BetterDotBlocksNode] = root_blocks[1].structure.child_blocks
	_assert_equals.call(function_body[0].identity.template_id, "compound_assign_add", "`+=` with no space after it is a compound assignment block")
	_assert_true.call(function_body[1].identity.template_id != BetterDotBlocksPaletteCatalog.TEMPLATE_RAW_CODE, "A parenthesised expression with a comment line is a real block")


## One-line branches chain like block branches, and a one-line function stays a class member.
func _verify_one_line_compound_rules() -> void:
	var root_blocks: Array[BetterDotBlocksNode] = _parse(ROUND_TRIP_SOURCES_BY_NAME["one-line compound statements"])
	_assert_true.call(BetterDotBlocksPlacementRules.is_class_level(root_blocks[0]), "A one-line function is a class-level block")
	var function_body: Array[BetterDotBlocksNode] = root_blocks[4].structure.child_blocks
	_assert_equals.call(BetterDotBlocksBranchChain.find_chain_end(function_body, 2), 4, "A one-line if carries its one-line elif and else")
	var branch_condition: BetterDotBlocksSocketData = function_body[3].content.sockets[0]
	_assert_true.call(branch_condition.has_nested_block(), "A one-line elif condition becomes a nested block")
	var lone_else: Array[BetterDotBlocksNode] = [function_body[4]]
	_assert_true.call(not BetterDotBlocksPlacementRules.can_place(lone_else, root_blocks[4], [function_body[0]], 1), "A one-line else cannot follow a loop")


func _verify_column_zero_comment_keeps_function_whole() -> void:
	var root_blocks: Array[BetterDotBlocksNode] = _parse(ROUND_TRIP_SOURCES_BY_NAME["column-0 comment inside a function"])
	_assert_equals.call(_count_line_blocks(root_blocks), 1, "A column-0 comment does not end the function it sits in")


func _verify_triple_quoted_text_is_one_block() -> void:
	var root_blocks: Array[BetterDotBlocksNode] = _parse(ROUND_TRIP_SOURCES_BY_NAME["triple-quoted text with blank lines"])
	_assert_equals.call(_count_line_blocks(root_blocks[0].structure.child_blocks), 2, "A triple-quoted string with blank lines stays one statement")


## Pasting tab-indented code into a space-indented script must not mix tabs and spaces.
func _verify_new_blocks_follow_space_indentation() -> void:
	var workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	var source: String = ROUND_TRIP_SOURCES_BY_NAME["space-indented script"]
	workspace.reset_document_blocks(_adapter.parse_source_into_blocks(source, _catalog), _adapter.get_last_highest_node_id())
	var function_node: BetterDotBlocksNode = workspace.document.root_blocks[2]
	workspace.document.selected_node_id = function_node.structure.child_blocks[0].identity.node_id
	BetterDotBlocksBlockClipboardTransfer.new().paste_source(workspace, "for item in range(3):\n\tif item > 1:\n\t\tprint(item)\n", _catalog)
	var written_source: String = _adapter.serialize_blocks_into_source(workspace.document.root_blocks)
	_assert_true.call(not written_source.contains("\t"), "Blocks added to a space-indented script are indented with spaces")
	_assert_true.call(written_source.contains("\n    for item in range(3):\n        if item > 1:\n            print(item)\n"), "Pasted blocks use the script's four-space step")


func _verify_line_scan() -> void:
	var opening_scan: BetterDotBlocksGdscriptParser.LineScan = BetterDotBlocksGdscriptParser.scan_line("var text := \"\"\"start (", "")
	_assert_equals.call(opening_scan.open_triple_quote, "\"\"\"", "A line can leave a triple-quoted string open")
	_assert_equals.call(opening_scan.bracket_delta, 0, "Brackets inside a string are not counted")
	var closing_scan: BetterDotBlocksGdscriptParser.LineScan = BetterDotBlocksGdscriptParser.scan_line("end\"\"\" + str(", "\"\"\"")
	_assert_equals.call(closing_scan.open_triple_quote, "", "A later line closes the triple-quoted string")
	_assert_equals.call(closing_scan.bracket_delta, 1, "Brackets after the string closes count again")
	var comment_scan: BetterDotBlocksGdscriptParser.LineScan = BetterDotBlocksGdscriptParser.scan_line("call() # (\"\"\"", "")
	_assert_true.call(comment_scan.bracket_delta == 0 and comment_scan.open_triple_quote.is_empty(), "Quotes and brackets in a comment are ignored")


func _find_last_root_body_owner(workspace: BetterDotBlocksWorkspaceState) -> BetterDotBlocksNode:
	var last_owner: BetterDotBlocksNode = null
	for root_block: BetterDotBlocksNode in workspace.document.root_blocks:
		if root_block.structure.has_indent_body:
			last_owner = root_block
	return last_owner


func _round_trip(source: String) -> String:
	return _adapter.serialize_blocks_into_source(_parse(source))


func _parse(source: String) -> Array[BetterDotBlocksNode]:
	return _adapter.parse_source_into_blocks(source, _catalog)


func _count_line_blocks(blocks: Array[BetterDotBlocksNode]) -> int:
	var line_count: int = 0
	for block_node: BetterDotBlocksNode in blocks:
		if not block_node.structure.is_blank_line:
			line_count += 1
	return line_count
