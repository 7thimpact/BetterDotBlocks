@tool
class_name BetterDotBlocksPlacementRules
extends RefCounted
## Some blocks only parse in one place: a match branch inside a `match`, `set`/`get` inside a
## property, `elif`/`else` right after an `if`. Moving such a block elsewhere (or a plain statement
## into those bodies) would leave a script Godot cannot read, so those moves are refused.

const REQUIRED_PARENT_IDS_BY_TEMPLATE_ID: Dictionary = {
	BetterDotBlocksPaletteCatalog.TEMPLATE_MATCH_BRANCH: [BetterDotBlocksPaletteCatalog.TEMPLATE_MATCH],
	BetterDotBlocksPaletteCatalog.TEMPLATE_PROPERTY_SETTER: [
		BetterDotBlocksPaletteCatalog.TEMPLATE_PROPERTY,
		BetterDotBlocksPaletteCatalog.TEMPLATE_ANNOTATED_PROPERTY,
	],
	BetterDotBlocksPaletteCatalog.TEMPLATE_PROPERTY_GETTER: [
		BetterDotBlocksPaletteCatalog.TEMPLATE_PROPERTY,
		BetterDotBlocksPaletteCatalog.TEMPLATE_ANNOTATED_PROPERTY,
	],
}
const RAW_LINE_TEMPLATE_ID: String = "raw_gdscript_line"
const FUNCTION_TEMPLATE_PREFIX: String = "function_"
## Declarations that belong to a class: the script's top level or an inner class body.
const CLASS_LEVEL_TEMPLATE_IDS: PackedStringArray = [
	BetterDotBlocksPaletteCatalog.TEMPLATE_EXTENDS,
	BetterDotBlocksPaletteCatalog.TEMPLATE_CLASS_NAME,
	BetterDotBlocksPaletteCatalog.TEMPLATE_SIGNAL,
	BetterDotBlocksPaletteCatalog.TEMPLATE_SIGNAL_WITH_PARAMETERS,
	BetterDotBlocksPaletteCatalog.TEMPLATE_CLASS,
	BetterDotBlocksPaletteCatalog.TEMPLATE_CLASS_EXTENDS,
	BetterDotBlocksPaletteCatalog.TEMPLATE_PROPERTY,
	BetterDotBlocksPaletteCatalog.TEMPLATE_ANNOTATED_PROPERTY,
]
const CLASS_BODY_PARENT_IDS: PackedStringArray = [
	"",
	BetterDotBlocksPaletteCatalog.TEMPLATE_CLASS,
	BetterDotBlocksPaletteCatalog.TEMPLATE_CLASS_EXTENDS,
]
## Bodies that hold only their own kind of block (besides comments and blank lines).
const ALLOWED_CHILD_IDS_BY_PARENT_ID: Dictionary = {
	BetterDotBlocksPaletteCatalog.TEMPLATE_MATCH: [BetterDotBlocksPaletteCatalog.TEMPLATE_MATCH_BRANCH],
	BetterDotBlocksPaletteCatalog.TEMPLATE_PROPERTY: [
		BetterDotBlocksPaletteCatalog.TEMPLATE_PROPERTY_SETTER,
		BetterDotBlocksPaletteCatalog.TEMPLATE_PROPERTY_GETTER,
	],
	BetterDotBlocksPaletteCatalog.TEMPLATE_ANNOTATED_PROPERTY: [
		BetterDotBlocksPaletteCatalog.TEMPLATE_PROPERTY_SETTER,
		BetterDotBlocksPaletteCatalog.TEMPLATE_PROPERTY_GETTER,
	],
}


## Whether moved_nodes, in order, may sit at insertion_index of target_list (the list as it is
## once they have been lifted out), inside parent_node (null for the script's top level).
static func can_place(
	moved_nodes: Array[BetterDotBlocksNode],
	parent_node: BetterDotBlocksNode,
	target_list: Array[BetterDotBlocksNode],
	insertion_index: int
) -> bool:
	var parent_template_id: String = "" if parent_node == null else parent_node.identity.template_id
	for moved_node: BetterDotBlocksNode in moved_nodes:
		if not _fits_parent(moved_node, parent_template_id):
			return false
	if moved_nodes.is_empty() or not BetterDotBlocksBranchChain.is_continuation(moved_nodes[0]):
		return true
	return _continues_a_chain(moved_nodes, target_list, insertion_index)


static func _fits_parent(moved_node: BetterDotBlocksNode, parent_template_id: String) -> bool:
	var template_id: String = moved_node.identity.template_id
	# Raw lines may be anything, including a branch or accessor the editor could not recognize.
	if BetterDotBlocksBranchChain.is_filler(moved_node) or template_id == RAW_LINE_TEMPLATE_ID:
		return true
	if CLASS_LEVEL_TEMPLATE_IDS.has(template_id) or template_id.begins_with(FUNCTION_TEMPLATE_PREFIX):
		return CLASS_BODY_PARENT_IDS.has(parent_template_id)
	if REQUIRED_PARENT_IDS_BY_TEMPLATE_ID.has(template_id):
		return (REQUIRED_PARENT_IDS_BY_TEMPLATE_ID[template_id] as Array).has(parent_template_id)
	if ALLOWED_CHILD_IDS_BY_PARENT_ID.has(parent_template_id):
		return (ALLOWED_CHILD_IDS_BY_PARENT_ID[parent_template_id] as Array).has(template_id)
	return true


## An `elif` or `else` must follow an `if` or `elif`, and an `else` must end its chain.
static func _continues_a_chain(
	moved_nodes: Array[BetterDotBlocksNode],
	target_list: Array[BetterDotBlocksNode],
	insertion_index: int
) -> bool:
	var previous_node: BetterDotBlocksNode = _find_code_neighbour(target_list, insertion_index - 1, -1)
	if previous_node == null or not BetterDotBlocksBranchChain.OPENING_TEMPLATE_IDS.has(previous_node.identity.template_id):
		return false
	var last_moved_node: BetterDotBlocksNode = moved_nodes[moved_nodes.size() - 1]
	if last_moved_node.identity.template_id != BetterDotBlocksPaletteCatalog.TEMPLATE_ELSE:
		return true
	var next_node: BetterDotBlocksNode = _find_code_neighbour(target_list, insertion_index, 1)
	return next_node == null or not BetterDotBlocksBranchChain.is_continuation(next_node)


## The nearest block that is not a blank line or comment, walking from start_index by step.
static func _find_code_neighbour(
	target_list: Array[BetterDotBlocksNode],
	start_index: int,
	step: int
) -> BetterDotBlocksNode:
	var list_index: int = start_index
	while list_index >= 0 and list_index < target_list.size():
		if not BetterDotBlocksBranchChain.is_filler(target_list[list_index]):
			return target_list[list_index]
		list_index += step
	return null
