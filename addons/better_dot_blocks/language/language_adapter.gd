@tool
class_name BetterDotBlocksLanguageAdapter
extends RefCounted
## Language seam converting source text to and from BetterDotBlocksNode trees.
## Enables GDScript today and C# adapters in future phases without UI changes.


func get_language_identifier() -> String:
	return ""


func supports_script(_script: Script) -> bool:
	return false


func parse_source_into_blocks(
	_source_code: String,
	_catalog: BetterDotBlocksPaletteCatalog,
	_starting_node_id: int = 1
) -> Array[BetterDotBlocksNode]:
	return []


func serialize_blocks_into_source(_root_blocks: Array[BetterDotBlocksNode]) -> String:
	return ""
