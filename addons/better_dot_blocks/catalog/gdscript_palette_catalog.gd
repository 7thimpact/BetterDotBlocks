@tool
class_name BetterDotBlocksPaletteCatalog
extends RefCounted
## Builds the six Droplet GDScript categories and lookup tables of block templates.

const CATEGORY_OUTPUT: String = "output"
const CATEGORY_VARIABLES: String = "variables"
const CATEGORY_FUNCTIONS: String = "functions"
const CATEGORY_LOGIC: String = "logic"
const CATEGORY_OPERATORS: String = "operators"
const CATEGORY_CONTROL_FLOW: String = "control_flow"
const CATEGORY_STRUCTURE: String = "structure"
## Script structure beyond statements: signals, enums, annotations, inner classes, match, properties.
const CATEGORY_CLASSES: String = "classes"

const TEMPLATE_PRINT: String = "print_message"
const TEMPLATE_PRINTERR: String = "print_error"
const TEMPLATE_PUSH_WARNING: String = "push_warning_message"

const TEMPLATE_EXTENDS: String = "extends_class"
const TEMPLATE_CLASS_NAME: String = "class_name_declaration"
const TEMPLATE_VAR_DECLARE: String = "declare_variable"
const TEMPLATE_VAR_TYPED: String = "declare_typed_variable"
const TEMPLATE_VAR_INFERRED: String = "declare_inferred_variable"
const TEMPLATE_EXPORT_VAR: String = "declare_export_variable"
const TEMPLATE_CONST_DECLARE: String = "declare_constant"
const TEMPLATE_ASSIGN: String = "assign_variable"

const TEMPLATE_FUNC_READY: String = "function_ready"
const TEMPLATE_FUNC_PROCESS: String = "function_process"
const TEMPLATE_FUNC_CUSTOM: String = "function_custom"
const TEMPLATE_RETURN_VALUE: String = "return_value"
const TEMPLATE_RETURN_VOID: String = "return_empty"
const TEMPLATE_CALL_STATEMENT: String = "call_statement"

const TEMPLATE_EQUALS: String = "logic_equals"
const TEMPLATE_NOT_EQUALS: String = "logic_not_equals"
const TEMPLATE_GREATER_THAN: String = "logic_greater_than"
const TEMPLATE_LESS_THAN: String = "logic_less_than"
const TEMPLATE_AND: String = "logic_and"
const TEMPLATE_OR: String = "logic_or"
const TEMPLATE_NOT: String = "logic_not"
const TEMPLATE_GREATER_OR_EQUAL: String = "logic_greater_or_equal"
const TEMPLATE_LESS_OR_EQUAL: String = "logic_less_or_equal"
const TEMPLATE_IN: String = "logic_in"
const TEMPLATE_NOT_IN: String = "logic_not_in"
const TEMPLATE_IS: String = "logic_is"
const TEMPLATE_IS_NOT: String = "logic_is_not"
## Every logic template id starts with this, which is how bool-producing blocks are recognized.
const LOGIC_TEMPLATE_PREFIX: String = "logic_"

const TEMPLATE_ADD: String = "operator_add"
const TEMPLATE_SUBTRACT: String = "operator_subtract"
const TEMPLATE_MULTIPLY: String = "operator_multiply"
const TEMPLATE_DIVIDE: String = "operator_divide"
const TEMPLATE_MODULO: String = "operator_modulo"
const TEMPLATE_POWER: String = "operator_power"
const TEMPLATE_NEGATE: String = "operator_negate"
const TEMPLATE_POSITIVE: String = "operator_positive"
const TEMPLATE_BITWISE_AND: String = "operator_bitwise_and"
const TEMPLATE_BITWISE_OR: String = "operator_bitwise_or"
const TEMPLATE_BITWISE_XOR: String = "operator_bitwise_xor"
const TEMPLATE_BITWISE_NOT: String = "operator_bitwise_not"
const TEMPLATE_SHIFT_LEFT: String = "operator_shift_left"
const TEMPLATE_SHIFT_RIGHT: String = "operator_shift_right"
const TEMPLATE_GROUP: String = "operator_group"
const TEMPLATE_CALL_EXPRESSION: String = "call_expression"

const TEMPLATE_IF: String = "control_if"
const TEMPLATE_ELIF: String = "control_elif"
const TEMPLATE_ELSE: String = "control_else"
const TEMPLATE_FOR: String = "control_for"
const TEMPLATE_WHILE: String = "control_while"
const TEMPLATE_PASS: String = "control_pass"
const TEMPLATE_BREAK: String = "control_break"
const TEMPLATE_CONTINUE: String = "control_continue"

const TEMPLATE_COMMENT: String = "comment_line"
## Comments written without a space after `#` (`#region`, `#TODO`, commented-out code).
const TEMPLATE_COMMENT_TIGHT: String = "comment_line_tight"
const TEMPLATE_RAW_CODE: String = "raw_gdscript_line"
const TEMPLATE_BLANK_LINE: String = "blank_line"

const TEMPLATE_SIGNAL: String = "signal_declaration"
const TEMPLATE_SIGNAL_WITH_PARAMETERS: String = "signal_with_parameters"
const TEMPLATE_ENUM_NAMED: String = "enum_named"
const TEMPLATE_ENUM_ANONYMOUS: String = "enum_anonymous"
const TEMPLATE_ENUM_NAMED_COMPACT: String = "enum_named_compact"
const TEMPLATE_ENUM_ANONYMOUS_COMPACT: String = "enum_anonymous_compact"
const TEMPLATE_BREAKPOINT: String = "control_breakpoint"
const TEMPLATE_INLINE_IF: String = "control_inline_if"
const TEMPLATE_INLINE_ELSE: String = "control_inline_else"
const TEMPLATE_INLINE_ELIF: String = "control_inline_elif"
const TEMPLATE_INLINE_WHILE: String = "control_inline_while"
const TEMPLATE_INLINE_FOR: String = "control_inline_for"
const TEMPLATE_INLINE_FUNC: String = "function_inline"
const TEMPLATE_INLINE_FUNC_TYPED: String = "function_inline_typed"
const TEMPLATE_INLINE_STATIC_FUNC: String = "function_static_inline"
## A line ending in a lambda header (`var on_done = func():`) whose body is the lambda's.
const TEMPLATE_LAMBDA_BLOCK: String = "lambda_block"
## A function or declaration with its annotation on the same line (`@rpc func sync():`).
const TEMPLATE_ANNOTATED_FUNC_TYPED: String = "function_annotated_typed"
const TEMPLATE_ANNOTATED_FUNC: String = "function_annotated"
const TEMPLATE_ANNOTATED_DECLARATION: String = "annotated_declaration"
const TEMPLATE_INLINE_STATIC_FUNC_TYPED: String = "function_static_inline_typed"
const TEMPLATE_ANNOTATION: String = "annotation_line"
const TEMPLATE_ANNOTATION_WITH_ARGUMENTS: String = "annotation_with_arguments"
const TEMPLATE_DOC_COMMENT: String = "doc_comment_line"
const TEMPLATE_DOC_COMMENT_BLANK: String = "doc_comment_blank"
const TEMPLATE_CLASS: String = "inner_class"
const TEMPLATE_CLASS_EXTENDS: String = "inner_class_extends"
const TEMPLATE_STATIC_FUNC: String = "function_static"
const TEMPLATE_STATIC_FUNC_TYPED: String = "function_static_typed"
const TEMPLATE_FUNC_TYPED: String = "function_typed"
const TEMPLATE_MATCH: String = "control_match"
const TEMPLATE_MATCH_BRANCH: String = "control_match_branch"
const TEMPLATE_PROPERTY: String = "property_with_accessors"
const TEMPLATE_PROPERTY_SETTER: String = "property_setter"
const TEMPLATE_PROPERTY_GETTER: String = "property_getter"
const TEMPLATE_ANNOTATED_PROPERTY: String = "annotated_property_with_accessors"
const TEMPLATE_PROPERTY_INLINE_ACCESSORS: String = "property_inline_accessors"
const TEMPLATE_ANNOTATED_PROPERTY_INLINE_ACCESSORS: String = "annotated_property_inline_accessors"

const CONFIG_DIRECTORY_PATH: String = "res://addons/better_dot_blocks/config"
const YAML_EXTENSIONS: PackedStringArray = ["yaml", "yml"]

## Never stored in categories: it is built per workspace from the user's pinned template ids.
const CATEGORY_PINNED: String = "pinned"
const PINNED_CATEGORY_TITLE: String = "Pinned"
const MAXIMUM_SEARCH_RESULT_COUNT: int = 60
## Search tiers, best first; a higher tier always outranks any number of lower-tier matches.
const SEARCH_SCORE_LABEL_PREFIX: int = 600
const SEARCH_SCORE_LABEL_WORD_PREFIXES: int = 500
const SEARCH_SCORE_LABEL_SUBSTRING: int = 400
const SEARCH_SCORE_LABEL_WORDS: int = 300
const SEARCH_SCORE_CATEGORY_TITLE: int = 200
const SEARCH_SCORE_CODE_PATTERN: int = 100
const SEARCH_SCORE_NOTE: int = 50
const SEARCH_SCORE_NO_MATCH: int = 0
## Within a label tier, labels with fewer extra characters rank higher; kept below the tier gap.
const MAXIMUM_LABEL_CLOSENESS_BONUS: int = 50


class SearchCandidate extends RefCounted:
	var template: BetterDotBlocksTemplate = null
	var category_id: String = ""
	var score: int = SEARCH_SCORE_NO_MATCH
	var category_rank: int = 0
	var template_rank: int = 0


var categories: Array[BetterDotBlocksPaletteCategory] = []
var categories_by_id: Dictionary = {}
var templates_by_category_id: Dictionary = {}
var templates_by_id: Dictionary = {}
## Built on first use and dropped whenever presets change.
var _preset_statement_matcher: BetterDotBlocksPresetStatementMatcher = null
var pinned_category: BetterDotBlocksPaletteCategory = BetterDotBlocksPaletteCategory.new(
	CATEGORY_PINNED,
	PINNED_CATEGORY_TITLE,
	BetterDotBlocksPaletteTheme.PINNED_CATEGORY_COLOR
)


func _init() -> void:
	_register_categories()
	_register_output_templates()
	_register_variable_templates()
	_register_function_templates()
	_register_logic_templates()
	_register_operator_templates()
	_register_control_flow_templates()
	_register_internal_structure_templates()
	_register_class_structure_templates()
	load_presets_from_directory(CONFIG_DIRECTORY_PATH)


func populate_workspace_palette(workspace: BetterDotBlocksWorkspaceState) -> void:
	workspace.palette.categories = categories.duplicate()
	workspace.palette.categories_by_id = categories_by_id.duplicate()
	workspace.palette.templates_by_category_id = templates_by_category_id.duplicate()
	if not categories.is_empty():
		workspace.palette.selected_category_id = categories[0].category_id


func find_template_by_id(template_id: String) -> BetterDotBlocksTemplate:
	if not templates_by_id.has(template_id):
		return null
	return templates_by_id[template_id] as BetterDotBlocksTemplate


## Null when no preset block wrote this line (see BetterDotBlocksPresetStatementMatcher).
func match_preset_statement(
	statement_text: String,
	has_indented_children: bool,
	script_node_type: String
) -> BetterDotBlocksPresetStatementMatcher.PresetMatch:
	if _preset_statement_matcher == null:
		_preset_statement_matcher = BetterDotBlocksPresetStatementMatcher.new()
		_preset_statement_matcher.build_index(self)
	return _preset_statement_matcher.match_statement(statement_text, has_indented_children, script_node_type)


func list_templates_for_category(category_id: String) -> Array[BetterDotBlocksTemplate]:
	var matching_templates: Array[BetterDotBlocksTemplate] = []
	if not templates_by_category_id.has(category_id):
		return matching_templates
	var stored_templates: Array = templates_by_category_id[category_id]
	for template_entry in stored_templates:
		matching_templates.append(template_entry as BetterDotBlocksTemplate)
	return matching_templates


## Pinned ids whose template no longer exists (a removed preset) are skipped, not deleted,
## so re-adding the preset brings the pins back.
func list_pinned_templates(workspace: BetterDotBlocksWorkspaceState) -> Array[BetterDotBlocksTemplate]:
	var pinned_templates: Array[BetterDotBlocksTemplate] = []
	for template_id: String in workspace.palette.pinned_template_ids:
		var pinned_template: BetterDotBlocksTemplate = find_template_by_id(template_id)
		if pinned_template != null:
			pinned_templates.append(pinned_template)
	return pinned_templates


func list_templates_for_workspace_category(
	workspace: BetterDotBlocksWorkspaceState,
	category_id: String
) -> Array[BetterDotBlocksTemplate]:
	if category_id == CATEGORY_PINNED:
		return list_pinned_templates(workspace)
	return list_templates_for_category(category_id)


## Results come grouped by category (best group first) so the drawer can head each group.
func search_templates(
	query: String,
	workspace: BetterDotBlocksWorkspaceState
) -> Array[BetterDotBlocksTemplate]:
	var search_results: Array[BetterDotBlocksTemplate] = []
	var query_words: PackedStringArray = normalize_search_text(query).split(" ", false)
	if query_words.is_empty():
		return search_results
	var candidates: Array[SearchCandidate] = _collect_search_candidates(query_words, workspace)
	var best_score_by_category_id: Dictionary = _find_best_score_by_category_id(candidates)
	candidates.sort_custom(
		func(first: SearchCandidate, second: SearchCandidate) -> bool:
			return _is_candidate_ranked_before(first, second, best_score_by_category_id)
	)
	for candidate: SearchCandidate in candidates:
		if search_results.size() >= MAXIMUM_SEARCH_RESULT_COUNT:
			break
		search_results.append(candidate.template)
	return search_results


static func normalize_search_text(raw_text: String) -> String:
	var spaced_text: String = raw_text.to_lower().replace("_", " ").replace("\t", " ").replace("\n", " ")
	return " ".join(spaced_text.split(" ", false))


static func score_template_for_search(
	template: BetterDotBlocksTemplate,
	category_title: String,
	query_words: PackedStringArray
) -> int:
	var joined_query: String = " ".join(query_words)
	var label_text: String = normalize_search_text(" ".join(template.resolve_palette_segments()))
	var closeness_bonus: int = clampi(
		MAXIMUM_LABEL_CLOSENESS_BONUS - (label_text.length() - joined_query.length()),
		0,
		MAXIMUM_LABEL_CLOSENESS_BONUS
	)
	if label_text.begins_with(joined_query):
		return SEARCH_SCORE_LABEL_PREFIX + closeness_bonus
	if _is_every_word_a_label_word_prefix(label_text, query_words):
		return SEARCH_SCORE_LABEL_WORD_PREFIXES + closeness_bonus
	if label_text.contains(joined_query):
		return SEARCH_SCORE_LABEL_SUBSTRING + closeness_bonus
	var searchable_fields: PackedStringArray = [
		label_text,
		normalize_search_text(category_title),
		normalize_search_text(template.format.code_pattern),
		normalize_search_text(template.format.tooltip_summary),
	]
	var tier_scores: Array[int] = [
		SEARCH_SCORE_LABEL_WORDS,
		SEARCH_SCORE_CATEGORY_TITLE,
		SEARCH_SCORE_CODE_PATTERN,
		SEARCH_SCORE_NOTE,
	]
	# Each tier widens the searched text by one field, so words may be spread across fields.
	for field_count: int in range(1, searchable_fields.size() + 1):
		var searched_text: String = " ".join(searchable_fields.slice(0, field_count))
		if _contains_every_word(searched_text, query_words):
			return tier_scores[field_count - 1]
	return SEARCH_SCORE_NO_MATCH


func _collect_search_candidates(
	query_words: PackedStringArray,
	workspace: BetterDotBlocksWorkspaceState
) -> Array[SearchCandidate]:
	var candidates: Array[SearchCandidate] = []
	var visible_categories: Array[BetterDotBlocksPaletteCategory] = (
		list_visible_categories_for_workspace(workspace)
	)
	for category_rank: int in visible_categories.size():
		var category: BetterDotBlocksPaletteCategory = visible_categories[category_rank]
		if category.category_id == CATEGORY_PINNED:
			continue
		candidates.append_array(_score_category_templates(category, category_rank, query_words))
	return candidates


func _score_category_templates(
	category: BetterDotBlocksPaletteCategory,
	category_rank: int,
	query_words: PackedStringArray
) -> Array[SearchCandidate]:
	var candidates: Array[SearchCandidate] = []
	var category_templates: Array[BetterDotBlocksTemplate] = list_templates_for_category(
		category.category_id
	)
	for template_rank: int in category_templates.size():
		var template: BetterDotBlocksTemplate = category_templates[template_rank]
		var score: int = score_template_for_search(template, category.display_title, query_words)
		if score == SEARCH_SCORE_NO_MATCH:
			continue
		var candidate: SearchCandidate = SearchCandidate.new()
		candidate.template = template
		candidate.category_id = category.category_id
		candidate.score = score
		candidate.category_rank = category_rank
		candidate.template_rank = template_rank
		candidates.append(candidate)
	return candidates


static func _find_best_score_by_category_id(candidates: Array[SearchCandidate]) -> Dictionary:
	var best_score_by_category_id: Dictionary = {}
	for candidate: SearchCandidate in candidates:
		var best_score: int = int(best_score_by_category_id.get(candidate.category_id, 0))
		best_score_by_category_id[candidate.category_id] = maxi(best_score, candidate.score)
	return best_score_by_category_id


static func _is_candidate_ranked_before(
	first: SearchCandidate,
	second: SearchCandidate,
	best_score_by_category_id: Dictionary
) -> bool:
	var first_group_score: int = int(best_score_by_category_id[first.category_id])
	var second_group_score: int = int(best_score_by_category_id[second.category_id])
	if first_group_score != second_group_score:
		return first_group_score > second_group_score
	if first.category_rank != second.category_rank:
		return first.category_rank < second.category_rank
	if first.score != second.score:
		return first.score > second.score
	return first.template_rank < second.template_rank


static func _is_every_word_a_label_word_prefix(
	label_text: String,
	query_words: PackedStringArray
) -> bool:
	var label_words: PackedStringArray = label_text.split(" ", false)
	for query_word: String in query_words:
		if not _has_word_starting_with(label_words, query_word):
			return false
	return true


static func _has_word_starting_with(words: PackedStringArray, prefix: String) -> bool:
	for word: String in words:
		if word.begins_with(prefix):
			return true
	return false


static func _contains_every_word(searched_text: String, query_words: PackedStringArray) -> bool:
	for query_word: String in query_words:
		if not searched_text.contains(query_word):
			return false
	return true


func _register_categories() -> void:
	# Ordered in 2-column row pairs matching Droplet:
	# Row 1: Output | Variables, Row 2: Functions | Logic, Row 3: Operators | Control flow.
	_add_category(CATEGORY_OUTPUT, "Output", BetterDotBlocksPaletteTheme.OUTPUT_COLOR)
	_add_category(CATEGORY_VARIABLES, "Variables", BetterDotBlocksPaletteTheme.VARIABLES_COLOR)
	_add_category(CATEGORY_FUNCTIONS, "Functions", BetterDotBlocksPaletteTheme.FUNCTIONS_COLOR)
	_add_category(CATEGORY_LOGIC, "Logic", BetterDotBlocksPaletteTheme.LOGIC_COLOR)
	_add_category(CATEGORY_OPERATORS, "Operators", BetterDotBlocksPaletteTheme.OPERATORS_COLOR)
	_add_category(CATEGORY_CONTROL_FLOW, "Control flow", BetterDotBlocksPaletteTheme.CONTROL_FLOW_COLOR)
	_add_category(CATEGORY_CLASSES, "Classes & signals", BetterDotBlocksPaletteTheme.CLASSES_COLOR)


func _add_category(category_id: String, display_title: String, accent_color: Color) -> void:
	var category: BetterDotBlocksPaletteCategory = BetterDotBlocksPaletteCategory.new(
		category_id,
		display_title,
		accent_color
	)
	categories.append(category)
	categories_by_id[category_id] = category
	templates_by_category_id[category_id] = []


func _register_output_templates() -> void:
	_register_statement(
		TEMPLATE_PRINT,
		CATEGORY_OUTPUT,
		["print(", ")"],
		['"hello"'],
		"print({0})",
		true
	)
	_register_statement(
		TEMPLATE_PUSH_WARNING,
		CATEGORY_OUTPUT,
		["push_warning(", ")"],
		['"check value"'],
		"push_warning({0})",
		true
	)
	_register_statement(
		TEMPLATE_PRINTERR,
		CATEGORY_OUTPUT,
		["printerr(", ")"],
		['"error"'],
		"printerr({0})",
		true
	)


func _register_variable_templates() -> void:
	_register_statement(
		TEMPLATE_EXTENDS,
		CATEGORY_VARIABLES,
		["extends ", ""],
		["Node2D"],
		"extends {0}",
		true
	)
	_register_statement(
		TEMPLATE_VAR_DECLARE,
		CATEGORY_VARIABLES,
		["var ", " = ", ""],
		["score", "0"],
		"var {0} = {1}",
		true
	)
	_register_statement(
		TEMPLATE_VAR_INFERRED,
		CATEGORY_VARIABLES,
		["var ", " := ", ""],
		["score", "0"],
		"var {0} := {1}",
		true
	)
	_register_statement(
		TEMPLATE_VAR_TYPED,
		CATEGORY_VARIABLES,
		["var ", ": ", " = ", ""],
		["move_speed_pixels", "float", "200.0"],
		"var {0}: {1} = {2}",
		true
	)
	_register_statement(
		TEMPLATE_EXPORT_VAR,
		CATEGORY_VARIABLES,
		["@export var ", " = ", ""],
		["max_health", "100"],
		"@export var {0} = {1}",
		true
	)
	_register_statement(
		TEMPLATE_CONST_DECLARE,
		CATEGORY_VARIABLES,
		["const ", " = ", ""],
		["MAX_SPEED_PIXELS", "400.0"],
		"const {0} = {1}",
		true
	)
	_register_statement(
		TEMPLATE_ASSIGN,
		CATEGORY_VARIABLES,
		["", " = ", ""],
		["score", "score + 1"],
		"{0} = {1}",
		true
	)


func _register_function_templates() -> void:
	_register_compound(
		TEMPLATE_FUNC_READY,
		CATEGORY_FUNCTIONS,
		["func _ready() -> void:"],
		[],
		"func _ready() -> void:",
		true
	)
	_register_compound(
		TEMPLATE_FUNC_PROCESS,
		CATEGORY_FUNCTIONS,
		["func _process(", ") -> void:"],
		["delta_seconds: float"],
		"func _process({0}) -> void:",
		true
	)
	_register_compound(
		TEMPLATE_FUNC_CUSTOM,
		CATEGORY_FUNCTIONS,
		["func ", "(", "):"],
		["update_score", "points"],
		"func {0}({1}):",
		true
	)
	_register_statement(
		TEMPLATE_CALL_STATEMENT,
		CATEGORY_FUNCTIONS,
		["", "(", ")"],
		["print", "\"hello\""],
		"{0}({1})",
		true
	)
	_register_statement(
		TEMPLATE_RETURN_VALUE,
		CATEGORY_FUNCTIONS,
		["return ", ""],
		["0"],
		"return {0}",
		true
	)


func _register_logic_templates() -> void:
	_register_value(TEMPLATE_EQUALS, CATEGORY_LOGIC, ["", " == ", ""], ["0", "50"], "{0} == {1}")
	_register_value(TEMPLATE_NOT_EQUALS, CATEGORY_LOGIC, ["", " != ", ""], ["0", "50"], "{0} != {1}")
	_register_value(TEMPLATE_GREATER_THAN, CATEGORY_LOGIC, ["", " > ", ""], ["0", "50"], "{0} > {1}")
	_register_value(TEMPLATE_LESS_THAN, CATEGORY_LOGIC, ["", " < ", ""], ["0", "50"], "{0} < {1}")
	_register_value(TEMPLATE_GREATER_OR_EQUAL, CATEGORY_LOGIC, ["", " >= ", ""], ["0", "50"], "{0} >= {1}")
	_register_value(TEMPLATE_LESS_OR_EQUAL, CATEGORY_LOGIC, ["", " <= ", ""], ["0", "50"], "{0} <= {1}")
	_register_value(TEMPLATE_AND, CATEGORY_LOGIC, ["", " and ", ""], ["true", "true"], "{0} and {1}")
	_register_value(TEMPLATE_OR, CATEGORY_LOGIC, ["", " or ", ""], ["true", "false"], "{0} or {1}")
	_register_value(TEMPLATE_NOT, CATEGORY_LOGIC, ["not ", ""], ["false"], "not {0}")
	_register_value(TEMPLATE_IN, CATEGORY_LOGIC, ["", " in ", ""], ["1", "[1, 2, 3]"], "{0} in {1}")
	_register_value(TEMPLATE_IS, CATEGORY_LOGIC, ["", " is ", ""], ["self", "Node"], "{0} is {1}")
	_register_hidden_value(TEMPLATE_NOT_IN, CATEGORY_LOGIC, ["", " not in ", ""], ["item", "items"], "{0} not in {1}")
	_register_hidden_value(TEMPLATE_IS_NOT, CATEGORY_LOGIC, ["", " is not ", ""], ["body", "Node2D"], "{0} is not {1}")


func _register_operator_templates() -> void:
	_register_value(TEMPLATE_ADD, CATEGORY_OPERATORS, ["", " + ", ""], ["1", "1"], "{0} + {1}")
	_register_value(TEMPLATE_SUBTRACT, CATEGORY_OPERATORS, ["", " - ", ""], ["1", "1"], "{0} - {1}")
	_register_value(TEMPLATE_MULTIPLY, CATEGORY_OPERATORS, ["", " * ", ""], ["2", "3"], "{0} * {1}")
	_register_value(TEMPLATE_DIVIDE, CATEGORY_OPERATORS, ["", " / ", ""], ["10.0", "2.0"], "{0} / {1}")
	_register_value(TEMPLATE_MODULO, CATEGORY_OPERATORS, ["", " % ", ""], ["10", "3"], "{0} % {1}")
	_register_value(TEMPLATE_POWER, CATEGORY_OPERATORS, ["", " ** ", ""], ["2", "3"], "{0} ** {1}")
	_register_value(TEMPLATE_NEGATE, CATEGORY_OPERATORS, ["-", ""], ["1"], "-{0}")
	_register_value(TEMPLATE_GROUP, CATEGORY_OPERATORS, ["(", ")"], ["1 + 1"], "({0})")
	_register_value(TEMPLATE_CALL_EXPRESSION, CATEGORY_FUNCTIONS, ["", "(", ")"], ["absf", "-1.0"], "{0}({1})")
	_register_hidden_value(TEMPLATE_POSITIVE, CATEGORY_OPERATORS, ["+", ""], ["value"], "+{0}")
	_register_hidden_value(TEMPLATE_BITWISE_AND, CATEGORY_OPERATORS, ["", " & ", ""], ["flags", "mask"], "{0} & {1}")
	_register_hidden_value(TEMPLATE_BITWISE_OR, CATEGORY_OPERATORS, ["", " | ", ""], ["flags", "mask"], "{0} | {1}")
	_register_hidden_value(TEMPLATE_BITWISE_XOR, CATEGORY_OPERATORS, ["", " ^ ", ""], ["flags", "mask"], "{0} ^ {1}")
	_register_hidden_value(TEMPLATE_BITWISE_NOT, CATEGORY_OPERATORS, ["~", ""], ["flags"], "~{0}")
	_register_hidden_value(TEMPLATE_SHIFT_LEFT, CATEGORY_OPERATORS, ["", " << ", ""], ["value", "1"], "{0} << {1}")
	_register_hidden_value(TEMPLATE_SHIFT_RIGHT, CATEGORY_OPERATORS, ["", " >> ", ""], ["value", "1"], "{0} >> {1}")


func _register_control_flow_templates() -> void:
	_register_compound(
		TEMPLATE_IF,
		CATEGORY_CONTROL_FLOW,
		["if ", ":"],
		["true"],
		"if {0}:",
		true
	)
	_register_compound(
		TEMPLATE_ELIF,
		CATEGORY_CONTROL_FLOW,
		["elif ", ":"],
		["false"],
		"elif {0}:",
		true
	)
	_register_compound(
		TEMPLATE_ELSE,
		CATEGORY_CONTROL_FLOW,
		["else:"],
		[],
		"else:",
		true
	)
	_register_compound(
		TEMPLATE_FOR,
		CATEGORY_CONTROL_FLOW,
		["for ", " in ", ":"],
		["index", "range(10)"],
		"for {0} in {1}:",
		true
	)
	_register_compound(
		TEMPLATE_WHILE,
		CATEGORY_CONTROL_FLOW,
		["while ", ":"],
		["false"],
		"while {0}:",
		true
	)
	_register_statement(TEMPLATE_PASS, CATEGORY_CONTROL_FLOW, ["pass"], [], "pass", true)
	_register_statement(TEMPLATE_BREAK, CATEGORY_CONTROL_FLOW, ["break"], [], "break", true)
	_register_statement(TEMPLATE_CONTINUE, CATEGORY_CONTROL_FLOW, ["continue"], [], "continue", true)


func _register_internal_structure_templates() -> void:
	_register_statement(
		TEMPLATE_CLASS_NAME,
		CATEGORY_VARIABLES,
		["class_name ", ""],
		["PlayerController"],
		"class_name {0}",
		false
	)
	_register_statement(
		TEMPLATE_RETURN_VOID,
		CATEGORY_FUNCTIONS,
		["return"],
		[],
		"return",
		false
	)
	_register_statement(
		TEMPLATE_COMMENT,
		CATEGORY_STRUCTURE,
		["# ", ""],
		["note"],
		"# {0}",
		false
	)
	_register_statement(TEMPLATE_COMMENT_TIGHT, CATEGORY_STRUCTURE, ["#", ""], ["region Movement"], "#{0}", false)
	_register_statement(
		TEMPLATE_RAW_CODE,
		CATEGORY_STRUCTURE,
		["", ""],
		["pass"],
		"{0}",
		false
	)


## Each entry: template id, label segments, defaults, code pattern, has a body, shown in the palette.
## The structure classifier parses these lines back, so the patterns double as the parse grammar.
func _register_class_structure_templates() -> void:
	var class_templates: Array = [
		[TEMPLATE_SIGNAL_WITH_PARAMETERS, ["signal ", "(", ")"], ["health_changed", "new_health: int"], "signal {0}({1})", false, true],
		[TEMPLATE_SIGNAL, ["signal ", ""], ["died"], "signal {0}", false, true],
		[TEMPLATE_ENUM_NAMED, ["enum ", " { ", " }"], ["State", "IDLE, RUN, JUMP"], "enum {0} { {1} }", false, true],
		[TEMPLATE_ENUM_ANONYMOUS, ["enum { ", " }"], ["LEFT = -1, RIGHT = 1"], "enum { {0} }", false, false],
		[TEMPLATE_ENUM_NAMED_COMPACT, ["enum ", " {", "}"], ["State", "IDLE, RUN"], "enum {0} {{1}}", false, false],
		[TEMPLATE_ENUM_ANONYMOUS_COMPACT, ["enum {", "}"], ["LEFT, RIGHT"], "enum {{0}}", false, false],
		[TEMPLATE_BREAKPOINT, ["breakpoint"], [], "breakpoint", false, false],
		[TEMPLATE_INLINE_IF, ["if ", ": ", ""], ["not is_inside_tree()", "return"], "if {0}: {1}", false, true],
		[TEMPLATE_INLINE_ELSE, ["else: ", ""], ["pass"], "else: {0}", false, false],
		[TEMPLATE_INLINE_ELIF, ["elif ", ": ", ""], ["is_paused", "return"], "elif {0}: {1}", false, false],
		[TEMPLATE_INLINE_WHILE, ["while ", ": ", ""], ["is_running", "step()"], "while {0}: {1}", false, false],
		[TEMPLATE_INLINE_FOR, ["for ", " in ", ": ", ""], ["item", "items", "print(item)"], "for {0} in {1}: {2}", false, false],
		[TEMPLATE_INLINE_FUNC_TYPED, ["func ", "(", ") -> ", ": ", ""], ["is_alive", "", "bool", "return true"], "func {0}({1}) -> {2}: {3}", false, false],
		[TEMPLATE_INLINE_FUNC, ["func ", "(", "): ", ""], ["reset", "", "pass"], "func {0}({1}): {2}", false, false],
		[TEMPLATE_INLINE_STATIC_FUNC_TYPED, ["static func ", "(", ") -> ", ": ", ""], ["create", "", "int", "return 1"], "static func {0}({1}) -> {2}: {3}", false, false],
		[TEMPLATE_INLINE_STATIC_FUNC, ["static func ", "(", "): ", ""], ["reset_all", "", "pass"], "static func {0}({1}): {2}", false, false],
		[TEMPLATE_ANNOTATED_FUNC_TYPED, ["", " func ", "(", ") -> ", ":"], ["@rpc(\"any_peer\")", "sync_position", "value: Vector2", "void"], "{0} func {1}({2}) -> {3}:", true, true],
		[TEMPLATE_ANNOTATED_FUNC, ["", " func ", "(", "):"], ["@rpc", "sync_state", ""], "{0} func {1}({2}):", true, false],
		[TEMPLATE_ANNOTATED_DECLARATION, ["", " ", ""], ["@abstract", "func area() -> float"], "{0} {1}", false, false],
		[TEMPLATE_LAMBDA_BLOCK, ["", ":"], ["var on_done := func()"], "{0}:", true, true],
		[TEMPLATE_ANNOTATION, ["@", ""], ["tool"], "@{0}", false, true],
		[TEMPLATE_ANNOTATION_WITH_ARGUMENTS, ["@", "(", ")"], ["export_group", "\"Movement\""], "@{0}({1})", false, true],
		[TEMPLATE_MATCH, ["match ", ":"], ["state"], "match {0}:", true, true],
		[TEMPLATE_MATCH_BRANCH, ["", ":"], ["State.IDLE"], "{0}:", true, true],
		[TEMPLATE_FUNC_TYPED, ["func ", "(", ") -> ", ":"], ["take_damage", "amount: int", "void"], "func {0}({1}) -> {2}:", true, true],
		[TEMPLATE_STATIC_FUNC_TYPED, ["static func ", "(", ") -> ", ":"], ["reset_all", "", "void"], "static func {0}({1}) -> {2}:", true, true],
		[TEMPLATE_STATIC_FUNC, ["static func ", "(", "):"], ["create", ""], "static func {0}({1}):", true, false],
		[TEMPLATE_PROPERTY, ["var ", ":"], ["health: int = 100"], "var {0}:", true, true],
		[TEMPLATE_PROPERTY_SETTER, ["set(", "):"], ["value"], "set({0}):", true, true],
		[TEMPLATE_PROPERTY_GETTER, ["get:"], [], "get:", true, true],
		[TEMPLATE_ANNOTATED_PROPERTY, ["", " var ", ":"], ["@export", "health: int = 100"], "{0} var {1}:", true, true],
		[TEMPLATE_PROPERTY_INLINE_ACCESSORS, ["var ", ": ", ""], ["health: int = 100", "set = set_health"], "var {0}: {1}", false, true],
		[TEMPLATE_ANNOTATED_PROPERTY_INLINE_ACCESSORS, ["", " var ", ": ", ""], ["@export", "health: int = 100", "set = set_health"], "{0} var {1}: {2}", false, false],
		[TEMPLATE_CLASS_EXTENDS, ["class ", " extends ", ":"], ["Inventory", "RefCounted"], "class {0} extends {1}:", true, true],
		[TEMPLATE_CLASS, ["class ", ":"], ["Inventory"], "class {0}:", true, false],
		[TEMPLATE_DOC_COMMENT, ["## ", ""], ["Describes the next declaration."], "## {0}", false, true],
		[TEMPLATE_DOC_COMMENT_BLANK, ["##"], [], "##", false, false],
	]
	for entry: Array in class_templates:
		var label_segments: Array[String] = []
		label_segments.assign(entry[1])
		var default_values: Array[String] = []
		default_values.assign(entry[2])
		var has_body: bool = entry[4]
		var shape_kind: int = BetterDotBlocksTemplate.ShapeKind.COMPOUND_INDENT if has_body else BetterDotBlocksTemplate.ShapeKind.STATEMENT
		var category_id: String = CATEGORY_CONTROL_FLOW if str(entry[0]).begins_with("control_") else CATEGORY_CLASSES
		var template: BetterDotBlocksTemplate = _create_template(
			entry[0], category_id, shape_kind, label_segments, default_values, entry[3], has_body
		)
		_store_template(template, entry[5])


func _register_statement(
	template_id: String,
	category_id: String,
	label_segments: Array[String],
	default_values: Array[String],
	code_pattern: String,
	show_in_palette: bool
) -> void:
	var template: BetterDotBlocksTemplate = _create_template(
		template_id,
		category_id,
		BetterDotBlocksTemplate.ShapeKind.STATEMENT,
		label_segments,
		default_values,
		code_pattern,
		false
	)
	_store_template(template, show_in_palette)


func _register_value(
	template_id: String,
	category_id: String,
	label_segments: Array[String],
	default_values: Array[String],
	code_pattern: String,
	show_in_palette: bool = true
) -> void:
	var template: BetterDotBlocksTemplate = _create_template(
		template_id,
		category_id,
		BetterDotBlocksTemplate.ShapeKind.VALUE_EXPRESSION,
		label_segments,
		default_values,
		code_pattern,
		false
	)
	if template_id.begins_with(LOGIC_TEMPLATE_PREFIX):
		template.identity.value_kind = BetterDotBlocksTemplate.ValueKind.BOOLEAN
	_store_template(template, show_in_palette)


## Rare operators stay out of the palette but still exist so parsed code can use them.
func _register_hidden_value(
	template_id: String,
	category_id: String,
	label_segments: Array[String],
	default_values: Array[String],
	code_pattern: String
) -> void:
	_register_value(template_id, category_id, label_segments, default_values, code_pattern, false)


func _register_compound(
	template_id: String,
	category_id: String,
	label_segments: Array[String],
	default_values: Array[String],
	code_pattern: String,
	show_in_palette: bool
) -> void:
	var template: BetterDotBlocksTemplate = _create_template(
		template_id,
		category_id,
		BetterDotBlocksTemplate.ShapeKind.COMPOUND_INDENT,
		label_segments,
		default_values,
		code_pattern,
		true
	)
	_store_template(template, show_in_palette)


func _create_template(
	template_id: String,
	category_id: String,
	shape_kind: int,
	label_segments: Array[String],
	default_values: Array[String],
	code_pattern: String,
	has_indent_body: bool
) -> BetterDotBlocksTemplate:
	var template: BetterDotBlocksTemplate = BetterDotBlocksTemplate.new()
	template.identity.template_id = template_id
	template.identity.category_id = category_id
	template.identity.shape_kind = shape_kind

	template.format.label_segments = label_segments
	template.format.socket_placeholders = default_values.duplicate()
	template.format.default_socket_values = default_values
	template.format.code_pattern = code_pattern

	template.structure.has_indent_body = has_indent_body
	return template


func _store_template(template: BetterDotBlocksTemplate, show_in_palette: bool) -> void:
	var template_identity: BetterDotBlocksTemplate.TemplateIdentity = template.identity
	templates_by_id[template_identity.template_id] = template
	if not show_in_palette:
		return
	if not templates_by_category_id.has(template_identity.category_id):
		templates_by_category_id[template_identity.category_id] = []
	var category_bucket: Array = templates_by_category_id[template_identity.category_id]
	category_bucket.append(template)


func load_presets_from_directory(directory_path: String) -> void:
	for file_path: String in collect_preset_file_paths(directory_path):
		load_preset_file(file_path)


## Walks the directory recursively. Subdirectories come first so that top-level user files
## (such as config.yaml) load last and can override blocks from the bundled presets.
static func collect_preset_file_paths(directory_path: String) -> PackedStringArray:
	var collected_paths: PackedStringArray = []
	var subdirectory_names: PackedStringArray = DirAccess.get_directories_at(directory_path)
	subdirectory_names.sort()
	for subdirectory_name: String in subdirectory_names:
		collected_paths.append_array(
			collect_preset_file_paths(directory_path.path_join(subdirectory_name))
		)
	var file_names: PackedStringArray = DirAccess.get_files_at(directory_path)
	file_names.sort()
	for file_name: String in file_names:
		if file_name.get_extension().to_lower() in YAML_EXTENSIONS:
			collected_paths.append(directory_path.path_join(file_name))
	return collected_paths


func load_preset_file(file_path: String) -> void:
	_preset_statement_matcher = null
	var yaml_parser: BetterDotBlocksYamlParser = BetterDotBlocksYamlParser.new()
	var parsed_preset: BetterDotBlocksYamlParser.ParsedPresetResult = yaml_parser.parse_yaml_file(file_path)
	if not parsed_preset.is_bdbc_preset:
		return
	for category_group: BetterDotBlocksYamlParser.ParsedCategoryGroup in parsed_preset.category_groups:
		_register_preset_category_group(category_group)


# Categories with the same title in several files merge, so presets can extend each other.
func _register_preset_category_group(
	category_group: BetterDotBlocksYamlParser.ParsedCategoryGroup
) -> void:
	if category_group.templates.is_empty():
		return
	if not categories_by_id.has(category_group.category_id):
		_add_preset_category(category_group)
	for template: BetterDotBlocksTemplate in category_group.templates:
		_store_or_replace_preset_template(template)


func _add_preset_category(category_group: BetterDotBlocksYamlParser.ParsedCategoryGroup) -> void:
	var category: BetterDotBlocksPaletteCategory = BetterDotBlocksPaletteCategory.new(
		category_group.category_id,
		category_group.display_title,
		BetterDotBlocksPaletteTheme.resolve_category_color(category_group.category_id),
		category_group.node_filter_tag,
		category_group.source_preset_name
	)
	categories.append(category)
	categories_by_id[category.category_id] = category
	templates_by_category_id[category.category_id] = []


# A block redefined by a later file replaces the earlier one in place, keeping palette order.
func _store_or_replace_preset_template(template: BetterDotBlocksTemplate) -> void:
	var template_id: String = template.identity.template_id
	if not templates_by_id.has(template_id):
		_store_template(template, true)
		return
	var replaced_template: BetterDotBlocksTemplate = templates_by_id[template_id] as BetterDotBlocksTemplate
	templates_by_id[template_id] = template
	var category_bucket: Array = templates_by_category_id[template.identity.category_id]
	var replaced_index: int = category_bucket.find(replaced_template)
	if replaced_index < 0:
		category_bucket.append(template)
		return
	category_bucket[replaced_index] = template


func list_visible_categories_for_workspace(
	workspace: BetterDotBlocksWorkspaceState
) -> Array[BetterDotBlocksPaletteCategory]:
	var active_filter_tag: String = resolve_effective_node_filter(workspace)
	var visible_categories: Array[BetterDotBlocksPaletteCategory] = [pinned_category]
	for category: BetterDotBlocksPaletteCategory in categories:
		if _is_category_visible_for_filter(category, active_filter_tag):
			visible_categories.append(category)
	return visible_categories


func resolve_effective_node_filter(workspace: BetterDotBlocksWorkspaceState) -> String:
	var selected_filter: String = workspace.palette.selected_node_filter
	if selected_filter != BetterDotBlocksWorkspaceState.FILTER_AUTO_BY_SCRIPT:
		return selected_filter
	var detected_class: String = workspace.document.detected_extends_class
	if detected_class.is_empty():
		return BetterDotBlocksWorkspaceState.FILTER_CORE_ONLY
	return detected_class


func _is_category_visible_for_filter(
	category: BetterDotBlocksPaletteCategory,
	filter_tag: String
) -> bool:
	# Custom presets (`node_types: any`, such as the global Events/broadcast blocks) suit every script.
	if category.node_filter_tag == BetterDotBlocksPaletteCategory.FILTER_TAG_CORE:
		return true
	if category.node_filter_tag == BetterDotBlocksPaletteCategory.FILTER_TAG_CUSTOM:
		return true
	if filter_tag == BetterDotBlocksWorkspaceState.FILTER_ALL_CATEGORIES:
		return true
	return category.node_filter_tag == filter_tag
