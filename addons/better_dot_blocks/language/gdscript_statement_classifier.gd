@tool
class_name BetterDotBlocksGdscriptClassifier
extends RefCounted
## Classifies a single logical GDScript statement into a typed BetterDotBlocksNode.

const TAB_WIDTH_COLUMNS: int = 4


func classify_statement(
	assigned_node_id: int,
	statement_text: String,
	has_indented_suite_hint: bool,
	catalog: BetterDotBlocksPaletteCatalog
) -> BetterDotBlocksNode:
	if statement_text.contains("\n"):
		return _build_raw_node(assigned_node_id, statement_text, false, catalog)

	if statement_text.begins_with("#"):
		return _classify_comment(assigned_node_id, statement_text, catalog)

	if _has_trailing_inline_comment(statement_text):
		return _build_raw_node(assigned_node_id, statement_text, has_indented_suite_hint, catalog)

	if has_indented_suite_hint or statement_text.ends_with(":"):
		return _classify_compound_header(assigned_node_id, statement_text, catalog)

	var keyword_match: BetterDotBlocksNode = _try_classify_keyword_statement(
		assigned_node_id,
		statement_text,
		catalog
	)
	if keyword_match != null:
		return keyword_match

	var declaration_match: BetterDotBlocksNode = _try_classify_declaration(
		assigned_node_id,
		statement_text,
		catalog
	)
	if declaration_match != null:
		return declaration_match

	var call_or_assign_match: BetterDotBlocksNode = _try_classify_call_or_assignment(
		assigned_node_id,
		statement_text,
		catalog
	)
	if call_or_assign_match != null:
		return call_or_assign_match

	return _build_raw_node(assigned_node_id, statement_text, false, catalog)


func _classify_comment(
	assigned_node_id: int,
	statement_text: String,
	catalog: BetterDotBlocksPaletteCatalog
) -> BetterDotBlocksNode:
	if statement_text.begins_with("# ") and not statement_text.begins_with("##"):
		var comment_body: String = statement_text.substr(2)
		return _instantiate_with_values(
			assigned_node_id,
			BetterDotBlocksPaletteCatalog.TEMPLATE_COMMENT,
			[comment_body],
			catalog
		)
	return _build_raw_node(assigned_node_id, statement_text, false, catalog)


func _classify_compound_header(
	assigned_node_id: int,
	statement_text: String,
	catalog: BetterDotBlocksPaletteCatalog
) -> BetterDotBlocksNode:
	if statement_text == "else:":
		return _instantiate_with_values(
			assigned_node_id,
			BetterDotBlocksPaletteCatalog.TEMPLATE_ELSE,
			[],
			catalog
		)
	if statement_text.begins_with("if ") and statement_text.ends_with(":"):
		var condition_text: String = statement_text.substr(3, statement_text.length() - 4)
		return _instantiate_with_values(
			assigned_node_id,
			BetterDotBlocksPaletteCatalog.TEMPLATE_IF,
			[condition_text],
			catalog
		)
	if statement_text.begins_with("elif ") and statement_text.ends_with(":"):
		var elif_condition: String = statement_text.substr(5, statement_text.length() - 6)
		return _instantiate_with_values(
			assigned_node_id,
			BetterDotBlocksPaletteCatalog.TEMPLATE_ELIF,
			[elif_condition],
			catalog
		)
	if statement_text.begins_with("while ") and statement_text.ends_with(":"):
		var while_condition: String = statement_text.substr(6, statement_text.length() - 7)
		return _instantiate_with_values(
			assigned_node_id,
			BetterDotBlocksPaletteCatalog.TEMPLATE_WHILE,
			[while_condition],
			catalog
		)
	if statement_text.begins_with("for ") and statement_text.ends_with(":"):
		return _classify_for_header(assigned_node_id, statement_text, catalog)
	if statement_text.begins_with("func ") and statement_text.ends_with(":"):
		return _classify_function_header(assigned_node_id, statement_text, catalog)
	return _build_raw_node(assigned_node_id, statement_text, true, catalog)


func _classify_for_header(
	assigned_node_id: int,
	statement_text: String,
	catalog: BetterDotBlocksPaletteCatalog
) -> BetterDotBlocksNode:
	var body_without_colon: String = statement_text.substr(4, statement_text.length() - 5)
	var in_separator_position: int = body_without_colon.find(" in ")
	if in_separator_position <= 0:
		return _build_raw_node(assigned_node_id, statement_text, true, catalog)
	var iterator_name: String = body_without_colon.substr(0, in_separator_position)
	var iterable_expression: String = body_without_colon.substr(in_separator_position + 4)
	return _instantiate_with_values(
		assigned_node_id,
		BetterDotBlocksPaletteCatalog.TEMPLATE_FOR,
		[iterator_name, iterable_expression],
		catalog
	)


func _classify_function_header(
	assigned_node_id: int,
	statement_text: String,
	catalog: BetterDotBlocksPaletteCatalog
) -> BetterDotBlocksNode:
	if statement_text == "func _ready() -> void:":
		return _instantiate_with_values(
			assigned_node_id,
			BetterDotBlocksPaletteCatalog.TEMPLATE_FUNC_READY,
			[],
			catalog
		)
	var signature_body: String = statement_text.substr(5, statement_text.length() - 6)
	var open_parenthesis_index: int = signature_body.find("(")
	var close_parenthesis_index: int = signature_body.rfind(")")
	if open_parenthesis_index <= 0 or close_parenthesis_index < open_parenthesis_index:
		return _build_raw_node(assigned_node_id, statement_text, true, catalog)

	var function_name: String = signature_body.substr(0, open_parenthesis_index)
	var parameter_list: String = signature_body.substr(
		open_parenthesis_index + 1,
		close_parenthesis_index - open_parenthesis_index - 1
	)
	var suffix_after_parenthesis: String = signature_body.substr(close_parenthesis_index + 1)
	if suffix_after_parenthesis.is_empty():
		return _instantiate_with_values(
			assigned_node_id,
			BetterDotBlocksPaletteCatalog.TEMPLATE_FUNC_CUSTOM,
			[function_name, parameter_list],
			catalog
		)
	if suffix_after_parenthesis.begins_with(" -> "):
		var return_type_name: String = suffix_after_parenthesis.substr(4)
		return _build_typed_function_node(
			assigned_node_id,
			function_name,
			parameter_list,
			return_type_name
		)
	return _build_raw_node(assigned_node_id, statement_text, true, catalog)


func _build_typed_function_node(
	assigned_node_id: int,
	function_name: String,
	parameter_list: String,
	return_type_name: String
) -> BetterDotBlocksNode:
	var typed_node: BetterDotBlocksNode = BetterDotBlocksNode.new()
	typed_node.identity.node_id = assigned_node_id
	typed_node.identity.template_id = BetterDotBlocksPaletteCatalog.TEMPLATE_FUNC_CUSTOM
	typed_node.identity.category_id = BetterDotBlocksPaletteCatalog.CATEGORY_FUNCTIONS
	typed_node.content.shape_kind = BetterDotBlocksTemplate.ShapeKind.COMPOUND_INDENT
	typed_node.content.label_segments = ["func ", "(", ") -> ", ":"]
	typed_node.content.code_pattern = "func {0}({1}) -> {2}:"
	typed_node.content.sockets = [
		BetterDotBlocksSocketData.new("socket_0", "function_name", function_name),
		BetterDotBlocksSocketData.new("socket_1", "parameters", parameter_list),
		BetterDotBlocksSocketData.new("socket_2", "void", return_type_name),
	]
	typed_node.structure.has_indent_body = true
	return typed_node


func _try_classify_keyword_statement(
	assigned_node_id: int,
	statement_text: String,
	catalog: BetterDotBlocksPaletteCatalog
) -> BetterDotBlocksNode:
	if statement_text == "pass":
		return _instantiate_with_values(assigned_node_id, BetterDotBlocksPaletteCatalog.TEMPLATE_PASS, [], catalog)
	if statement_text == "break":
		return _instantiate_with_values(assigned_node_id, BetterDotBlocksPaletteCatalog.TEMPLATE_BREAK, [], catalog)
	if statement_text == "continue":
		return _instantiate_with_values(assigned_node_id, BetterDotBlocksPaletteCatalog.TEMPLATE_CONTINUE, [], catalog)
	if statement_text == "return":
		return _instantiate_with_values(assigned_node_id, BetterDotBlocksPaletteCatalog.TEMPLATE_RETURN_VOID, [], catalog)
	if statement_text.begins_with("return "):
		var return_expression: String = statement_text.substr(7)
		return _instantiate_with_values(
			assigned_node_id,
			BetterDotBlocksPaletteCatalog.TEMPLATE_RETURN_VALUE,
			[return_expression],
			catalog
		)
	if statement_text.begins_with("extends "):
		return _instantiate_with_values(
			assigned_node_id,
			BetterDotBlocksPaletteCatalog.TEMPLATE_EXTENDS,
			[statement_text.substr(8)],
			catalog
		)
	if statement_text.begins_with("class_name "):
		return _instantiate_with_values(
			assigned_node_id,
			BetterDotBlocksPaletteCatalog.TEMPLATE_CLASS_NAME,
			[statement_text.substr(11)],
			catalog
		)
	return null


func _try_classify_declaration(
	assigned_node_id: int,
	statement_text: String,
	catalog: BetterDotBlocksPaletteCatalog
) -> BetterDotBlocksNode:
	if statement_text.begins_with("@export var "):
		return _parse_variable_body(
			assigned_node_id,
			statement_text.substr(12),
			"@export var ",
			BetterDotBlocksPaletteCatalog.TEMPLATE_EXPORT_VAR,
			catalog
		)
	if statement_text.begins_with("var "):
		return _parse_variable_body(
			assigned_node_id,
			statement_text.substr(4),
			"var ",
			BetterDotBlocksPaletteCatalog.TEMPLATE_VAR_DECLARE,
			catalog
		)
	if statement_text.begins_with("const "):
		return _parse_variable_body(
			assigned_node_id,
			statement_text.substr(6),
			"const ",
			BetterDotBlocksPaletteCatalog.TEMPLATE_CONST_DECLARE,
			catalog
		)
	return null


func _parse_variable_body(
	assigned_node_id: int,
	declaration_body: String,
	keyword_prefix: String,
	untyped_template_id: String,
	catalog: BetterDotBlocksPaletteCatalog
) -> BetterDotBlocksNode:
	var equals_index: int = _find_top_level_assignment_index(declaration_body)
	if equals_index <= 0:
		return null
	var left_side: String = declaration_body.substr(0, equals_index).strip_edges()
	var right_side: String = declaration_body.substr(equals_index + 1).strip_edges()
	var colon_index: int = left_side.find(":")
	if colon_index < 0:
		return _instantiate_with_values(assigned_node_id, untyped_template_id, [left_side, right_side], catalog)

	var variable_name: String = left_side.substr(0, colon_index).strip_edges()
	var explicit_type: String = left_side.substr(colon_index + 1).strip_edges()
	if explicit_type.is_empty():
		return null
	return _build_typed_declaration_node(assigned_node_id, keyword_prefix, variable_name, explicit_type, right_side)


func _build_typed_declaration_node(
	assigned_node_id: int,
	keyword_prefix: String,
	variable_name: String,
	explicit_type: String,
	initial_value: String
) -> BetterDotBlocksNode:
	var declaration_node: BetterDotBlocksNode = BetterDotBlocksNode.new()
	declaration_node.identity.node_id = assigned_node_id
	declaration_node.identity.template_id = BetterDotBlocksPaletteCatalog.TEMPLATE_VAR_TYPED
	declaration_node.identity.category_id = BetterDotBlocksPaletteCatalog.CATEGORY_VARIABLES
	declaration_node.content.shape_kind = BetterDotBlocksTemplate.ShapeKind.STATEMENT
	declaration_node.content.label_segments = [keyword_prefix, ": ", " = ", ""]
	declaration_node.content.code_pattern = keyword_prefix + "{0}: {1} = {2}"
	declaration_node.content.sockets = [
		BetterDotBlocksSocketData.new("socket_0", "name", variable_name),
		BetterDotBlocksSocketData.new("socket_1", "Type", explicit_type),
		BetterDotBlocksSocketData.new("socket_2", "value", initial_value),
	]
	return declaration_node


func _try_classify_call_or_assignment(
	assigned_node_id: int,
	statement_text: String,
	catalog: BetterDotBlocksPaletteCatalog
) -> BetterDotBlocksNode:
	var equals_index: int = _find_top_level_assignment_index(statement_text)
	if equals_index > 0:
		var target_expression: String = statement_text.substr(0, equals_index).strip_edges()
		var assigned_expression: String = statement_text.substr(equals_index + 1).strip_edges()
		return _instantiate_with_values(
			assigned_node_id,
			BetterDotBlocksPaletteCatalog.TEMPLATE_ASSIGN,
			[target_expression, assigned_expression],
			catalog
		)
	return _try_classify_single_call(assigned_node_id, statement_text, catalog)


func _try_classify_single_call(
	assigned_node_id: int,
	statement_text: String,
	catalog: BetterDotBlocksPaletteCatalog
) -> BetterDotBlocksNode:
	if not statement_text.ends_with(")"):
		return null
	var open_parenthesis_index: int = _find_matching_top_level_call_open(statement_text)
	if open_parenthesis_index <= 0:
		return null
	var callable_name: String = statement_text.substr(0, open_parenthesis_index)
	if not _is_simple_callable_path(callable_name):
		return null
	var arguments_text: String = statement_text.substr(
		open_parenthesis_index + 1,
		statement_text.length() - open_parenthesis_index - 2
	)
	if callable_name == "print":
		return _instantiate_with_values(assigned_node_id, BetterDotBlocksPaletteCatalog.TEMPLATE_PRINT, [arguments_text], catalog)
	if callable_name == "printerr":
		return _instantiate_with_values(assigned_node_id, BetterDotBlocksPaletteCatalog.TEMPLATE_PRINTERR, [arguments_text], catalog)
	if callable_name == "push_warning":
		return _instantiate_with_values(assigned_node_id, BetterDotBlocksPaletteCatalog.TEMPLATE_PUSH_WARNING, [arguments_text], catalog)
	return _instantiate_with_values(
		assigned_node_id,
		BetterDotBlocksPaletteCatalog.TEMPLATE_CALL_STATEMENT,
		[callable_name, arguments_text],
		catalog
	)


func _instantiate_with_values(
	assigned_node_id: int,
	template_id: String,
	socket_values: Array[String],
	catalog: BetterDotBlocksPaletteCatalog
) -> BetterDotBlocksNode:
	var template: BetterDotBlocksTemplate = catalog.find_template_by_id(template_id)
	var created_node: BetterDotBlocksNode = BetterDotBlocksNode.create_from_template(assigned_node_id, template)
	var sockets: Array[BetterDotBlocksSocketData] = created_node.content.sockets
	var assigned_count: int = mini(sockets.size(), socket_values.size())
	for socket_index in range(assigned_count):
		var socket_entry: BetterDotBlocksSocketData = sockets[socket_index]
		socket_entry.current_text = socket_values[socket_index]
	return created_node


func _build_raw_node(
	assigned_node_id: int,
	raw_statement: String,
	has_indent_body: bool,
	catalog: BetterDotBlocksPaletteCatalog
) -> BetterDotBlocksNode:
	var raw_node: BetterDotBlocksNode = _instantiate_with_values(
		assigned_node_id,
		BetterDotBlocksPaletteCatalog.TEMPLATE_RAW_CODE,
		[raw_statement],
		catalog
	)
	if has_indent_body:
		raw_node.content.shape_kind = BetterDotBlocksTemplate.ShapeKind.COMPOUND_INDENT
		raw_node.structure.has_indent_body = true
	return raw_node


func _find_top_level_assignment_index(expression_text: String) -> int:
	var nesting_depth: int = 0
	var active_quote: String = ""
	var text_length: int = expression_text.length()
	for character_index in range(text_length):
		var current_character: String = expression_text[character_index]
		active_quote = _advance_quote_state(expression_text, character_index, active_quote)
		if not active_quote.is_empty():
			continue
		nesting_depth += _bracket_delta(current_character)
		if nesting_depth == 0 and _is_standalone_equals(expression_text, character_index):
			return character_index
	return -1


func _is_standalone_equals(expression_text: String, character_index: int) -> bool:
	if expression_text[character_index] != "=":
		return false
	var previous_character: String = expression_text[character_index - 1] if character_index > 0 else ""
	var next_character: String = expression_text[character_index + 1] if character_index + 1 < expression_text.length() else ""
	if previous_character in ["=", "!", "<", ">", ":", "+", "-", "*", "/", "%"]:
		return false
	return next_character != "="


func _find_matching_top_level_call_open(statement_text: String) -> int:
	var nesting_depth: int = 0
	var active_quote: String = ""
	var first_open_index: int = -1
	var last_index: int = statement_text.length() - 1
	for character_index in range(statement_text.length()):
		var current_character: String = statement_text[character_index]
		active_quote = _advance_quote_state(statement_text, character_index, active_quote)
		if not active_quote.is_empty():
			continue
		if current_character == "(" and nesting_depth == 0 and first_open_index < 0:
			first_open_index = character_index
		nesting_depth += _bracket_delta(current_character)
		if first_open_index >= 0 and nesting_depth == 0 and character_index < last_index:
			return -1
	return first_open_index


func _has_trailing_inline_comment(statement_text: String) -> bool:
	var active_quote: String = ""
	for character_index in range(statement_text.length()):
		active_quote = _advance_quote_state(statement_text, character_index, active_quote)
		if active_quote.is_empty() and statement_text[character_index] == "#":
			return true
	return false


func _is_simple_callable_path(callable_name: String) -> bool:
	if callable_name.is_empty():
		return false
	for character_index in range(callable_name.length()):
		var current_character: String = callable_name[character_index]
		var is_identifier_character: bool = (
			current_character == "_"
			or current_character == "."
			or (current_character >= "a" and current_character <= "z")
			or (current_character >= "A" and current_character <= "Z")
			or (current_character >= "0" and current_character <= "9")
		)
		if not is_identifier_character:
			return false
	return true


static func _advance_quote_state(
	text: String,
	character_index: int,
	active_quote: String
) -> String:
	var current_character: String = text[character_index]
	if current_character != '"' and current_character != "'":
		return active_quote
	if character_index > 0 and text[character_index - 1] == "\\":
		return active_quote
	if active_quote.is_empty():
		return current_character
	if active_quote == current_character:
		return ""
	return active_quote


static func _bracket_delta(current_character: String) -> int:
	if current_character in ["(", "[", "{"]:
		return 1
	if current_character in [")", "]", "}"]:
		return -1
	return 0
