extends RefCounted
## Headless checks for `code  # note` lines: the code becomes a normal block and the note sits beside it.

const COMMENTED_SOURCE: String = (
	"extends Node2D\n\n"
	+ "func _ready() -> void: # entry point\n"
	+ "\tpass # Replace with function body.\n"
	+ "\tvar label_text = \"# not a comment\"  ## doc-style note\n"
	+ "\t# a whole-line comment\n"
	+ "\tprint(label_text)\n"
)

var _assert_true: Callable
var _assert_equals: Callable
var _catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()


func run_checks(assert_true: Callable, assert_equals: Callable) -> void:
	_assert_true = assert_true
	_assert_equals = assert_equals
	_verify_comment_splitting()
	_verify_blocks_and_round_trip()


func _verify_comment_splitting() -> void:
	_assert_equals.call(
		BetterDotBlocksGdscriptParser.split_trailing_comment("pass # Replace with function body."),
		PackedStringArray(["pass", " # Replace with function body."]),
		"A trailing comment is split off its code, keeping its spacing"
	)
	_assert_equals.call(
		BetterDotBlocksGdscriptParser.split_trailing_comment("print(\"#1\")"),
		PackedStringArray(["print(\"#1\")", ""]),
		"A # inside a string is not a comment"
	)
	_assert_equals.call(
		BetterDotBlocksGdscriptParser.split_trailing_comment("# only a comment"),
		PackedStringArray(["# only a comment", ""]),
		"Whole-line comments stay comment blocks"
	)


func _verify_blocks_and_round_trip() -> void:
	var parse_result: BetterDotBlocksGdscriptParser.ParseResult = BetterDotBlocksGdscriptParser.new().parse_source(
		COMMENTED_SOURCE, _catalog, 1
	)
	var ready_node: BetterDotBlocksNode = parse_result.root_blocks[2]
	var pass_node: BetterDotBlocksNode = ready_node.structure.child_blocks[0]
	var variable_node: BetterDotBlocksNode = ready_node.structure.child_blocks[1]
	_assert_true.call(ready_node.structure.has_indent_body, "A commented function header still opens a body")
	_assert_equals.call(pass_node.identity.template_id, "control_pass", "`pass # note` parses as a pass block")
	_assert_equals.call(pass_node.content.trailing_comment.strip_edges(), "# Replace with function body.", "The pass block keeps its note")
	_assert_equals.call(
		variable_node.identity.template_id,
		BetterDotBlocksPaletteCatalog.TEMPLATE_VAR_DECLARE,
		"A commented declaration parses as a variable block"
	)
	var serialized_source: String = BetterDotBlocksGdscriptSerializer.new().serialize_blocks(parse_result.root_blocks)
	_assert_equals.call(serialized_source, COMMENTED_SOURCE, "Commented lines round-trip exactly")
	var widget: BetterDotBlocksBlockWidget = BetterDotBlocksBlockWidget.new()
	widget.configure_for_canvas_node(pass_node, BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID)
	_assert_equals.call(widget.get_trailing_comment_text(), "# Replace with function body.", "The block widget shows the note")
	widget.free()
