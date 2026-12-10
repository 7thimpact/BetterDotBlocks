@tool
class_name BetterDotBlocksStructureClassifier
extends RefCounted
## Recognizes script-structure lines (signals, enums, annotations, doc comments, inner classes,
## static functions, match, properties with set/get, one-line `if`/`elif`/`else`/`while`/`for`/
## `func` statements) so they become real blocks instead of raw code. Each rule's captures fill the template's sockets in order; a rule only matches text its
## template writes back identically, so parsing then saving never changes the script.

const BODY_REQUIRED: int = 1
const BODY_FORBIDDEN: int = 0
const IDENTIFIER: String = "([\\p{L}_][\\p{L}\\p{N}_]*)"


class StructureRule extends RefCounted:
	var template_id: String = ""
	var pattern_regex: RegEx = null
	var body_requirement: int = BODY_FORBIDDEN


var _rules: Array[StructureRule] = []


func _init() -> void:
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_DOC_COMMENT_BLANK, "^##$", BODY_FORBIDDEN)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_DOC_COMMENT, "^## (.*)$", BODY_FORBIDDEN)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_SIGNAL, "^signal " + IDENTIFIER + "$", BODY_FORBIDDEN)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_SIGNAL_WITH_PARAMETERS, "^signal " + IDENTIFIER + "\\((.*)\\)$", BODY_FORBIDDEN)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_ENUM_NAMED, "^enum " + IDENTIFIER + " \\{ (.*) \\}$", BODY_FORBIDDEN)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_ENUM_ANONYMOUS, "^enum \\{ (.*) \\}$", BODY_FORBIDDEN)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_ENUM_NAMED_COMPACT, "^enum " + IDENTIFIER + " \\{([^ ].*[^ ]|[^ ])\\}$", BODY_FORBIDDEN)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_ENUM_ANONYMOUS_COMPACT, "^enum \\{([^ ].*[^ ]|[^ ])\\}$", BODY_FORBIDDEN)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_BREAKPOINT, "^breakpoint$", BODY_FORBIDDEN)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_IF, "^if (.+?): (.+)$", BODY_FORBIDDEN)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_ELSE, "^else: (.+)$", BODY_FORBIDDEN)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_ELIF, "^elif (.+?): (.+)$", BODY_FORBIDDEN)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_WHILE, "^while (.+?): (.+)$", BODY_FORBIDDEN)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_FOR, "^for (.+?) in (.+?): (.+)$", BODY_FORBIDDEN)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_FUNC_TYPED, "^func " + IDENTIFIER + "\\((.*?)\\) -> (.+?): (.+)$", BODY_FORBIDDEN)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_FUNC, "^func " + IDENTIFIER + "\\((.*?)\\): (.+)$", BODY_FORBIDDEN)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_STATIC_FUNC_TYPED, "^static func " + IDENTIFIER + "\\((.*?)\\) -> (.+?): (.+)$", BODY_FORBIDDEN)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_STATIC_FUNC, "^static func " + IDENTIFIER + "\\((.*?)\\): (.+)$", BODY_FORBIDDEN)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_ANNOTATION, "^@" + IDENTIFIER + "$", BODY_FORBIDDEN)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_ANNOTATION_WITH_ARGUMENTS, "^@" + IDENTIFIER + "\\((.*)\\)$", BODY_FORBIDDEN)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_ANNOTATED_FUNC_TYPED, "^(@.+?) func " + IDENTIFIER + "\\((.*)\\) -> (.+):$", BODY_REQUIRED)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_ANNOTATED_FUNC, "^(@.+?) func " + IDENTIFIER + "\\((.*)\\):$", BODY_REQUIRED)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_ANNOTATED_DECLARATION, "^(@[\\p{L}_][\\p{L}\\p{N}_]*(?:\\(.*?\\))?) ((?:static func|func|class_name|class|signal) .+)$", BODY_FORBIDDEN)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_MATCH, "^match (.+):$", BODY_REQUIRED)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_STATIC_FUNC_TYPED, "^static func " + IDENTIFIER + "\\((.*)\\) -> (.+):$", BODY_REQUIRED)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_STATIC_FUNC, "^static func " + IDENTIFIER + "\\((.*)\\):$", BODY_REQUIRED)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_ANNOTATED_PROPERTY, "^(@.+?) var (.+):$", BODY_REQUIRED)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_ANNOTATED_PROPERTY_INLINE_ACCESSORS, "^(@.+?) var (.+?): ((?:set|get) = .+)$", BODY_FORBIDDEN)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_PROPERTY_INLINE_ACCESSORS, "^var (.+?): ((?:set|get) = .+)$", BODY_FORBIDDEN)
	# Before the property rule: `var on_done = func():` holds a lambda body, not set/get accessors.
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_LAMBDA_BLOCK, "^(.*[=(,\\[] *func(?: [\\p{L}_][\\p{L}\\p{N}_]*)?\\(.*\\)(?: -> [^:]+)?):$", BODY_REQUIRED)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_PROPERTY, "^var (.+):$", BODY_REQUIRED)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_PROPERTY_SETTER, "^set\\(" + IDENTIFIER + "\\):$", BODY_REQUIRED)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_PROPERTY_GETTER, "^get:$", BODY_REQUIRED)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_CLASS_EXTENDS, "^class " + IDENTIFIER + " extends ([\\p{L}_][\\p{L}\\p{N}_.]*):$", BODY_REQUIRED)
	_add_rule(BetterDotBlocksPaletteCatalog.TEMPLATE_CLASS, "^class " + IDENTIFIER + ":$", BODY_REQUIRED)


## Null when no rule matches; brackets in captured sockets must balance, so `signal a(b) + c(d)`
## style lookalikes never match half a line.
func try_classify(
	assigned_node_id: int,
	statement_text: String,
	has_indented_children: bool,
	catalog: BetterDotBlocksPaletteCatalog
) -> BetterDotBlocksNode:
	if statement_text.contains("\n"):
		return null
	for rule: StructureRule in _rules:
		if (rule.body_requirement == BODY_REQUIRED) != has_indented_children:
			continue
		var rule_match: RegExMatch = rule.pattern_regex.search(statement_text)
		if rule_match == null or not BetterDotBlocksPresetStatementMatcher._are_captures_balanced(rule_match):
			continue
		return _build_node(assigned_node_id, rule.template_id, rule_match, catalog)
	return null


## A line ending in `:` directly inside a `match` block is a pattern branch.
func build_match_branch(
	assigned_node_id: int,
	statement_text: String,
	catalog: BetterDotBlocksPaletteCatalog
) -> BetterDotBlocksNode:
	if not statement_text.ends_with(":") or statement_text.contains("\n"):
		return null
	var template: BetterDotBlocksTemplate = catalog.find_template_by_id(BetterDotBlocksPaletteCatalog.TEMPLATE_MATCH_BRANCH)
	var branch_node: BetterDotBlocksNode = BetterDotBlocksNode.create_from_template(assigned_node_id, template)
	branch_node.content.sockets[0].current_text = statement_text.trim_suffix(":")
	return branch_node


func _build_node(
	assigned_node_id: int,
	template_id: String,
	rule_match: RegExMatch,
	catalog: BetterDotBlocksPaletteCatalog
) -> BetterDotBlocksNode:
	var template: BetterDotBlocksTemplate = catalog.find_template_by_id(template_id)
	var created_node: BetterDotBlocksNode = BetterDotBlocksNode.create_from_template(assigned_node_id, template)
	for capture_index: int in range(1, rule_match.get_group_count() + 1):
		created_node.content.sockets[capture_index - 1].assign_code_text(rule_match.get_string(capture_index))
	if template_id == BetterDotBlocksPaletteCatalog.TEMPLATE_DOC_COMMENT or template_id == BetterDotBlocksPaletteCatalog.TEMPLATE_DOC_COMMENT_BLANK:
		created_node.identity.category_id = BetterDotBlocksGdscriptClassifier.COMMENT_CATEGORY_ID
		created_node.content.shape_kind = BetterDotBlocksTemplate.ShapeKind.COMMENT_LINE
	return created_node


func _add_rule(template_id: String, pattern_text: String, body_requirement: int) -> void:
	var rule: StructureRule = StructureRule.new()
	rule.template_id = template_id
	rule.pattern_regex = RegEx.create_from_string(pattern_text)
	rule.body_requirement = body_requirement
	_rules.append(rule)
