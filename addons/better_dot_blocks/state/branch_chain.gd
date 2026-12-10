@tool
class_name BetterDotBlocksBranchChain
extends RefCounted
## An `if` with its `elif` and `else` blocks is one statement to Godot even though each branch is
## its own block here. These rules keep the chain whole: the `if` carries its branches when it is
## moved, copied or deleted, and nothing is dropped between two branches (Godot rejects an `else`
## that no longer follows its `if`).

## One-line forms (`if ready: go()`, `elif x: y()`, `else: z()`) chain exactly like block forms,
## and Godot accepts any mix of the two within one chain.
const STARTING_TEMPLATE_IDS: PackedStringArray = [
	BetterDotBlocksPaletteCatalog.TEMPLATE_IF,
	BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_IF,
]
const OPENING_TEMPLATE_IDS: PackedStringArray = [
	BetterDotBlocksPaletteCatalog.TEMPLATE_IF,
	BetterDotBlocksPaletteCatalog.TEMPLATE_ELIF,
	BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_IF,
	BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_ELIF,
]
const CONTINUATION_TEMPLATE_IDS: PackedStringArray = [
	BetterDotBlocksPaletteCatalog.TEMPLATE_ELIF,
	BetterDotBlocksPaletteCatalog.TEMPLATE_ELSE,
	BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_ELIF,
	BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_ELSE,
]
const CLOSING_TEMPLATE_IDS: PackedStringArray = [
	BetterDotBlocksPaletteCatalog.TEMPLATE_ELSE,
	BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_ELSE,
]
const COMMENT_TEMPLATE_IDS: PackedStringArray = [
	BetterDotBlocksPaletteCatalog.TEMPLATE_COMMENT,
	BetterDotBlocksPaletteCatalog.TEMPLATE_COMMENT_TIGHT,
]


static func is_continuation(block_node: BetterDotBlocksNode) -> bool:
	return CONTINUATION_TEMPLATE_IDS.has(block_node.identity.template_id)


## An `else` (block or one-line) ends its chain: nothing may continue it.
static func is_closing(block_node: BetterDotBlocksNode) -> bool:
	return CLOSING_TEMPLATE_IDS.has(block_node.identity.template_id)


## Blank lines and comments may sit between branches without ending the chain.
static func is_filler(block_node: BetterDotBlocksNode) -> bool:
	return block_node.structure.is_blank_line or COMMENT_TEMPLATE_IDS.has(block_node.identity.template_id)


## The index of the chain's last branch for the `if` at opening_index; opening_index itself when
## nothing continues it.
static func find_chain_end(block_list: Array[BetterDotBlocksNode], opening_index: int) -> int:
	if not STARTING_TEMPLATE_IDS.has(block_list[opening_index].identity.template_id):
		return opening_index
	var chain_end_index: int = opening_index
	for list_index: int in range(opening_index + 1, block_list.size()):
		var candidate: BetterDotBlocksNode = block_list[list_index]
		if is_continuation(candidate):
			chain_end_index = list_index
			if is_closing(candidate):
				break
		elif not is_filler(candidate):
			break
	return chain_end_index


## The blocks after an `if` that belong to it (its branches and anything sitting between them).
static func collect_followers(block_list: Array[BetterDotBlocksNode], opening_index: int) -> Array[BetterDotBlocksNode]:
	var followers: Array[BetterDotBlocksNode] = []
	for list_index: int in range(opening_index + 1, find_chain_end(block_list, opening_index) + 1):
		followers.append(block_list[list_index])
	return followers


## Where a block asked to go at requested_index may go: past the end of any chain it would split.
## A branch block itself may go anywhere, since joining a chain is what it is for.
static func settle_insertion_index(
	block_list: Array[BetterDotBlocksNode],
	requested_index: int,
	first_inserted_node: BetterDotBlocksNode
) -> int:
	if first_inserted_node != null and is_continuation(first_inserted_node):
		return requested_index
	var settled_index: int = requested_index
	for list_index: int in range(requested_index, block_list.size()):
		var candidate: BetterDotBlocksNode = block_list[list_index]
		if is_continuation(candidate):
			settled_index = list_index + 1
		elif not is_filler(candidate):
			break
	return settled_index
