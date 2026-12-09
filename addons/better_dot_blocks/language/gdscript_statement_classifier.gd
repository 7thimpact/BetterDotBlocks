@tool
class_name BetterDotBlocksGdscriptClassifier
extends RefCounted
## Classifies a single logical GDScript statement into a typed BetterDotBlocksNode.

const TAB_WIDTH_COLUMNS: int = 4

const COMMENT_CATEGORY_ID: String = "comment"
const COMMENT_LINE_PREFIX: String = "# "
const DOC_COMMENT_PREFIX: String = "##"

const KEYWORD_IF_PREFIX: String = "if "
const KEYWORD_ELIF_PREFIX: String = "elif "
const KEYWORD_ELSE_HEADER: String = "else:"
const KEYWORD_WHILE_PREFIX: String = "while "
const KEYWORD_FOR_PREFIX: String = "for "
const KEYWORD_FOR_IN_SEPARATOR: String = " in "
const KEYWORD_FUNCTION_PREFIX: String = "func "
const KEYWORD_READY_HEADER: String = "func _ready() -> void:"
const KEYWORD_RETURN_ARROW: String = " -> "

const KEYWORD_PASS: String = "pass"
const KEYWORD_BREAK: String = "break"
const KEYWORD_CONTINUE: String = "continue"
const KEYWORD_RETURN_VOID: String = "return"
const KEYWORD_RETURN_PREFIX: String = "return "
const KEYWORD_AWAIT_PREFIX: String = "await "
const KEYWORD_EXTENDS_PREFIX: String = "extends "
const KEYWORD_CLASS_NAME_PREFIX: String = "class_name "

const KEYWORD_EXPORT_VAR_PREFIX: String = "@export var "
const KEYWORD_VAR_PREFIX: String = "var "
const KEYWORD_CONST_PREFIX: String = "const "

const TEMPLATE_AWAIT_ID: String = "control_await"
const TEMPLATE_PUSH_ERROR_ID: String = "push_error_message"
const TEMPLATE_INFERRED_VARIABLE_ID: String = "declare_inferred_variable"
const TEMPLATE_CHAINED_CALL_ID: String = "chained_call_statement"

const COMPOUND_ASSIGNMENT_ADD: String = "+="
const COMPOUND_ASSIGNMENT_SUBTRACT: String = "-="
const COMPOUND_ASSIGNMENT_MULTIPLY: String = "*="
const COMPOUND_ASSIGNMENT_DIVIDE: String = "/="

const TEMPLATE_COMPOUND_ADD_ID: String = "compound_assign_add"
const TEMPLATE_COMPOUND_SUBTRACT_ID: String = "compound_assign_subtract"
const TEMPLATE_COMPOUND_MULTIPLY_ID: String = "compound_assign_multiply"
const TEMPLATE_COMPOUND_DIVIDE_ID: String = "compound_assign_divide"

const INFERRED_OPERATOR_SYMBOL: String = ":="
const PADDED_INFERRED_SEPARATOR: String = " := "
const COMPACT_INFERRED_SEPARATOR: String = ":= "
const PADDED_ASSIGNMENT_SEPARATOR: String = " = "


class OperatorMatch extends RefCounted:
	var operator_index: int = -1
	var operator_symbol: String = ""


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
	var is_standard_comment: bool = (
		statement_text.begins_with(COMMENT_LINE_PREFIX)
		and not statement_text.begins_with(DOC_COMMENT_PREFIX)
	)
	if not is_standard_comment:
		return _build_raw_node(assigned_node_id, statement_text, false, catalog)

	var comment_body: String = statement_text.substr(COMMENT_LINE_PREFIX.length())
	var comment_node: BetterDotBlocksNode = _instantiate_with_values(
		assigned_node_id,
		BetterDotBlocksPaletteCatalog.TEMPLATE_COMMENT,
		[comment_body],
		catalog
	)
	comment_node.identity.category_id = COMMENT_CATEGORY_ID
	comment_node.content.shape_kind = BetterDotBlocksTemplate.ShapeKind.COMMENT_LINE
	return comment_node


func _classify_compound_header(
	assigned_node_id: int,
	statement_text: String,
	catalog: BetterDotBlocksPaletteCatalog
) -> BetterDotBlocksNode:
	if statement_text == KEYWORD_ELSE_HEADER:
		return _instantiate_with_values(
			assigned_node_id,
			BetterDotBlocksPaletteCatalog.TEMPLATE_ELSE,
			[],
			catalog
		)
	if statement_text.begins_with(KEYWORD_IF_PREFIX) and statement_text.ends_with(":"):
		var if_condition: String = _extract_header_clause(statement_text, KEYWORD_IF_PREFIX)
		return _instantiate_with_values(
			assigned_node_id,
			BetterDotBlocksPaletteCatalog.TEMPLATE_IF,
			[if_condition],
			catalog
		)
	if statement_text.begins_with(KEYWORD_ELIF_PREFIX) and statement_text.ends_with(":"):
		var elif_condition: String = _extract_header_clause(statement_text, KEYWORD_ELIF_PREFIX)
		return _instantiate_with_values(
			assigned_node_id,
			BetterDotBlocksPaletteCatalog.TEMPLATE_ELIF,
			[elif_condition],
			catalog
		)
	if statement_text.begins_with(KEYWORD_WHILE_PREFIX) and statement_text.ends_with(":"):
		var while_condition: String = _extract_header_clause(statement_text, KEYWORD_WHILE_PREFIX)
		return _instantiate_with_values(
			assigned_node_id,
			BetterDotBlocksPaletteCatalog.TEMPLATE_WHILE,
			[while_condition],
			catalog
		)
	if statement_text.begins_with(KEYWORD_FOR_PREFIX) and statement_text.ends_with(":"):
		return _classify_for_header(assigned_node_id, statement_text, catalog)
	if statement_text.begins_with(KEYWORD_FUNCTION_PREFIX) and statement_text.ends_with(":"):
		return _classify_function_header(assigned_node_id, statement_text, catalog)
	return _build_raw_node(assigned_node_id, statement_text, true, catalog)


func _extract_header_clause(statement_text: String, header_prefix: String) -> String:
	var prefix_length: int = header_prefix.length()
	var clause_length: int = statement_text.length() - prefix_length - 1
	return statement_text.substr(prefix_length, clause_length)


func _classify_for_header(
	assigned_node_id: int,
	statement_text: String,
	catalog: BetterDotBlocksPaletteCatalog
) -> BetterDotBlocksNode:
	var body_without_colon: String = _extract_header_clause(statement_text, KEYWORD_FOR_PREFIX)
	var in_separator_index: int = body_without_colon.find(KEYWORD_FOR_IN_SEPARATOR)
	if in_separator_index <= 0:
		return _build_raw_node(assigned_node_id, statement_text, true, catalog)
	var iterator_name: String = body_without_colon.substr(0, in_separator_index)
	var iterable_expression: String = body_without_colon.substr(
		in_separator_index + KEYWORD_FOR_IN_SEPARATOR.length()
	)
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
	if statement_text == KEYWORD_READY_HEADER:
		return _instantiate_with_values(
			assigned_node_id,
			BetterDotBlocksPaletteCatalog.TEMPLATE_FUNC_READY,
			[],
			catalog
		)
	var signature_body: String = _extract_header_clause(statement_text, KEYWORD_FUNCTION_PREFIX)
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
	if suffix_after_parenthesis.begins_with(KEYWORD_RETURN_ARROW):
		var return_type_name: String = suffix_after_parenthesis.substr(KEYWORD_RETURN_ARROW.length())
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
	if statement_text == KEYWORD_PASS:
		return _instantiate_with_values(assigned_node_id, BetterDotBlocksPaletteCatalog.TEMPLATE_PASS, [], catalog)
	if statement_text == KEYWORD_BREAK:
		return _instantiate_with_values(assigned_node_id, BetterDotBlocksPaletteCatalog.TEMPLATE_BREAK, [], catalog)
	if statement_text == KEYWORD_CONTINUE:
		return _instantiate_with_values(assigned_node_id, BetterDotBlocksPaletteCatalog.TEMPLATE_CONTINUE, [], catalog)
	if statement_text == KEYWORD_RETURN_VOID:
		return _instantiate_with_values(assigned_node_id, BetterDotBlocksPaletteCatalog.TEMPLATE_RETURN_VOID, [], catalog)
	if statement_text.begins_with(KEYWORD_RETURN_PREFIX):
		var return_expression: String = statement_text.substr(KEYWORD_RETURN_PREFIX.length())
		return _instantiate_with_values(
			assigned_node_id,
			BetterDotBlocksPaletteCatalog.TEMPLATE_RETURN_VALUE,
			[return_expression],
			catalog
		)
	if statement_text.begins_with(KEYWORD_AWAIT_PREFIX):
		var awaited_expression: String = statement_text.substr(KEYWORD_AWAIT_PREFIX.length())
		if not awaited_expression.strip_edges().is_empty():
			return _build_await_node(assigned_node_id, awaited_expression)
	if statement_text.begins_with(KEYWORD_EXTENDS_PREFIX):
		return _instantiate_with_values(
			assigned_node_id,
			BetterDotBlocksPaletteCatalog.TEMPLATE_EXTENDS,
			[statement_text.substr(KEYWORD_EXTENDS_PREFIX.length())],
			catalog
		)
	if statement_text.begins_with(KEYWORD_CLASS_NAME_PREFIX):
		return _instantiate_with_values(
			assigned_node_id,
			BetterDotBlocksPaletteCatalog.TEMPLATE_CLASS_NAME,
			[statement_text.substr(KEYWORD_CLASS_NAME_PREFIX.length())],
			catalog
		)
	return null


func _build_await_node(
	assigned_node_id: int,
	awaited_expression: String
) -> BetterDotBlocksNode:
	var await_node: BetterDotBlocksNode = BetterDotBlocksNode.new()
	await_node.identity.node_id = assigned_node_id
	await_node.identity.template_id = TEMPLATE_AWAIT_ID
	await_node.identity.category_id = BetterDotBlocksPaletteCatalog.CATEGORY_CONTROL_FLOW
	await_node.content.shape_kind = BetterDotBlocksTemplate.ShapeKind.STATEMENT
	await_node.content.label_segments = ["await ", ""]
	await_node.content.code_pattern = "await {0}"
	await_node.content.sockets = [
		BetterDotBlocksSocketData.new("socket_0", "signal_or_coroutine", awaited_expression),
	]
	return await_node


func _try_classify_declaration(
	assigned_node_id: int,
	statement_text: String,
	catalog: BetterDotBlocksPaletteCatalog
) -> BetterDotBlocksNode:
	if statement_text.begins_with(KEYWORD_EXPORT_VAR_PREFIX):
		return _parse_variable_body(
			assigned_node_id,
			statement_text.substr(KEYWORD_EXPORT_VAR_PREFIX.length()),
			KEYWORD_EXPORT_VAR_PREFIX,
			BetterDotBlocksPaletteCatalog.TEMPLATE_EXPORT_VAR,
			catalog
		)
	if statement_text.begins_with(KEYWORD_VAR_PREFIX):
		return _parse_variable_body(
			assigned_node_id,
			statement_text.substr(KEYWORD_VAR_PREFIX.length()),
			KEYWORD_VAR_PREFIX,
			BetterDotBlocksPaletteCatalog.TEMPLATE_VAR_DECLARE,
			catalog
		)
	if statement_text.begins_with(KEYWORD_CONST_PREFIX):
		return _parse_variable_body(
			assigned_node_id,
			statement_text.substr(KEYWORD_CONST_PREFIX.length()),
			KEYWORD_CONST_PREFIX,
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
	var inferred_node: BetterDotBlocksNode = _try_parse_inferred_declaration(
		assigned_node_id,
		declaration_body,
		keyword_prefix
	)
	if inferred_node != null:
		return inferred_node

	var equals_index: int = _find_top_level_assignment_index(declaration_body)
	if equals_index <= 0:
		return null
	var left_side: String = declaration_body.substr(0, equals_index).strip_edges()
	var right_side: String = declaration_body.substr(equals_index + 1).strip_edges()
	var colon_index: int = left_side.find(":")
	if colon_index < 0:
		if left_side + PADDED_ASSIGNMENT_SEPARATOR + right_side != declaration_body:
			return null
		return _instantiate_with_values(
			assigned_node_id,
			untyped_template_id,
			[left_side, right_side],
			catalog
		)

	var variable_name: String = left_side.substr(0, colon_index).strip_edges()
	var explicit_type: String = left_side.substr(colon_index + 1).strip_edges()
	if explicit_type.is_empty():
		return null
	var reconstructed_typed: String = variable_name + ": " + explicit_type + PADDED_ASSIGNMENT_SEPARATOR + right_side
	if reconstructed_typed != declaration_body:
		return null
	return _build_typed_declaration_node(
		assigned_node_id,
		keyword_prefix,
		variable_name,
		explicit_type,
		right_side
	)


func _try_parse_inferred_declaration(
	assigned_node_id: int,
	declaration_body: String,
	keyword_prefix: String
) -> BetterDotBlocksNode:
	var inferred_index: int = _find_top_level_inferred_index(declaration_body)
	if inferred_index <= 0:
		return null
	var variable_name: String = declaration_body.substr(0, inferred_index).strip_edges()
	var initial_value: String = declaration_body.substr(
		inferred_index + INFERRED_OPERATOR_SYMBOL.length()
	).strip_edges()
	if not _is_simple_identifier(variable_name) or initial_value.is_empty():
		return null

	var inferred_separator: String = _resolve_inferred_separator(
		declaration_body,
		variable_name,
		initial_value
	)
	if inferred_separator.is_empty():
		return null
	return _build_inferred_declaration_node(
		assigned_node_id,
		keyword_prefix,
		inferred_separator,
		variable_name,
		initial_value
	)


func _resolve_inferred_separator(
	declaration_body: String,
	variable_name: String,
	initial_value: String
) -> String:
	if variable_name + PADDED_INFERRED_SEPARATOR + initial_value == declaration_body:
		return PADDED_INFERRED_SEPARATOR
	if variable_name + COMPACT_INFERRED_SEPARATOR + initial_value == declaration_body:
		return COMPACT_INFERRED_SEPARATOR
	return ""


func _build_inferred_declaration_node(
	assigned_node_id: int,
	keyword_prefix: String,
	inferred_separator: String,
	variable_name: String,
	initial_value: String
) -> BetterDotBlocksNode:
	var declaration_node: BetterDotBlocksNode = BetterDotBlocksNode.new()
	declaration_node.identity.node_id = assigned_node_id
	declaration_node.identity.template_id = TEMPLATE_INFERRED_VARIABLE_ID
	declaration_node.identity.category_id = BetterDotBlocksPaletteCatalog.CATEGORY_VARIABLES
	declaration_node.content.shape_kind = BetterDotBlocksTemplate.ShapeKind.STATEMENT
	declaration_node.content.label_segments = [keyword_prefix, inferred_separator, ""]
	declaration_node.content.code_pattern = keyword_prefix + "{0}" + inferred_separator + "{1}"
	declaration_node.content.sockets = [
		BetterDotBlocksSocketData.new("socket_0", "name", variable_name),
		BetterDotBlocksSocketData.new("socket_1", "value", initial_value),
	]
	return declaration_node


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
		if target_expression + PADDED_ASSIGNMENT_SEPARATOR + assigned_expression == statement_text:
			return _instantiate_with_values(
				assigned_node_id,
				BetterDotBlocksPaletteCatalog.TEMPLATE_ASSIGN,
				[target_expression, assigned_expression],
				catalog
			)

	var compound_assignment_node: BetterDotBlocksNode = _try_classify_compound_assignment(
		assigned_node_id,
		statement_text
	)
	if compound_assignment_node != null:
		return compound_assignment_node

	var single_call_node: BetterDotBlocksNode = _try_classify_single_call(
		assigned_node_id,
		statement_text,
		catalog
	)
	if single_call_node != null:
		return single_call_node

	return _try_classify_chained_method_call(assigned_node_id, statement_text)


func _try_classify_compound_assignment(
	assigned_node_id: int,
	statement_text: String
) -> BetterDotBlocksNode:
	var operator_match: OperatorMatch = _find_top_level_compound_assignment(statement_text)
	if operator_match == null or operator_match.operator_index <= 0:
		return null
	var operator_symbol: String = operator_match.operator_symbol
	var operator_index: int = operator_match.operator_index
	var left_target: String = statement_text.substr(0, operator_index).strip_edges()
	var right_expression: String = statement_text.substr(
		operator_index + operator_symbol.length()
	).strip_edges()
	if left_target.is_empty() or right_expression.is_empty():
		return null

	var padded_operator: String = " " + operator_symbol + " "
	if left_target + padded_operator + right_expression != statement_text:
		return null
	return _build_compound_assignment_node(
		assigned_node_id,
		operator_symbol,
		padded_operator,
		left_target,
		right_expression
	)


func _build_compound_assignment_node(
	assigned_node_id: int,
	operator_symbol: String,
	padded_operator: String,
	left_target: String,
	right_expression: String
) -> BetterDotBlocksNode:
	var compound_node: BetterDotBlocksNode = BetterDotBlocksNode.new()
	compound_node.identity.node_id = assigned_node_id
	compound_node.identity.template_id = _resolve_compound_template_id(operator_symbol)
	compound_node.identity.category_id = BetterDotBlocksPaletteCatalog.CATEGORY_VARIABLES
	compound_node.content.shape_kind = BetterDotBlocksTemplate.ShapeKind.STATEMENT
	compound_node.content.label_segments = ["", padded_operator, ""]
	compound_node.content.code_pattern = "{0}" + padded_operator + "{1}"
	compound_node.content.sockets = [
		BetterDotBlocksSocketData.new("socket_0", "target", left_target),
		BetterDotBlocksSocketData.new("socket_1", "value", right_expression),
	]
	return compound_node


func _resolve_compound_template_id(operator_symbol: String) -> String:
	if operator_symbol == COMPOUND_ASSIGNMENT_SUBTRACT:
		return TEMPLATE_COMPOUND_SUBTRACT_ID
	if operator_symbol == COMPOUND_ASSIGNMENT_MULTIPLY:
		return TEMPLATE_COMPOUND_MULTIPLY_ID
	if operator_symbol == COMPOUND_ASSIGNMENT_DIVIDE:
		return TEMPLATE_COMPOUND_DIVIDE_ID
	return TEMPLATE_COMPOUND_ADD_ID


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
		return _instantiate_with_values(
			assigned_node_id,
			BetterDotBlocksPaletteCatalog.TEMPLATE_PRINT,
			[arguments_text],
			catalog
		)
	if callable_name == "printerr":
		return _instantiate_with_values(
			assigned_node_id,
			BetterDotBlocksPaletteCatalog.TEMPLATE_PRINTERR,
			[arguments_text],
			catalog
		)
	if callable_name == "push_warning":
		return _instantiate_with_values(
			assigned_node_id,
			BetterDotBlocksPaletteCatalog.TEMPLATE_PUSH_WARNING,
			[arguments_text],
			catalog
		)
	if callable_name == "push_error":
		return _build_push_error_node(assigned_node_id, arguments_text)
	return _instantiate_with_values(
		assigned_node_id,
		BetterDotBlocksPaletteCatalog.TEMPLATE_CALL_STATEMENT,
		[callable_name, arguments_text],
		catalog
	)


func _build_push_error_node(
	assigned_node_id: int,
	arguments_text: String
) -> BetterDotBlocksNode:
	var push_error_node: BetterDotBlocksNode = BetterDotBlocksNode.new()
	push_error_node.identity.node_id = assigned_node_id
	push_error_node.identity.template_id = TEMPLATE_PUSH_ERROR_ID
	push_error_node.identity.category_id = BetterDotBlocksPaletteCatalog.CATEGORY_OUTPUT
	push_error_node.content.shape_kind = BetterDotBlocksTemplate.ShapeKind.STATEMENT
	push_error_node.content.label_segments = ["push_error(", ")"]
	push_error_node.content.code_pattern = "push_error({0})"
	push_error_node.content.sockets = [
		BetterDotBlocksSocketData.new("socket_0", '"error"', arguments_text),
	]
	return push_error_node


func _try_classify_chained_method_call(
	assigned_node_id: int,
	statement_text: String
) -> BetterDotBlocksNode:
	if not statement_text.ends_with(")"):
		return null
	var final_open_index: int = _find_final_top_level_call_open(statement_text)
	if final_open_index <= 0:
		return null
	var callable_prefix: String = statement_text.substr(0, final_open_index)
	var split_dot_index: int = _find_last_top_level_dot_index(callable_prefix)
	if split_dot_index <= 0:
		return null
	var receiver_expression: String = callable_prefix.substr(0, split_dot_index)
	var method_name: String = callable_prefix.substr(split_dot_index + 1)
	if not _is_simple_identifier(method_name):
		return null
	if not _is_valid_chained_receiver(receiver_expression):
		return null
	var arguments_text: String = statement_text.substr(
		final_open_index + 1,
		statement_text.length() - final_open_index - 2
	)
	return _build_chained_call_node(
		assigned_node_id,
		receiver_expression,
		method_name,
		arguments_text
	)


func _build_chained_call_node(
	assigned_node_id: int,
	receiver_expression: String,
	method_name: String,
	arguments_text: String
) -> BetterDotBlocksNode:
	var chained_node: BetterDotBlocksNode = BetterDotBlocksNode.new()
	chained_node.identity.node_id = assigned_node_id
	chained_node.identity.template_id = TEMPLATE_CHAINED_CALL_ID
	chained_node.identity.category_id = BetterDotBlocksPaletteCatalog.CATEGORY_FUNCTIONS
	chained_node.content.shape_kind = BetterDotBlocksTemplate.ShapeKind.STATEMENT
	chained_node.content.label_segments = ["", ".", "(", ")"]
	chained_node.content.code_pattern = "{0}.{1}({2})"
	chained_node.content.sockets = [
		BetterDotBlocksSocketData.new("socket_0", "receiver", receiver_expression),
		BetterDotBlocksSocketData.new("socket_1", "method", method_name),
		BetterDotBlocksSocketData.new("socket_2", "arguments", arguments_text),
	]
	return chained_node


func _instantiate_with_values(
	assigned_node_id: int,
	template_id: String,
	socket_values: Array[String],
	catalog: BetterDotBlocksPaletteCatalog
) -> BetterDotBlocksNode:
	var template: BetterDotBlocksTemplate = catalog.find_template_by_id(template_id)
	var created_node: BetterDotBlocksNode = BetterDotBlocksNode.create_from_template(
		assigned_node_id,
		template
	)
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


func _find_top_level_inferred_index(expression_text: String) -> int:
	var nesting_depth: int = 0
	var active_quote: String = ""
	var text_length: int = expression_text.length()
	for character_index in range(text_length):
		var next_quote: String = _advance_quote_state(expression_text, character_index, active_quote)
		var was_inside_quote: bool = not active_quote.is_empty() or not next_quote.is_empty()
		active_quote = next_quote
		if was_inside_quote:
			continue
		var current_character: String = expression_text[character_index]
		nesting_depth += _bracket_delta(current_character)
		if nesting_depth == 0 and _is_inferred_operator_at(expression_text, character_index):
			return character_index
	return -1


func _is_inferred_operator_at(expression_text: String, character_index: int) -> bool:
	if character_index + 1 >= expression_text.length():
		return false
	if expression_text.substr(character_index, 2) != INFERRED_OPERATOR_SYMBOL:
		return false
	var after_index: int = character_index + 2
	if after_index >= expression_text.length():
		return true
	return expression_text[after_index] != "="


func _find_top_level_assignment_index(expression_text: String) -> int:
	var nesting_depth: int = 0
	var active_quote: String = ""
	var text_length: int = expression_text.length()
	for character_index in range(text_length):
		var next_quote: String = _advance_quote_state(expression_text, character_index, active_quote)
		var was_inside_quote: bool = not active_quote.is_empty() or not next_quote.is_empty()
		active_quote = next_quote
		if was_inside_quote:
			continue
		var current_character: String = expression_text[character_index]
		nesting_depth += _bracket_delta(current_character)
		if nesting_depth == 0 and _is_standalone_equals(expression_text, character_index):
			return character_index
	return -1


func _is_standalone_equals(expression_text: String, character_index: int) -> bool:
	if expression_text[character_index] != "=":
		return false
	var previous_character: String = expression_text[character_index - 1] if character_index > 0 else ""
	var next_character: String = (
		expression_text[character_index + 1]
		if character_index + 1 < expression_text.length()
		else ""
	)
	if previous_character in ["=", "!", "<", ">", ":", "+", "-", "*", "/", "%", "&", "|", "^"]:
		return false
	return next_character != "="


func _find_top_level_compound_assignment(statement_text: String) -> OperatorMatch:
	var nesting_depth: int = 0
	var active_quote: String = ""
	var text_length: int = statement_text.length()
	for character_index in range(text_length):
		var next_quote: String = _advance_quote_state(statement_text, character_index, active_quote)
		var was_inside_quote: bool = not active_quote.is_empty() or not next_quote.is_empty()
		active_quote = next_quote
		if was_inside_quote:
			continue
		var current_character: String = statement_text[character_index]
		nesting_depth += _bracket_delta(current_character)
		if nesting_depth != 0:
			continue
		var matched_symbol: String = _match_compound_operator_at(statement_text, character_index)
		if not matched_symbol.is_empty():
			var match_result: OperatorMatch = OperatorMatch.new()
			match_result.operator_index = character_index
			match_result.operator_symbol = matched_symbol
			return match_result
	return null


func _match_compound_operator_at(statement_text: String, character_index: int) -> String:
	if character_index + 1 >= statement_text.length():
		return ""
	var candidate_pair: String = statement_text.substr(character_index, 2)
	var is_supported_pair: bool = candidate_pair in [
		COMPOUND_ASSIGNMENT_ADD,
		COMPOUND_ASSIGNMENT_SUBTRACT,
		COMPOUND_ASSIGNMENT_MULTIPLY,
		COMPOUND_ASSIGNMENT_DIVIDE,
	]
	if not is_supported_pair:
		return ""
	var previous_character: String = statement_text[character_index - 1] if character_index > 0 else ""
	if previous_character in ["*", "/"]:
		return ""
	var after_index: int = character_index + 2
	var following_character: String = (
		statement_text[after_index]
		if after_index < statement_text.length()
		else ""
	)
	if following_character == "=":
		return ""
	return candidate_pair


func _find_matching_top_level_call_open(statement_text: String) -> int:
	var nesting_depth: int = 0
	var active_quote: String = ""
	var first_open_index: int = -1
	var last_index: int = statement_text.length() - 1
	for character_index in range(statement_text.length()):
		var next_quote: String = _advance_quote_state(statement_text, character_index, active_quote)
		var was_inside_quote: bool = not active_quote.is_empty() or not next_quote.is_empty()
		active_quote = next_quote
		if was_inside_quote:
			continue
		var current_character: String = statement_text[character_index]
		if current_character == "(" and nesting_depth == 0 and first_open_index < 0:
			first_open_index = character_index
		nesting_depth += _bracket_delta(current_character)
		if first_open_index >= 0 and nesting_depth == 0 and character_index < last_index:
			return -1
	if not active_quote.is_empty() or nesting_depth != 0:
		return -1
	return first_open_index


func _find_final_top_level_call_open(statement_text: String) -> int:
	var nesting_depth: int = 0
	var active_quote: String = ""
	var final_open_index: int = -1
	for character_index in range(statement_text.length()):
		var next_quote: String = _advance_quote_state(statement_text, character_index, active_quote)
		var was_inside_quote: bool = not active_quote.is_empty() or not next_quote.is_empty()
		active_quote = next_quote
		if was_inside_quote:
			continue
		var current_character: String = statement_text[character_index]
		if nesting_depth == 0:
			final_open_index = _update_top_level_open_index(
				current_character,
				character_index,
				final_open_index
			)
		nesting_depth += _bracket_delta(current_character)
		if nesting_depth < 0:
			return -1
	if not active_quote.is_empty() or nesting_depth != 0:
		return -1
	return final_open_index


func _update_top_level_open_index(
	current_character: String,
	character_index: int,
	existing_open_index: int
) -> int:
	if current_character == "(":
		return character_index
	if current_character in ["[", "{"]:
		return -1
	return existing_open_index


func _find_last_top_level_dot_index(expression_text: String) -> int:
	var nesting_depth: int = 0
	var active_quote: String = ""
	var last_dot_index: int = -1
	for character_index in range(expression_text.length()):
		var next_quote: String = _advance_quote_state(expression_text, character_index, active_quote)
		var was_inside_quote: bool = not active_quote.is_empty() or not next_quote.is_empty()
		active_quote = next_quote
		if was_inside_quote:
			continue
		var current_character: String = expression_text[character_index]
		nesting_depth += _bracket_delta(current_character)
		if nesting_depth == 0 and current_character == ".":
			last_dot_index = character_index
	return last_dot_index


func _is_valid_chained_receiver(receiver_expression: String) -> bool:
	if receiver_expression.is_empty():
		return false
	var nesting_depth: int = 0
	var active_quote: String = ""
	for character_index in range(receiver_expression.length()):
		var next_quote: String = _advance_quote_state(receiver_expression, character_index, active_quote)
		var was_inside_quote: bool = not active_quote.is_empty() or not next_quote.is_empty()
		active_quote = next_quote
		if was_inside_quote:
			continue
		var current_character: String = receiver_expression[character_index]
		var bracket_change: int = _bracket_delta(current_character)
		if nesting_depth == 0 and bracket_change == 0 and not _is_allowed_receiver_root_character(current_character):
			return false
		nesting_depth += bracket_change
		if nesting_depth < 0:
			return false
	return active_quote.is_empty() and nesting_depth == 0


func _is_allowed_receiver_root_character(current_character: String) -> bool:
	if current_character in [".", "$", "%"]:
		return true
	return _is_identifier_body_character(current_character)


func _has_trailing_inline_comment(statement_text: String) -> bool:
	var active_quote: String = ""
	for character_index in range(statement_text.length()):
		var next_quote: String = _advance_quote_state(statement_text, character_index, active_quote)
		var was_inside_quote: bool = not active_quote.is_empty() or not next_quote.is_empty()
		active_quote = next_quote
		if not was_inside_quote and statement_text[character_index] == "#":
			return true
	return false


func _is_simple_identifier(identifier_text: String) -> bool:
	if identifier_text.is_empty():
		return false
	var first_character: String = identifier_text[0]
	var has_valid_start: bool = (
		first_character == "_"
		or (first_character >= "a" and first_character <= "z")
		or (first_character >= "A" and first_character <= "Z")
	)
	if not has_valid_start:
		return false
	for character_index in range(1, identifier_text.length()):
		if not _is_identifier_body_character(identifier_text[character_index]):
			return false
	return true


func _is_simple_callable_path(callable_name: String) -> bool:
	if callable_name.is_empty():
		return false
	if callable_name.begins_with(".") or callable_name.ends_with("."):
		return false
	for character_index in range(callable_name.length()):
		var current_character: String = callable_name[character_index]
		if current_character != "." and not _is_identifier_body_character(current_character):
			return false
	return true


func _is_identifier_body_character(current_character: String) -> bool:
	return (
		current_character == "_"
		or (current_character >= "a" and current_character <= "z")
		or (current_character >= "A" and current_character <= "Z")
		or (current_character >= "0" and current_character <= "9")
	)


static func _advance_quote_state(
	text: String,
	character_index: int,
	active_quote: String
) -> String:
	var current_character: String = text[character_index]
	if current_character != '"' and current_character != "'":
		return active_quote
	if not active_quote.is_empty() and _is_character_escaped(text, character_index):
		return active_quote
	if active_quote.is_empty():
		return current_character
	if active_quote == current_character:
		return ""
	return active_quote


static func _is_character_escaped(text: String, character_index: int) -> bool:
	var backslash_count: int = 0
	var scan_index: int = character_index - 1
	while scan_index >= 0 and text[scan_index] == "\\":
		backslash_count += 1
		scan_index -= 1
	return (backslash_count % 2) == 1


static func _bracket_delta(current_character: String) -> int:
	if current_character in ["(", "[", "{"]:
		return 1
	if current_character in [")", "]", "}"]:
		return -1
	return 0
