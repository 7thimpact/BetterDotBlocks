@tool
class_name BetterDotBlocksListLibrary
extends RefCounted
## Static list operations supporting Scratch and PenguinMod Lists preset blocks.


## Array.reverse() reverses in place and returns nothing, so reporter blocks need a copy.
static func reversed_copy(source_list: Array) -> Array:
	var reversed_list: Array = source_list.duplicate()
	reversed_list.reverse()
	return reversed_list
