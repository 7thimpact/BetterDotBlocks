@tool
class_name BetterDotBlocksTransitionAnimator
extends Control
## Renders Droplet-style Melt (Blocks -> Text) and Freeze (Text -> Blocks) transitions.

signal transition_finished(direction_name: String)

const DEFAULT_TRANSITION_DURATION_SECONDS: float = 0.28
const MINIMUM_TRANSITION_DURATION_SECONDS: float = 0.05
const HEADLESS_DISPLAY_SERVER_NAME: String = "headless"

const TRANSITION_DIRECTION_IDLE: String = "idle"
const TRANSITION_DIRECTION_MELT: String = "melt"
const TRANSITION_DIRECTION_FREEZE: String = "freeze"

const START_PROGRESS_FRACTION: float = 0.0
const END_PROGRESS_FRACTION: float = 1.0
const FULL_OPACITY_FRACTION: float = 1.0
const ZERO_OPACITY_FRACTION: float = 0.0
const MINIMUM_VISIBLE_ALPHA_FRACTION: float = 0.01

const DEFAULT_VIEWPORT_WIDTH_PIXELS: float = 760.0
const DEFAULT_VIEWPORT_HEIGHT_PIXELS: float = 460.0
const DEFAULT_LINE_HEIGHT_PIXELS: float = 22.0
const TEXT_TOP_PADDING_PIXELS: float = 8.0
const TEXT_LEFT_PADDING_PIXELS: float = 10.0
const TAB_INDENT_WIDTH_PIXELS: float = 24.0
const BLOCK_TEXT_HORIZONTAL_OFFSET_PIXELS: float = 8.0
const BLOCK_BASELINE_RATIO_FRACTION: float = 0.72
const GUTTER_TEXT_PADDING_PIXELS: float = 8.0
const BORDER_LINE_WIDTH_PIXELS: float = 1.0

const MINIMUM_BLOCK_WIDTH_PIXELS: float = 76.0
const MINIMUM_BLOCK_HEIGHT_PIXELS: float = 24.0
const FALLBACK_ROW_GAP_PIXELS: float = 3.0
const MAXIMUM_ANIMATED_SNAPSHOT_COUNT: int = 80

const DRAWER_HEADER_HEIGHT_PIXELS: float = 88.0
const DRAWER_PREVIEW_TOP_OFFSET_PIXELS: float = 104.0
const DRAWER_PREVIEW_HEIGHT_PIXELS: float = 24.0
const DRAWER_PREVIEW_GAP_PIXELS: float = 8.0
const DRAWER_PREVIEW_MARGIN_PIXELS: float = 12.0
const DRAWER_PREVIEW_COUNT: int = 5
const DRAWER_PREVIEW_OPACITY_FRACTION: float = 0.35

const SNAPSHOT_KEY_LINE_NUMBER: String = "line_number"
const SNAPSHOT_KEY_CODE_TEXT: String = "code_text"
const SNAPSHOT_KEY_GLOBAL_POSITION: String = "global_position"
const SNAPSHOT_KEY_FILL_COLOR: String = "fill_color"
const SNAPSHOT_KEY_BLOCK_SIZE: String = "block_size"


class TransitionLineItem extends RefCounted:
	var line_number: int = 1
	var code_text: String = ""
	var fill_color: Color = BetterDotBlocksPaletteTheme.OUTPUT_COLOR
	var block_position_pixels: Vector2 = Vector2.ZERO
	var block_size_pixels: Vector2 = Vector2(120.0, 24.0)
	var text_position_pixels: Vector2 = Vector2.ZERO


class TransitionPlaybackState extends RefCounted:
	var is_animations_enabled: bool = true
	var is_running: bool = false
	var direction_name: String = TRANSITION_DIRECTION_IDLE
	var last_completed_direction_name: String = TRANSITION_DIRECTION_IDLE
	var progress_fraction: float = START_PROGRESS_FRACTION
	var duration_seconds: float = DEFAULT_TRANSITION_DURATION_SECONDS
	var active_tween: Tween = null
	var bound_workspace_state: BetterDotBlocksWorkspaceState = null
	var completion_callback: Callable = Callable()


class TransitionLayoutMetrics extends RefCounted:
	var is_dark_theme: bool = true
	var scale_fraction: float = 1.0
	var font_size_pixels: int = BetterDotBlocksPaletteTheme.CODE_FONT_SIZE_PIXELS
	var palette_full_width_pixels: float = float(
		BetterDotBlocksPaletteTheme.PALETTE_DEFAULT_WIDTH_PIXELS
	)
	var gutter_width_pixels: float = float(
		BetterDotBlocksPaletteTheme.GUTTER_MINIMUM_WIDTH_PIXELS
	)
	var line_height_pixels: float = DEFAULT_LINE_HEIGHT_PIXELS


var _playback: TransitionPlaybackState = TransitionPlaybackState.new()
var _metrics: TransitionLayoutMetrics = TransitionLayoutMetrics.new()
var _animated_items: Array[TransitionLineItem] = []


func _init() -> void:
	visible = false
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL


func set_animations_enabled(is_enabled: bool) -> void:
	_playback.is_animations_enabled = is_enabled
	if not is_enabled and _playback.is_running:
		complete_transition_immediately()


func is_animations_enabled() -> bool:
	return _playback.is_animations_enabled


func set_transition_duration_seconds(duration_seconds: float) -> void:
	_playback.duration_seconds = maxf(
		MINIMUM_TRANSITION_DURATION_SECONDS,
		duration_seconds
	)


func get_transition_duration_seconds() -> float:
	return _playback.duration_seconds


func is_transition_running() -> bool:
	return _playback.is_running


func get_active_direction_name() -> String:
	return _playback.direction_name


func get_last_completed_direction_name() -> String:
	return _playback.last_completed_direction_name


func get_progress_fraction() -> float:
	return _playback.progress_fraction


func get_animated_item_count() -> int:
	return _animated_items.size()


func can_animate_asynchronously() -> bool:
	if not _playback.is_animations_enabled:
		return false
	if not is_inside_tree():
		return false
	return DisplayServer.get_name() != HEADLESS_DISPLAY_SERVER_NAME


func set_manual_progress_fraction(progress_fraction: float) -> void:
	_playback.progress_fraction = clampf(
		progress_fraction,
		START_PROGRESS_FRACTION,
		END_PROGRESS_FRACTION
	)
	queue_redraw()


func compute_block_presence_fraction() -> float:
	return compute_block_presence_at_progress(
		_playback.direction_name,
		_playback.progress_fraction
	)


func compute_block_presence_at_progress(
	direction_name: String,
	progress_fraction: float
) -> float:
	var clamped_progress: float = clampf(
		progress_fraction,
		START_PROGRESS_FRACTION,
		END_PROGRESS_FRACTION
	)
	if direction_name == TRANSITION_DIRECTION_MELT:
		return END_PROGRESS_FRACTION - clamped_progress
	if direction_name == TRANSITION_DIRECTION_FREEZE:
		return clamped_progress
	return ZERO_OPACITY_FRACTION


func compute_current_palette_width_pixels() -> float:
	return compute_palette_width_at_progress(
		_playback.direction_name,
		_playback.progress_fraction
	)


func compute_palette_width_at_progress(
	direction_name: String,
	progress_fraction: float
) -> float:
	var block_presence_fraction: float = compute_block_presence_at_progress(
		direction_name,
		progress_fraction
	)
	return lerpf(0.0, _metrics.palette_full_width_pixels, block_presence_fraction)


func evaluate_item_position_pixels(
	item_index: int,
	progress_fraction: float
) -> Vector2:
	if item_index < 0 or item_index >= _animated_items.size():
		return Vector2.ZERO
	var line_item: TransitionLineItem = _animated_items[item_index]
	var clamped_progress: float = clampf(
		progress_fraction,
		START_PROGRESS_FRACTION,
		END_PROGRESS_FRACTION
	)
	if _playback.direction_name == TRANSITION_DIRECTION_MELT:
		return line_item.block_position_pixels.lerp(
			line_item.text_position_pixels,
			clamped_progress
		)
	return line_item.text_position_pixels.lerp(
		line_item.block_position_pixels,
		clamped_progress
	)


func play_melt_transition(
	workspace_state: BetterDotBlocksWorkspaceState,
	snapshots: Array[Dictionary],
	palette_width_pixels: float,
	reference_bounds: Rect2,
	active_code_edit: CodeEdit = null,
	on_finished_callback: Callable = Callable()
) -> void:
	_start_transition(
		TRANSITION_DIRECTION_MELT,
		workspace_state,
		snapshots,
		palette_width_pixels,
		reference_bounds,
		active_code_edit,
		on_finished_callback
	)


func play_freeze_transition(
	workspace_state: BetterDotBlocksWorkspaceState,
	snapshots: Array[Dictionary],
	palette_width_pixels: float,
	reference_bounds: Rect2,
	active_code_edit: CodeEdit = null,
	on_finished_callback: Callable = Callable()
) -> void:
	_start_transition(
		TRANSITION_DIRECTION_FREEZE,
		workspace_state,
		snapshots,
		palette_width_pixels,
		reference_bounds,
		active_code_edit,
		on_finished_callback
	)


func complete_transition_immediately() -> void:
	_stop_active_tween()
	if not _playback.is_running:
		visible = false
		return

	var completed_direction: String = _playback.direction_name
	var pending_callback: Callable = _playback.completion_callback
	var bound_workspace: BetterDotBlocksWorkspaceState = _playback.bound_workspace_state

	_playback.progress_fraction = END_PROGRESS_FRACTION
	_playback.is_running = false
	_playback.last_completed_direction_name = completed_direction
	_playback.direction_name = TRANSITION_DIRECTION_IDLE
	_playback.completion_callback = Callable()
	_playback.bound_workspace_state = null
	visible = false

	if bound_workspace != null:
		bound_workspace.mode.is_transition_animating = false
	if pending_callback.is_valid():
		pending_callback.call()
	transition_finished.emit(completed_direction)


func _draw() -> void:
	var canvas_surface_color: Color = BetterDotBlocksPaletteTheme.resolve_canvas_surface_color(
		_metrics.is_dark_theme
	)
	draw_rect(Rect2(Vector2.ZERO, size), canvas_surface_color, true)

	var current_palette_width_pixels: float = compute_current_palette_width_pixels()
	var block_presence_fraction: float = compute_block_presence_fraction()

	_draw_sliding_gutter(current_palette_width_pixels)
	_draw_animated_line_items(current_palette_width_pixels, block_presence_fraction)
	_draw_sliding_palette_drawer(current_palette_width_pixels)


func _start_transition(
	direction_name: String,
	workspace_state: BetterDotBlocksWorkspaceState,
	snapshots: Array[Dictionary],
	palette_width_pixels: float,
	reference_bounds: Rect2,
	active_code_edit: CodeEdit,
	on_finished_callback: Callable
) -> void:
	if _playback.is_running:
		complete_transition_immediately()

	_configure_layout_metrics(workspace_state, palette_width_pixels, active_code_edit)
	_apply_overlay_bounds(reference_bounds)
	_rebuild_animated_items(
		workspace_state,
		snapshots,
		reference_bounds,
		active_code_edit
	)

	_playback.direction_name = direction_name
	_playback.progress_fraction = START_PROGRESS_FRACTION
	_playback.is_running = true
	_playback.bound_workspace_state = workspace_state
	_playback.completion_callback = on_finished_callback
	if workspace_state != null:
		workspace_state.mode.is_transition_animating = true

	if not can_animate_asynchronously():
		complete_transition_immediately()
		return

	visible = true
	queue_redraw()
	_launch_transition_tween()


func _launch_transition_tween() -> void:
	_stop_active_tween()
	var created_tween: Tween = create_tween()
	created_tween.set_trans(Tween.TRANS_CUBIC)
	created_tween.set_ease(Tween.EASE_IN_OUT)
	created_tween.tween_method(
		set_manual_progress_fraction,
		START_PROGRESS_FRACTION,
		END_PROGRESS_FRACTION,
		_playback.duration_seconds
	)
	created_tween.finished.connect(_on_transition_tween_finished)
	_playback.active_tween = created_tween


func _stop_active_tween() -> void:
	var existing_tween: Tween = _playback.active_tween
	if existing_tween != null and existing_tween.is_valid():
		existing_tween.kill()
	_playback.active_tween = null


func _on_transition_tween_finished() -> void:
	complete_transition_immediately()


func _configure_layout_metrics(
	workspace_state: BetterDotBlocksWorkspaceState,
	palette_width_pixels: float,
	active_code_edit: CodeEdit
) -> void:
	var is_dark: bool = true
	var effective_scale_fraction: float = 1.0
	if workspace_state != null:
		is_dark = workspace_state.mode.is_dark_theme
		effective_scale_fraction = workspace_state.compute_effective_scale_fraction()

	_metrics.is_dark_theme = is_dark
	_metrics.scale_fraction = effective_scale_fraction
	_metrics.font_size_pixels = BetterDotBlocksPaletteTheme.scale_integer_pixels(
		BetterDotBlocksPaletteTheme.CODE_FONT_SIZE_PIXELS,
		effective_scale_fraction
	)
	var fallback_palette_width_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		float(BetterDotBlocksPaletteTheme.PALETTE_DEFAULT_WIDTH_PIXELS),
		effective_scale_fraction
	)
	_metrics.palette_full_width_pixels = (
		palette_width_pixels
		if palette_width_pixels > 1.0
		else fallback_palette_width_pixels
	)
	_metrics.gutter_width_pixels = BetterDotBlocksPaletteTheme.scale_pixels(
		float(BetterDotBlocksPaletteTheme.GUTTER_MINIMUM_WIDTH_PIXELS),
		effective_scale_fraction
	)
	_metrics.line_height_pixels = _resolve_code_line_height_pixels(
		active_code_edit,
		effective_scale_fraction
	)


func _resolve_code_line_height_pixels(
	active_code_edit: CodeEdit,
	scale_fraction: float
) -> float:
	if is_instance_valid(active_code_edit):
		var measured_line_height: int = active_code_edit.get_line_height()
		if measured_line_height > 0:
			return float(measured_line_height)
	return BetterDotBlocksPaletteTheme.scale_pixels(
		DEFAULT_LINE_HEIGHT_PIXELS,
		scale_fraction
	)


func _apply_overlay_bounds(reference_bounds: Rect2) -> void:
	var target_width_pixels: float = (
		reference_bounds.size.x
		if reference_bounds.size.x > 1.0
		else DEFAULT_VIEWPORT_WIDTH_PIXELS
	)
	var target_height_pixels: float = (
		reference_bounds.size.y
		if reference_bounds.size.y > 1.0
		else DEFAULT_VIEWPORT_HEIGHT_PIXELS
	)
	if size.x <= 1.0 or size.y <= 1.0:
		size = Vector2(target_width_pixels, target_height_pixels)


func _rebuild_animated_items(
	workspace_state: BetterDotBlocksWorkspaceState,
	snapshots: Array[Dictionary],
	reference_bounds: Rect2,
	active_code_edit: CodeEdit
) -> void:
	_animated_items.clear()
	var effective_snapshots: Array[Dictionary] = snapshots
	if effective_snapshots.is_empty() and workspace_state != null:
		effective_snapshots = _synthesize_snapshots_from_workspace(workspace_state)

	var has_laid_out_positions: bool = _has_distinct_snapshot_positions(
		effective_snapshots,
		reference_bounds
	)
	var first_visible_line_index: int = _resolve_first_visible_line_index(active_code_edit)
	var maximum_items: int = mini(
		effective_snapshots.size(),
		MAXIMUM_ANIMATED_SNAPSHOT_COUNT
	)

	for snapshot_index: int in range(maximum_items):
		var snapshot_entry: Dictionary = effective_snapshots[snapshot_index]
		var created_item: TransitionLineItem = _create_line_item_from_snapshot(
			snapshot_entry,
			snapshot_index,
			has_laid_out_positions,
			reference_bounds,
			active_code_edit,
			first_visible_line_index
		)
		_animated_items.append(created_item)


func _create_line_item_from_snapshot(
	snapshot_entry: Dictionary,
	snapshot_index: int,
	has_laid_out_positions: bool,
	reference_bounds: Rect2,
	active_code_edit: CodeEdit,
	first_visible_line_index: int
) -> TransitionLineItem:
	var line_item: TransitionLineItem = TransitionLineItem.new()
	line_item.line_number = maxi(1, int(snapshot_entry.get(SNAPSHOT_KEY_LINE_NUMBER, snapshot_index + 1)))
	line_item.code_text = String(snapshot_entry.get(SNAPSHOT_KEY_CODE_TEXT, ""))
	line_item.fill_color = _extract_snapshot_color(snapshot_entry)

	var indent_tab_count: int = _resolve_line_indent_tab_count(
		active_code_edit,
		line_item.line_number,
		line_item.code_text
	)
	line_item.block_size_pixels = _resolve_snapshot_block_size(
		snapshot_entry,
		line_item.code_text
	)
	line_item.block_position_pixels = _resolve_snapshot_block_position(
		snapshot_entry,
		snapshot_index,
		indent_tab_count,
		has_laid_out_positions,
		reference_bounds
	)
	line_item.text_position_pixels = _compute_target_text_position(
		line_item.line_number,
		indent_tab_count,
		first_visible_line_index
	)
	return line_item


func _extract_snapshot_color(snapshot_entry: Dictionary) -> Color:
	var raw_color: Variant = snapshot_entry.get(SNAPSHOT_KEY_FILL_COLOR, null)
	if typeof(raw_color) == TYPE_COLOR:
		return raw_color
	return BetterDotBlocksPaletteTheme.resolve_block_fill_color(
		"output",
		_metrics.is_dark_theme
	)


func _resolve_snapshot_block_size(
	snapshot_entry: Dictionary,
	code_text: String
) -> Vector2:
	var minimum_width_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		MINIMUM_BLOCK_WIDTH_PIXELS,
		_metrics.scale_fraction
	)
	var minimum_height_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		MINIMUM_BLOCK_HEIGHT_PIXELS,
		_metrics.scale_fraction
	)
	var raw_size: Variant = snapshot_entry.get(SNAPSHOT_KEY_BLOCK_SIZE, Vector2.ZERO)
	if typeof(raw_size) == TYPE_VECTOR2:
		var candidate_size: Vector2 = raw_size
		if candidate_size.x > 4.0 and candidate_size.y > 4.0:
			return Vector2(
				maxf(minimum_width_pixels, candidate_size.x),
				maxf(minimum_height_pixels, candidate_size.y)
			)

	var character_width_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		float(BetterDotBlocksPaletteTheme.APPROXIMATE_CHARACTER_WIDTH_PIXELS),
		_metrics.scale_fraction
	)
	var estimated_width_pixels: float = (
		float(code_text.strip_edges().length() + 3) * character_width_pixels
	)
	return Vector2(
		maxf(minimum_width_pixels, estimated_width_pixels),
		minimum_height_pixels
	)


func _resolve_snapshot_block_position(
	snapshot_entry: Dictionary,
	snapshot_index: int,
	indent_tab_count: int,
	has_laid_out_positions: bool,
	reference_bounds: Rect2
) -> Vector2:
	if has_laid_out_positions:
		var raw_global_position: Variant = snapshot_entry.get(
			SNAPSHOT_KEY_GLOBAL_POSITION,
			Vector2.ZERO
		)
		if typeof(raw_global_position) == TYPE_VECTOR2:
			var global_point: Vector2 = raw_global_position
			return global_point - reference_bounds.position

	var canvas_padding_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		float(BetterDotBlocksPaletteTheme.CANVAS_PADDING_PIXELS),
		_metrics.scale_fraction
	)
	var spine_indent_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		BetterDotBlocksPaletteTheme.INDENT_SPINE_WIDTH_PIXELS,
		_metrics.scale_fraction
	)
	var row_step_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		MINIMUM_BLOCK_HEIGHT_PIXELS + FALLBACK_ROW_GAP_PIXELS,
		_metrics.scale_fraction
	)
	var horizontal_pixels: float = (
		_metrics.palette_full_width_pixels
		+ _metrics.gutter_width_pixels
		+ canvas_padding_pixels
		+ (float(indent_tab_count) * spine_indent_pixels)
	)
	var vertical_pixels: float = (
		canvas_padding_pixels + (float(snapshot_index) * row_step_pixels)
	)
	return Vector2(horizontal_pixels, vertical_pixels)


func _compute_target_text_position(
	line_number: int,
	indent_tab_count: int,
	first_visible_line_index: int
) -> Vector2:
	var left_padding_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		TEXT_LEFT_PADDING_PIXELS,
		_metrics.scale_fraction
	)
	var top_padding_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		TEXT_TOP_PADDING_PIXELS,
		_metrics.scale_fraction
	)
	var tab_width_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		TAB_INDENT_WIDTH_PIXELS,
		_metrics.scale_fraction
	)
	var zero_based_line_index: int = maxi(0, line_number - 1)
	var visible_line_offset: int = zero_based_line_index - first_visible_line_index
	var horizontal_pixels: float = (
		_metrics.gutter_width_pixels
		+ left_padding_pixels
		+ (float(indent_tab_count) * tab_width_pixels)
	)
	var vertical_pixels: float = (
		top_padding_pixels + (float(visible_line_offset) * _metrics.line_height_pixels)
	)
	return Vector2(horizontal_pixels, vertical_pixels)


static func _has_distinct_snapshot_positions(
	snapshots: Array[Dictionary],
	reference_bounds: Rect2
) -> bool:
	if snapshots.is_empty():
		return false
	var first_raw: Variant = snapshots[0].get(SNAPSHOT_KEY_GLOBAL_POSITION, Vector2.ZERO)
	if typeof(first_raw) != TYPE_VECTOR2:
		return false
	var first_point: Vector2 = first_raw
	if snapshots.size() == 1:
		var local_single: Vector2 = first_point - reference_bounds.position
		return local_single.length_squared() > 2.0

	var last_entry: Dictionary = snapshots[snapshots.size() - 1]
	var last_raw: Variant = last_entry.get(SNAPSHOT_KEY_GLOBAL_POSITION, Vector2.ZERO)
	if typeof(last_raw) != TYPE_VECTOR2:
		return false
	var last_point: Vector2 = last_raw
	return not first_point.is_equal_approx(last_point)


static func _resolve_first_visible_line_index(active_code_edit: CodeEdit) -> int:
	if not is_instance_valid(active_code_edit):
		return 0
	return maxi(0, active_code_edit.get_first_visible_line())


static func _resolve_line_indent_tab_count(
	active_code_edit: CodeEdit,
	line_number: int,
	fallback_code_text: String
) -> int:
	var candidate_line_text: String = fallback_code_text
	var zero_based_index: int = line_number - 1
	if (
		is_instance_valid(active_code_edit)
		and zero_based_index >= 0
		and zero_based_index < active_code_edit.get_line_count()
	):
		candidate_line_text = active_code_edit.get_line(zero_based_index)
	return _count_leading_indent_levels(candidate_line_text)


static func _count_leading_indent_levels(line_text: String) -> int:
	var tab_count: int = 0
	var consecutive_space_count: int = 0
	for character_index: int in range(line_text.length()):
		var current_character: String = line_text[character_index]
		if current_character == "\t":
			tab_count += 1
			continue
		if current_character == " ":
			consecutive_space_count += 1
			continue
		break
	return tab_count + int(consecutive_space_count / 4)


func _synthesize_snapshots_from_workspace(
	workspace_state: BetterDotBlocksWorkspaceState
) -> Array[Dictionary]:
	var synthesized_entries: Array[Dictionary] = []
	var root_blocks: Array[BetterDotBlocksNode] = workspace_state.document.root_blocks
	var line_counter: Array[int] = [1]
	_collect_fallback_block_entries(root_blocks, 0, line_counter, synthesized_entries)
	return synthesized_entries


func _collect_fallback_block_entries(
	blocks: Array[BetterDotBlocksNode],
	indent_depth: int,
	line_counter: Array[int],
	collected_entries: Array[Dictionary]
) -> void:
	for block_node: BetterDotBlocksNode in blocks:
		if collected_entries.size() >= MAXIMUM_ANIMATED_SNAPSHOT_COUNT:
			return
		var current_line_number: int = line_counter[0]
		line_counter[0] = current_line_number + 1
		var formatted_text: String = _format_fallback_block_code(block_node, indent_depth)
		if not formatted_text.strip_edges().is_empty():
			var block_color: Color = BetterDotBlocksPaletteTheme.resolve_block_fill_color(
				block_node.identity.category_id,
				_metrics.is_dark_theme
			)
			collected_entries.append({
				SNAPSHOT_KEY_LINE_NUMBER: current_line_number,
				SNAPSHOT_KEY_CODE_TEXT: formatted_text,
				SNAPSHOT_KEY_GLOBAL_POSITION: Vector2.ZERO,
				SNAPSHOT_KEY_FILL_COLOR: block_color,
				SNAPSHOT_KEY_BLOCK_SIZE: Vector2.ZERO,
			})
		var child_blocks: Array[BetterDotBlocksNode] = block_node.structure.child_blocks
		if not child_blocks.is_empty():
			_collect_fallback_block_entries(
				child_blocks,
				indent_depth + 1,
				line_counter,
				collected_entries
			)


static func _format_fallback_block_code(
	block_node: BetterDotBlocksNode,
	indent_depth: int
) -> String:
	var indent_prefix: String = "\t".repeat(maxi(0, indent_depth))
	var assembled_parts: PackedStringArray = PackedStringArray()
	var labels: Array[String] = block_node.content.label_segments
	var sockets: Array[BetterDotBlocksSocketData] = block_node.content.sockets
	var maximum_segments: int = maxi(labels.size(), sockets.size())
	for segment_index: int in range(maximum_segments):
		if segment_index < labels.size() and not labels[segment_index].is_empty():
			assembled_parts.append(labels[segment_index])
		if segment_index < sockets.size():
			assembled_parts.append(sockets[segment_index].current_text)
	return indent_prefix + "".join(assembled_parts)


func _draw_sliding_gutter(current_palette_width_pixels: float) -> void:
	var gutter_color: Color = BetterDotBlocksPaletteTheme.resolve_gutter_background_color(
		_metrics.is_dark_theme
	)
	var border_color: Color = BetterDotBlocksPaletteTheme.resolve_panel_border_color(
		_metrics.is_dark_theme
	)
	var gutter_bounds: Rect2 = Rect2(
		Vector2(current_palette_width_pixels, 0.0),
		Vector2(_metrics.gutter_width_pixels, size.y)
	)
	draw_rect(gutter_bounds, gutter_color, true)
	var divider_horizontal: float = current_palette_width_pixels + _metrics.gutter_width_pixels
	draw_line(
		Vector2(divider_horizontal, 0.0),
		Vector2(divider_horizontal, size.y),
		border_color,
		BORDER_LINE_WIDTH_PIXELS
	)


func _draw_animated_line_items(
	current_palette_width_pixels: float,
	block_presence_fraction: float
) -> void:
	var active_font: Font = get_theme_default_font()
	if active_font == null:
		return

	for item_index: int in range(_animated_items.size()):
		var line_item: TransitionLineItem = _animated_items[item_index]
		var current_position: Vector2 = evaluate_item_position_pixels(
			item_index,
			_playback.progress_fraction
		)
		_draw_single_animated_item(
			active_font,
			line_item,
			current_position,
			current_palette_width_pixels,
			block_presence_fraction
		)


func _draw_single_animated_item(
	active_font: Font,
	line_item: TransitionLineItem,
	current_position: Vector2,
	current_palette_width_pixels: float,
	block_presence_fraction: float
) -> void:
	if current_position.y + line_item.block_size_pixels.y < 0.0 or current_position.y > size.y:
		return

	if block_presence_fraction > MINIMUM_VISIBLE_ALPHA_FRACTION:
		_draw_beveled_block_shell(
			current_position,
			line_item.block_size_pixels,
			line_item.fill_color,
			block_presence_fraction
		)

	var baseline_vertical_pixels: float = (
		current_position.y + (line_item.block_size_pixels.y * BLOCK_BASELINE_RATIO_FRACTION)
	)
	var gutter_text_color: Color = BetterDotBlocksPaletteTheme.resolve_gutter_text_color(
		_metrics.is_dark_theme
	)
	var gutter_label_position: Vector2 = Vector2(
		current_palette_width_pixels + GUTTER_TEXT_PADDING_PIXELS,
		baseline_vertical_pixels
	)
	draw_string(
		active_font,
		gutter_label_position,
		str(line_item.line_number),
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		_metrics.font_size_pixels,
		gutter_text_color
	)

	var block_text_offset_pixels: float = (
		BetterDotBlocksPaletteTheme.scale_pixels(
			BLOCK_TEXT_HORIZONTAL_OFFSET_PIXELS,
			_metrics.scale_fraction
		)
		* block_presence_fraction
	)
	var editor_text_color: Color = (
		BetterDotBlocksPaletteTheme.DARK_UNSELECTED_TEXT_COLOR
		if _metrics.is_dark_theme
		else BetterDotBlocksPaletteTheme.BLOCK_TEXT_COLOR
	)
	var blended_text_color: Color = editor_text_color.lerp(
		BetterDotBlocksPaletteTheme.BLOCK_TEXT_COLOR,
		block_presence_fraction
	)
	var trimmed_display_code: String = line_item.code_text.strip_edges()
	if trimmed_display_code.is_empty():
		return
	draw_string(
		active_font,
		Vector2(current_position.x + block_text_offset_pixels, baseline_vertical_pixels),
		trimmed_display_code,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		_metrics.font_size_pixels,
		blended_text_color
	)


func _draw_beveled_block_shell(
	shell_origin: Vector2,
	shell_size: Vector2,
	base_fill_color: Color,
	opacity_fraction: float
) -> void:
	var local_polygon: PackedVector2Array = BetterDotBlocksPolygonGeometry.build_statement_polygon(
		shell_size.x,
		shell_size.y
	)
	var translated_polygon: PackedVector2Array = PackedVector2Array()
	for polygon_point: Vector2 in local_polygon:
		translated_polygon.append(polygon_point + shell_origin)

	var translucent_fill: Color = Color(
		base_fill_color.r,
		base_fill_color.g,
		base_fill_color.b,
		opacity_fraction
	)
	draw_colored_polygon(translated_polygon, translucent_fill)

	var outline_base_color: Color = BetterDotBlocksPaletteTheme.resolve_border_color(
		base_fill_color
	)
	var translucent_outline: Color = Color(
		outline_base_color.r,
		outline_base_color.g,
		outline_base_color.b,
		opacity_fraction
	)
	var closed_outline: PackedVector2Array = BetterDotBlocksPolygonGeometry.build_closed_outline(
		translated_polygon
	)
	draw_polyline(
		closed_outline,
		translucent_outline,
		BetterDotBlocksPaletteTheme.BLOCK_OUTLINE_WIDTH_PIXELS
	)


func _draw_sliding_palette_drawer(current_palette_width_pixels: float) -> void:
	if current_palette_width_pixels <= 1.0:
		return

	var palette_surface_color: Color = BetterDotBlocksPaletteTheme.resolve_palette_surface_color(
		_metrics.is_dark_theme
	)
	var divider_color: Color = BetterDotBlocksPaletteTheme.resolve_divider_color(
		_metrics.is_dark_theme
	)
	var border_color: Color = BetterDotBlocksPaletteTheme.resolve_panel_border_color(
		_metrics.is_dark_theme
	)
	var drawer_bounds: Rect2 = Rect2(
		Vector2.ZERO,
		Vector2(current_palette_width_pixels, size.y)
	)
	draw_rect(drawer_bounds, palette_surface_color, true)

	var header_height_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		DRAWER_HEADER_HEIGHT_PIXELS,
		_metrics.scale_fraction
	)
	draw_line(
		Vector2(0.0, header_height_pixels),
		Vector2(current_palette_width_pixels, header_height_pixels),
		divider_color,
		float(BetterDotBlocksPaletteTheme.CATEGORY_DIVIDER_HEIGHT_PIXELS)
	)

	_draw_sliding_drawer_preview_stripes(current_palette_width_pixels)
	draw_line(
		Vector2(current_palette_width_pixels, 0.0),
		Vector2(current_palette_width_pixels, size.y),
		border_color,
		BORDER_LINE_WIDTH_PIXELS
	)


func _draw_sliding_drawer_preview_stripes(current_palette_width_pixels: float) -> void:
	var slide_offset_pixels: float = (
		current_palette_width_pixels - _metrics.palette_full_width_pixels
	)
	var margin_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		DRAWER_PREVIEW_MARGIN_PIXELS,
		_metrics.scale_fraction
	)
	var stripe_left_pixels: float = maxf(0.0, slide_offset_pixels + margin_pixels)
	var stripe_right_pixels: float = minf(
		current_palette_width_pixels - margin_pixels,
		current_palette_width_pixels
	)
	var visible_stripe_width_pixels: float = stripe_right_pixels - stripe_left_pixels
	if visible_stripe_width_pixels <= 8.0:
		return

	var top_start_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		DRAWER_PREVIEW_TOP_OFFSET_PIXELS,
		_metrics.scale_fraction
	)
	var stripe_height_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		DRAWER_PREVIEW_HEIGHT_PIXELS,
		_metrics.scale_fraction
	)
	var stripe_gap_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(
		DRAWER_PREVIEW_GAP_PIXELS,
		_metrics.scale_fraction
	)
	var preview_base_color: Color = BetterDotBlocksPaletteTheme.resolve_block_fill_color(
		"output",
		_metrics.is_dark_theme
	)
	var preview_fill_color: Color = Color(
		preview_base_color.r,
		preview_base_color.g,
		preview_base_color.b,
		DRAWER_PREVIEW_OPACITY_FRACTION
	)

	for preview_index: int in range(DRAWER_PREVIEW_COUNT):
		var stripe_vertical_pixels: float = (
			top_start_pixels
			+ (float(preview_index) * (stripe_height_pixels + stripe_gap_pixels))
		)
		var stripe_bounds: Rect2 = Rect2(
			Vector2(stripe_left_pixels, stripe_vertical_pixels),
			Vector2(visible_stripe_width_pixels, stripe_height_pixels)
		)
		draw_rect(stripe_bounds, preview_fill_color, true)
