extends RefCounted
## Headless checks that reopening a script turns lines written by preset (YAML) blocks back into those blocks,
## while ordinary GDScript keeps its core blocks.

const PROBE_FUNCTION_HEADER: String = "func _probe() -> void:\n\t"
const RECEIVER_SOURCE: String = (
	"extends Node2D\n\n"
	+ "func _on_broadcast_game_over(content: Variant = null) -> void:\n"
	+ "\tprint(content)\n"
)

var _assert_true: Callable
var _assert_equals: Callable
var _catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()


func run_checks(assert_true: Callable, assert_equals: Callable) -> void:
	_assert_true = assert_true
	_assert_equals = assert_equals
	_verify_every_eligible_preset_round_trips()
	_verify_common_code_stays_core()
	_verify_receiver_function_becomes_hat()


func _verify_every_eligible_preset_round_trips() -> void:
	var unrecognized_lines: PackedStringArray = []
	var eligible_template_count: int = 0
	for template_id: String in _catalog.templates_by_id:
		var template: BetterDotBlocksTemplate = _catalog.templates_by_id[template_id]
		if BetterDotBlocksPresetStatementMatcher.create_candidate(template) == null:
			continue
		eligible_template_count += 1
		if not _is_recognized_with_exact_round_trip(template):
			unrecognized_lines.append(template_id)
	_assert_true.call(eligible_template_count > 200, "Most single-line presets are recognizable")
	_assert_equals.call(unrecognized_lines, PackedStringArray(), "Every recognizable preset line parses back into its block and round-trips")


func _is_recognized_with_exact_round_trip(template: BetterDotBlocksTemplate) -> bool:
	var line: String = template.format.code_pattern
	for socket_index: int in template.format.default_socket_values.size():
		line = line.replace("{%d}" % socket_index, template.format.default_socket_values[socket_index])
	var is_header: bool = template.structure.has_indent_body
	var source: String = "extends %s\n" % _read_script_node_type(template) + (line + "\n\tpass\n" if is_header else PROBE_FUNCTION_HEADER + line + "\n")
	var parse_result: BetterDotBlocksGdscriptParser.ParseResult = BetterDotBlocksGdscriptParser.new().parse_source(source, _catalog, 1)
	var parsed_node: BetterDotBlocksNode = parse_result.root_blocks[1]
	if not is_header:
		parsed_node = parsed_node.structure.child_blocks[0]
	var serialized_source: String = BetterDotBlocksGdscriptSerializer.new().serialize_blocks(parse_result.root_blocks)
	var is_round_trip_exact: bool = serialized_source.strip_edges(false, true) == source.strip_edges(false, true)
	# Node types often share a block's code, so any preset with the same code pattern is the right match.
	var matched_template: BetterDotBlocksTemplate = _catalog.templates_by_id.get(parsed_node.identity.template_id)
	var is_same_block: bool = matched_template != null and matched_template.format.code_pattern == template.format.code_pattern
	return is_same_block and is_round_trip_exact


## Presets for one node type are tried first in scripts of that type, so each line is probed in a
## script its block was written for.
func _read_script_node_type(template: BetterDotBlocksTemplate) -> String:
	var category: BetterDotBlocksPaletteCategory = _catalog.categories_by_id.get(template.identity.category_id)
	var is_typed_category: bool = category != null and category.node_filter_tag != BetterDotBlocksPaletteCategory.FILTER_TAG_CUSTOM
	return category.node_filter_tag if is_typed_category else "Node2D"


func _verify_common_code_stays_core() -> void:
	var expected_template_ids_by_line: Dictionary = {
		"print(\"hi\")": BetterDotBlocksPaletteCatalog.TEMPLATE_PRINT,
		"move_and_slide()": BetterDotBlocksPaletteCatalog.TEMPLATE_CALL_STATEMENT,
		"velocity = Vector2.ZERO": BetterDotBlocksPaletteCatalog.TEMPLATE_ASSIGN,
	}
	for line: String in expected_template_ids_by_line:
		_assert_equals.call(_parse_single_statement(line).identity.template_id, expected_template_ids_by_line[line], "`%s` keeps its core block" % line)
	_assert_true.call(
		_parse_single_statement("position.x = 10").identity.template_id.begins_with("yaml_motion"),
		"A line written by a Motion block reopens as that block"
	)


func _verify_receiver_function_becomes_hat() -> void:
	var parse_result: BetterDotBlocksGdscriptParser.ParseResult = BetterDotBlocksGdscriptParser.new().parse_source(RECEIVER_SOURCE, _catalog, 1)
	var receiver_node: BetterDotBlocksNode = parse_result.root_blocks[2]
	var receiver_template: BetterDotBlocksTemplate = _catalog.templates_by_id.get(receiver_node.identity.template_id)
	_assert_true.call(
		receiver_template != null and receiver_template.format.code_pattern.begins_with("func _on_broadcast_"),
		"A broadcast receiver function reopens as the `when I receive` block"
	)
	_assert_equals.call(receiver_node.content.sockets[0].current_text, "game_over", "The receiver keeps its message name")
	_assert_equals.call(receiver_node.structure.child_blocks.size(), 1, "The receiver keeps its body")
	var serialized_source: String = BetterDotBlocksGdscriptSerializer.new().serialize_blocks(parse_result.root_blocks)
	_assert_equals.call(serialized_source, RECEIVER_SOURCE, "The receiver round-trips exactly")


func _parse_single_statement(line: String) -> BetterDotBlocksNode:
	var source: String = "extends Node2D\n" + PROBE_FUNCTION_HEADER + line + "\n"
	var parse_result: BetterDotBlocksGdscriptParser.ParseResult = BetterDotBlocksGdscriptParser.new().parse_source(source, _catalog, 1)
	return parse_result.root_blocks[1].structure.child_blocks[0]
