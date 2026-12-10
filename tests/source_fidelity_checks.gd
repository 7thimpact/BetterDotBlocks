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
	"trailing comment at the end of a body": "func a() -> void:\n\tif true:\n\t\tpass\n\t\t# old code\n\tprint(1)\n",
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
