@tool
class_name BetterDotBlocksGdscriptAdapter
extends BetterDotBlocksLanguageAdapter
## GDScript implementation of BetterDotBlocksLanguageAdapter.

const LANGUAGE_IDENTIFIER: String = "gdscript"
const GDSCRIPT_EXTENSION: String = "gd"

var _parser: BetterDotBlocksGdscriptParser = BetterDotBlocksGdscriptParser.new()
var _serializer: BetterDotBlocksGdscriptSerializer = BetterDotBlocksGdscriptSerializer.new()
var _last_highest_node_id: int = 0


func get_language_identifier() -> String:
	return LANGUAGE_IDENTIFIER


func supports_script(script: Script) -> bool:
	if script == null:
		return false
	if script is GDScript:
		return true
	return script.resource_path.get_extension().to_lower() == GDSCRIPT_EXTENSION


func parse_source_into_blocks(
	source_code: String,
	catalog: BetterDotBlocksPaletteCatalog,
	starting_node_id: int = 1
) -> Array[BetterDotBlocksNode]:
	var parse_result: BetterDotBlocksGdscriptParser.ParseResult = _parser.parse_source(
		source_code,
		catalog,
		starting_node_id
	)
	_last_highest_node_id = parse_result.highest_node_id
	return parse_result.root_blocks


func get_last_highest_node_id() -> int:
	return _last_highest_node_id


func serialize_blocks_into_source(root_blocks: Array[BetterDotBlocksNode]) -> String:
	return _serializer.serialize_blocks(root_blocks)
