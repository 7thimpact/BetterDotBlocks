@tool
class_name BetterDotBlocksVariableTypingEditor
extends RefCounted
## Switches a var/const block between untyped (=), inferred (:=) and explicitly typed (: Type =).

const TYPING_UNTYPED: String = "="
const TYPING_INFERRED: String = ":="
## Offered in the block's Type menu after the guessed type; any other name can be typed in the type socket.
const COMMON_TYPE_NAMES: Array[String] = [
	"int", "float", "bool", "String", "Vector2", "Vector3", "Color", "Array", "Dictionary", "Node",
]
const RETYPABLE_TEMPLATE_IDS: Array[String] = [
	BetterDotBlocksPaletteCatalog.TEMPLATE_VAR_DECLARE,
	BetterDotBlocksPaletteCatalog.TEMPLATE_VAR_INFERRED,
	BetterDotBlocksPaletteCatalog.TEMPLATE_VAR_TYPED,
	BetterDotBlocksPaletteCatalog.TEMPLATE_CONST_DECLARE,
]
const FALLBACK_TYPE_NAME: String = "Variant"

var _tree_editor: BetterDotBlocksTreeEditor = BetterDotBlocksTreeEditor.new()


## Only plain `var name = value` style lines; annotated or value-less declarations keep their text.
static func is_retypable(block_node: BetterDotBlocksNode) -> bool:
	if block_node == null or not RETYPABLE_TEMPLATE_IDS.has(block_node.identity.template_id):
		return false
	var keyword: String = _read_keyword(block_node)
	return (keyword == "var" or keyword == "const") and block_node.content.sockets.size() >= 2


## The current typing: TYPING_UNTYPED, TYPING_INFERRED, or the explicit type name.
static func read_typing(block_node: BetterDotBlocksNode) -> String:
	if block_node.content.code_pattern.contains(":="):
		return TYPING_INFERRED
	if block_node.content.sockets.size() >= 3:
		return block_node.content.sockets[1].current_text.strip_edges()
	return TYPING_UNTYPED


## Best guess at a value's type for the "Typed" menu entry: int for 0, String for "x", and so on.
static func guess_type_name(value_code: String) -> String:
	var trimmed_value: String = value_code.strip_edges()
	if trimmed_value.is_valid_int():
		return "int"
	if trimmed_value.is_valid_float():
		return "float"
	if trimmed_value == "true" or trimmed_value == "false":
		return "bool"
	if trimmed_value.begins_with("\"") or trimmed_value.begins_with("'"):
		return "String"
	if trimmed_value.begins_with("["):
		return "Array"
	if trimmed_value.begins_with("{"):
		return "Dictionary"
	var constructor_name: String = trimmed_value.get_slice("(", 0).get_slice(".", 0)
	if ClassDB.class_exists(constructor_name) or _is_builtin_type_name(constructor_name):
		return constructor_name
	return FALLBACK_TYPE_NAME


static func build_retyped_line(block_node: BetterDotBlocksNode, typing: String) -> String:
	var sockets: Array[BetterDotBlocksSocketData] = block_node.content.sockets
	var keyword: String = _read_keyword(block_node)
	var variable_name: String = BetterDotBlocksGdscriptSerializer.format_socket_code(sockets[0])
	var value_code: String = BetterDotBlocksGdscriptSerializer.format_socket_code(sockets[sockets.size() - 1])
	if typing == TYPING_UNTYPED:
		return "%s %s = %s" % [keyword, variable_name, value_code]
	if typing == TYPING_INFERRED:
		return "%s %s := %s" % [keyword, variable_name, value_code]
	return "%s %s: %s = %s" % [keyword, variable_name, typing.strip_edges(), value_code]


## Rebuilds the line through the parser, so the new block is exactly what the text would parse to.
func retype_variable(
	workspace: BetterDotBlocksWorkspaceState,
	node_id: int,
	typing: String,
	palette_catalog: BetterDotBlocksPaletteCatalog
) -> bool:
	var block_node: BetterDotBlocksNode = _tree_editor.find_node_by_id(workspace.document.root_blocks, node_id)
	if not is_retypable(block_node) or typing.strip_edges().is_empty():
		return false
	if read_typing(block_node) == typing:
		return false
	var location: BetterDotBlocksTreeEditor.LocatedBlockParent = _tree_editor.locate_block_parent(workspace, node_id)
	if location == null:
		return false
	var parser: BetterDotBlocksGdscriptParser = BetterDotBlocksGdscriptParser.new()
	var parse_result: BetterDotBlocksGdscriptParser.ParseResult = parser.parse_source(
		build_retyped_line(block_node, typing),
		palette_catalog,
		workspace.document.next_node_id
	)
	if parse_result.root_blocks.size() != 1:
		return false
	workspace.document.next_node_id = parse_result.highest_node_id + 1
	parse_result.root_blocks[0].content.trailing_comment = block_node.content.trailing_comment
	location.parent_list[location.index_in_parent] = parse_result.root_blocks[0]
	if workspace.document.selected_node_id == node_id:
		workspace.document.selected_node_id = parse_result.root_blocks[0].identity.node_id
	return true


static func _read_keyword(block_node: BetterDotBlocksNode) -> String:
	return block_node.content.code_pattern.strip_edges().get_slice(" ", 0)


static func _is_builtin_type_name(candidate_name: String) -> bool:
	for type_index: int in range(TYPE_MAX):
		if type_string(type_index) == candidate_name:
			return true
	return false
