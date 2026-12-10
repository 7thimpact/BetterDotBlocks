@tool
class_name BetterDotBlocksBroadcasts
extends RefCounted
## Scratch-style broadcasts for a running game. They are global: every node anywhere in the scene
## tree with a method named `_on_broadcast_<message>` receives the message, with optional content.
## Nothing has to be registered, so a receiver only needs the "when I receive" block.
##
##   BetterDotBlocksBroadcasts.broadcast("game_over", score)
##   func _on_broadcast_game_over(content: Variant = null) -> void:
##       print("final score: ", content)

const RECEIVER_METHOD_PREFIX: String = "_on_broadcast_"


## Receivers run at the end of the current frame, so a receiver that broadcasts the same message
## again cannot recurse forever, and the sender carries on first, as in Scratch.
static func broadcast(message: String, content: Variant = null) -> void:
	var method_name: String = receiver_method_name(message)
	for receiver: Node in list_receivers(method_name):
		receiver.call_deferred(method_name, content)


## Starts every receiver now and returns once all of them have finished, including receivers that
## await (wait blocks, tweens). Use with `await`. Freed receivers no longer count as running.
static func broadcast_and_wait(message: String, content: Variant = null) -> void:
	var scene_tree: SceneTree = _get_scene_tree()
	if scene_tree == null:
		return
	var method_name: String = receiver_method_name(message)
	var running_receivers: Dictionary = {}
	for receiver: Node in list_receivers(method_name):
		running_receivers[receiver] = true
		_run_receiver(receiver, method_name, content, running_receivers)
	while _has_running_receiver(running_receivers):
		await scene_tree.process_frame


## `Game Over!` and `game_over` reach the same receiver, since method names cannot hold spaces.
static func receiver_method_name(message: String) -> String:
	var message_slug: String = ""
	var has_pending_separator: bool = false
	for character: String in message.strip_edges().to_lower():
		var is_identifier_character: bool = (character >= "a" and character <= "z") or (character >= "0" and character <= "9")
		if not is_identifier_character:
			has_pending_separator = not message_slug.is_empty()
			continue
		if has_pending_separator:
			message_slug += "_"
			has_pending_separator = false
		message_slug += character
	return RECEIVER_METHOD_PREFIX + message_slug


static func list_receivers(method_name: String) -> Array[Node]:
	var receivers: Array[Node] = []
	var scene_tree: SceneTree = _get_scene_tree()
	if scene_tree == null:
		return receivers
	for candidate: Node in scene_tree.root.find_children("*", "", true, false):
		if candidate.has_method(method_name):
			receivers.append(candidate)
	return receivers


static func _run_receiver(receiver: Node, method_name: String, content: Variant, running_receivers: Dictionary) -> void:
	await receiver.call(method_name, content)
	running_receivers.erase(receiver)


static func _has_running_receiver(running_receivers: Dictionary) -> bool:
	for receiver: Variant in running_receivers.keys():
		if not is_instance_valid(receiver):
			running_receivers.erase(receiver)
	return not running_receivers.is_empty()


static func _get_scene_tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree
