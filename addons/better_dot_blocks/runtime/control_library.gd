@tool
class_name BetterDotBlocksControlLibrary
extends RefCounted
## Static waiting helpers supporting Scratch and PenguinMod Control preset blocks.


## Scratch's "wait () seconds or until ()": resumes when the time is up or the condition turns
## true, whichever comes first, checking once per frame. Returns early if the waiting node is freed
## so a despawned sprite never resumes on a dead instance.
static func wait_seconds_or_until(
	waiting_node: Node,
	duration_seconds: float,
	condition: Callable
) -> void:
	if not is_instance_valid(waiting_node) or not waiting_node.is_inside_tree():
		return
	var scene_tree: SceneTree = waiting_node.get_tree()
	var deadline_milliseconds: int = Time.get_ticks_msec() + roundi(maxf(0.0, duration_seconds) * 1000.0)
	while Time.get_ticks_msec() < deadline_milliseconds and not bool(condition.call()):
		await scene_tree.process_frame
		if not is_instance_valid(waiting_node):
			return
