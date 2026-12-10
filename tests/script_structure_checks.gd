extends RefCounted
## Headless checks that a production-style script (signals, enums, annotations, properties with
## set/get, match, static functions, inner classes) parses into real blocks and saves unchanged.

const FIXTURE_PATH: String = "res://tests/fixtures/production_player.gd.txt"
## Harder layout: multi-line headers, continuations, triple-quoted strings, match patterns.
const SECOND_FIXTURE_PATH: String = "res://tests/fixtures/production_enemy.gd.txt"
## Only multi-line bracketed expressions (a dictionary and a call split over lines) stay raw.
const MAXIMUM_RAW_BLOCK_COUNT: int = 2
const EXPECTED_TEMPLATE_IDS: Array[String] = [
	BetterDotBlocksPaletteCatalog.TEMPLATE_ANNOTATION,
	BetterDotBlocksPaletteCatalog.TEMPLATE_ANNOTATION_WITH_ARGUMENTS,
	BetterDotBlocksPaletteCatalog.TEMPLATE_DOC_COMMENT,
	BetterDotBlocksPaletteCatalog.TEMPLATE_SIGNAL,
	BetterDotBlocksPaletteCatalog.TEMPLATE_SIGNAL_WITH_PARAMETERS,
	BetterDotBlocksPaletteCatalog.TEMPLATE_ENUM_NAMED,
	BetterDotBlocksPaletteCatalog.TEMPLATE_ENUM_ANONYMOUS,
	BetterDotBlocksPaletteCatalog.TEMPLATE_PROPERTY,
	BetterDotBlocksPaletteCatalog.TEMPLATE_PROPERTY_SETTER,
	BetterDotBlocksPaletteCatalog.TEMPLATE_PROPERTY_GETTER,
	BetterDotBlocksPaletteCatalog.TEMPLATE_MATCH,
	BetterDotBlocksPaletteCatalog.TEMPLATE_MATCH_BRANCH,
	BetterDotBlocksPaletteCatalog.TEMPLATE_STATIC_FUNC_TYPED,
	BetterDotBlocksPaletteCatalog.TEMPLATE_FUNC_TYPED,
	BetterDotBlocksPaletteCatalog.TEMPLATE_CLASS,
]

var _assert_true: Callable
var _assert_equals: Callable
var _catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()


func run_checks(assert_true: Callable, assert_equals: Callable) -> void:
	_assert_true = assert_true
	_assert_equals = assert_equals
	var source: String = FileAccess.get_file_as_string(FIXTURE_PATH)
	_assert_true.call(not source.is_empty(), "The production-style fixture loads")
	var parse_result: BetterDotBlocksGdscriptParser.ParseResult = BetterDotBlocksGdscriptParser.new().parse_source(source, _catalog, 1)
	var serialized_source: String = BetterDotBlocksGdscriptSerializer.new().serialize_blocks(parse_result.root_blocks)
	_assert_equals.call(serialized_source, source, "A production-style script round-trips exactly")
	var block_counts_by_template_id: Dictionary = {}
	_count_blocks(parse_result.root_blocks, block_counts_by_template_id)
	for template_id: String in EXPECTED_TEMPLATE_IDS:
		_assert_true.call(block_counts_by_template_id.has(template_id), "Script structure parses into a block: " + template_id)
	_assert_true.call(
		int(block_counts_by_template_id.get(BetterDotBlocksPaletteCatalog.TEMPLATE_RAW_CODE, 0)) <= MAXIMUM_RAW_BLOCK_COUNT,
		"Almost nothing in a production script falls back to raw code"
	)
	_verify_match_branches_only_inside_match()
	_verify_second_fixture()
	_verify_empty_code_sockets_show_no_sample()


## An empty argument list read from code must not show a template sample such as "hello".
func _verify_empty_code_sockets_show_no_sample() -> void:
	var source: String = "func _ready():\n\tsuper._ready()\n"
	var parse_result: BetterDotBlocksGdscriptParser.ParseResult = BetterDotBlocksGdscriptParser.new().parse_source(source, _catalog, 1)
	var function_node: BetterDotBlocksNode = parse_result.root_blocks[0]
	var call_node: BetterDotBlocksNode = function_node.structure.child_blocks[0]
	for checked_node: BetterDotBlocksNode in [function_node, call_node]:
		for socket_entry: BetterDotBlocksSocketData in checked_node.content.sockets:
			if socket_entry.current_text.is_empty() and not socket_entry.has_nested_block():
				_assert_equals.call(socket_entry.placeholder_text, "", "Empty code socket shows no sample value: " + checked_node.identity.template_id)


func _verify_second_fixture() -> void:
	var source: String = FileAccess.get_file_as_string(SECOND_FIXTURE_PATH)
	var parse_result: BetterDotBlocksGdscriptParser.ParseResult = BetterDotBlocksGdscriptParser.new().parse_source(source, _catalog, 1)
	var serialized_source: String = BetterDotBlocksGdscriptSerializer.new().serialize_blocks(parse_result.root_blocks)
	_assert_true.call(not source.is_empty() and serialized_source == source, "Multi-line headers, continuations and match patterns round-trip exactly")
	var block_counts_by_template_id: Dictionary = {}
	_count_blocks(parse_result.root_blocks, block_counts_by_template_id)
	for template_id: String in [BetterDotBlocksPaletteCatalog.TEMPLATE_ENUM_NAMED_COMPACT, BetterDotBlocksPaletteCatalog.TEMPLATE_BREAKPOINT, BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_IF]:
		_assert_true.call(block_counts_by_template_id.has(template_id), "Compact forms parse into a block: " + template_id)


func _verify_match_branches_only_inside_match() -> void:
	var source: String = "extends Node\nfunc _f(value):\n\tmatch value:\n\t\t1, 2:\n\t\t\tpass\n\tif value:\n\t\tpass\n"
	var parse_result: BetterDotBlocksGdscriptParser.ParseResult = BetterDotBlocksGdscriptParser.new().parse_source(source, _catalog, 1)
	var function_body: Array[BetterDotBlocksNode] = parse_result.root_blocks[1].structure.child_blocks
	_assert_equals.call(function_body[0].structure.child_blocks[0].identity.template_id, BetterDotBlocksPaletteCatalog.TEMPLATE_MATCH_BRANCH, "A pattern line inside match is a branch")
	_assert_equals.call(function_body[1].identity.template_id, BetterDotBlocksPaletteCatalog.TEMPLATE_IF, "An if after a match stays an if")


func _count_blocks(blocks: Array[BetterDotBlocksNode], block_counts_by_template_id: Dictionary) -> void:
	for block_node: BetterDotBlocksNode in blocks:
		var template_id: String = block_node.identity.template_id
		block_counts_by_template_id[template_id] = int(block_counts_by_template_id.get(template_id, 0)) + 1
		_count_blocks(block_node.structure.child_blocks, block_counts_by_template_id)
