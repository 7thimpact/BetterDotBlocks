@tool
class_name BetterDotBlocksDropSlotResolver
extends RefCounted
## Finds the insertion slot (container + index) nearest to a block dragged over the canvas.

const FALLBACK_BAR_WIDTH_PIXELS: float = 120.0


class DropSlot extends RefCounted:
	var container_node_id: int = BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID
	var insertion_index: int = 0
	var anchor_global_pixels: Vector2 = Vector2.ZERO
	var bar_width_pixels: float = 0.0
	var lowest_eligible_top_global_pixels: float = INF


class SlotListSource extends RefCounted:
	var container_node_id: int = BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID
	var nodes: Array[BetterDotBlocksNode] = []
	var widgets: Array[BetterDotBlocksBlockWidget] = []
	var first_slot_anchor_global_pixels: Vector2 = Vector2.ZERO
	var lowest_eligible_top_global_pixels: float = INF


var _slots: Array[DropSlot] = []
var _excluded_node_id: int = 0
var _fallback_bar_width_pixels: float = FALLBACK_BAR_WIDTH_PIXELS


func collect_slots(
	root_source: SlotListSource,
	excluded_node_id: int,
	scale_fraction: float
) -> void:
	_slots.clear()
	_excluded_node_id = excluded_node_id
	_fallback_bar_width_pixels = BetterDotBlocksPaletteTheme.scale_pixels(
		FALLBACK_BAR_WIDTH_PIXELS,
		scale_fraction
	)
	_collect_list_slots(root_source)


func get_slots() -> Array[DropSlot]:
	return _slots


## Nullable because an empty canvas without any collected list has no slot to offer.
func find_nearest_slot(block_top_left_global_pixels: Vector2) -> DropSlot:
	var nearest_slot: DropSlot = null
	var nearest_distance_pixels: float = INF
	for slot: DropSlot in _slots:
		# Once the dragged block's top edge is below a C-block, its body slots stop competing.
		if block_top_left_global_pixels.y > slot.lowest_eligible_top_global_pixels:
			continue
		var distance_pixels: float = slot.anchor_global_pixels.distance_to(
			block_top_left_global_pixels
		)
		if distance_pixels < nearest_distance_pixels:
			nearest_distance_pixels = distance_pixels
			nearest_slot = slot
	return nearest_slot


func _collect_list_slots(list_source: SlotListSource) -> void:
	var left_global_pixels: float = list_source.first_slot_anchor_global_pixels.x
	_append_slot(list_source, 0, list_source.first_slot_anchor_global_pixels, _fallback_bar_width_pixels)
	var widgets_by_node_id: Dictionary = _index_widgets_by_node_id(list_source.widgets)
	for node_index: int in range(list_source.nodes.size()):
		var node_id: int = list_source.nodes[node_index].identity.node_id
		var widget: BetterDotBlocksBlockWidget = widgets_by_node_id.get(node_id, null)
		if widget == null:
			continue
		_append_widget_slots(list_source, node_index, widget, left_global_pixels)
		_collect_nested_slots_if_compound(widget, list_source.lowest_eligible_top_global_pixels)


func _append_widget_slots(
	list_source: SlotListSource,
	node_index: int,
	widget: BetterDotBlocksBlockWidget,
	left_global_pixels: float
) -> void:
	var bar_width_pixels: float = maxf(widget.size.x, _fallback_bar_width_pixels)
	var widget_top_global_pixels: float = widget.global_position.y
	# Index 0 is already covered by the list's first slot; later "before" slots matter after blank lines.
	if node_index > 0:
		_append_slot(
			list_source,
			node_index,
			Vector2(left_global_pixels, widget_top_global_pixels),
			bar_width_pixels
		)
	_append_slot(
		list_source,
		node_index + 1,
		Vector2(left_global_pixels, widget_top_global_pixels + widget.size.y),
		bar_width_pixels
	)


func _collect_nested_slots_if_compound(
	widget: BetterDotBlocksBlockWidget,
	parent_lowest_eligible_top_global_pixels: float
) -> void:
	if not widget.has_indent_body() or widget.get_bound_node() == null:
		return
	# A block can never be dropped inside its own body.
	if widget.get_node_id() == _excluded_node_id:
		return
	var nested_source: SlotListSource = SlotListSource.new()
	nested_source.container_node_id = widget.get_node_id()
	nested_source.nodes = widget.get_bound_node().structure.child_blocks
	nested_source.widgets = widget.get_child_block_widgets()
	nested_source.first_slot_anchor_global_pixels = Vector2(
		widget.get_indent_slot_left_global_pixels(),
		widget.get_header_bottom_global_pixels()
	)
	var widget_bottom_global_pixels: float = widget.global_position.y + widget.size.y
	nested_source.lowest_eligible_top_global_pixels = minf(
		widget_bottom_global_pixels,
		parent_lowest_eligible_top_global_pixels
	)
	_collect_list_slots(nested_source)


func _append_slot(
	list_source: SlotListSource,
	insertion_index: int,
	anchor_global_pixels: Vector2,
	bar_width_pixels: float
) -> void:
	var slot: DropSlot = DropSlot.new()
	slot.container_node_id = list_source.container_node_id
	slot.lowest_eligible_top_global_pixels = list_source.lowest_eligible_top_global_pixels
	slot.insertion_index = insertion_index
	slot.anchor_global_pixels = anchor_global_pixels
	slot.bar_width_pixels = bar_width_pixels
	_slots.append(slot)


func _index_widgets_by_node_id(widgets: Array[BetterDotBlocksBlockWidget]) -> Dictionary:
	var widgets_by_node_id: Dictionary = {}
	for widget: BetterDotBlocksBlockWidget in widgets:
		if is_instance_valid(widget):
			widgets_by_node_id[widget.get_node_id()] = widget
	return widgets_by_node_id
