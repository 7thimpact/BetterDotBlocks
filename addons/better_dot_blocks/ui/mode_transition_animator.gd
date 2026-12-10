@tool
class_name BetterDotBlocksTransitionAnimator
extends Control
## Overlay that plays Droplet-style Melt (Blocks -> Text) and Freeze (Text -> Blocks) transitions.
##
## The bridge switches the real views immediately; this overlay only covers the
## editor slot while each code line glides between its block position and its
## CodeEdit position, so the editor always ends in the requested view.

signal transition_finished(direction_name: String)

const DEFAULT_TRANSITION_DURATION_SECONDS: float = 0.75
const MINIMUM_TRANSITION_DURATION_SECONDS: float = 0.05
const MAXIMUM_FRAME_STEP_SECONDS: float = 1.0 / 30.0
const SAFETY_MARGIN_MILLISECONDS: int = 2000
const MILLISECONDS_PER_SECOND: float = 1000.0
const HEADLESS_DISPLAY_SERVER_NAME: String = "headless"

const TRANSITION_DIRECTION_IDLE: String = "idle"
const TRANSITION_DIRECTION_MELT: String = "melt"
const TRANSITION_DIRECTION_FREEZE: String = "freeze"

const PHASE_IDLE: String = "idle"
const PHASE_SETTLING_LAYOUT: String = "settling_layout"
const PHASE_PLAYING: String = "playing"
## Frame 1 scrolls the target view to match the source, frame 3 measures it after relayout and redraw.
const SCROLL_SYNC_FRAME_NUMBER: int = 1
const TARGET_CAPTURE_FRAME_NUMBER: int = 3

const START_PROGRESS_FRACTION: float = 0.0
const END_PROGRESS_FRACTION: float = 1.0
const EASE_IN_OUT_CURVE: float = -2.2
const SHELL_FADE_SPAN_FRACTION: float = 0.5
const SOURCE_CROSSFADE_SPAN_FRACTION: float = 0.12
const OVERLAY_FADE_START_FRACTION: float = 0.9
const MINIMUM_VISIBLE_ALPHA_FRACTION: float = 0.01
const MINIMUM_PALETTE_WIDTH_PIXELS: float = 1.0

const BORDER_LINE_WIDTH_PIXELS: float = 1.0
const GUTTER_TEXT_PADDING_PIXELS: float = 6.0
const DRAWER_HEADER_HEIGHT_PIXELS: float = 96.0
const DRAWER_PREVIEW_TOP_OFFSET_PIXELS: float = 108.0
const DRAWER_PREVIEW_HEIGHT_PIXELS: float = 24.0
const DRAWER_PREVIEW_GAP_PIXELS: float = 8.0
const DRAWER_PREVIEW_MARGIN_PIXELS: float = 12.0
const DRAWER_PREVIEW_WIDTH_FRACTION: float = 0.7
const DRAWER_PREVIEW_COUNT: int = 6
const DRAWER_PREVIEW_CATEGORY_IDS: Array[String] = [
	"output", "variables", "functions", "logic", "operators", "control",
]
const PALETTE_TEXTURE_SIZE_TOLERANCE_PIXELS: float = 2.0


class TransitionPlaybackState extends RefCounted:
	var is_animations_enabled: bool = true
	var is_manual_clock_enabled: bool = false
	var is_headless_playback_allowed: bool = false
	var is_running: bool = false
	var is_reversed: bool = false
	var phase_name: String = PHASE_IDLE
	var direction_name: String = TRANSITION_DIRECTION_IDLE
	var last_completed_direction_name: String = TRANSITION_DIRECTION_IDLE
	var progress_fraction: float = START_PROGRESS_FRACTION
	var elapsed_seconds: float = 0.0
	var duration_seconds: float = DEFAULT_TRANSITION_DURATION_SECONDS
	var settle_frame_count: int = 0
	var started_ticks_milliseconds: int = 0
	var bound_workspace_state: BetterDotBlocksWorkspaceState = null
	var completion_callback: Callable = Callable()


class TransitionSources extends RefCounted:
	## Nullable because either view may be freed (tab closed) while the overlay settles.
	var workspace_view: BetterDotBlocksWorkspaceView = null
	var code_edit: CodeEdit = null
	var overlay_bounds_global: Rect2 = Rect2()
	var font: Font = null
	var block_capture: BetterDotBlocksTransitionLayout.BlockViewCapture = null
	var code_capture: BetterDotBlocksTransitionLayout.CodeViewCapture = null
	var source_texture: Texture2D = null
	var palette_texture: Texture2D = null


var _playback: TransitionPlaybackState = TransitionPlaybackState.new()
var _sources: TransitionSources = TransitionSources.new()
var _animated_items: Array[BetterDotBlocksTransitionLayout.TransitionLineItem] = []
## Nullable cache: the palette is only on screen when a Melt starts, so a later Freeze reuses it.
var _cached_palette_texture: Texture2D = null


func _init() -> void:
	visible = false
	top_level = true
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(false)


func _notification(what_notification: int) -> void:
	if what_notification == NOTIFICATION_EXIT_TREE and _playback.is_running:
		complete_transition_immediately()


func set_animations_enabled(is_enabled: bool) -> void:
	_playback.is_animations_enabled = is_enabled
	if not is_enabled and _playback.is_running:
		complete_transition_immediately()


func is_animations_enabled() -> bool:
	return _playback.is_animations_enabled


## Tests drive time explicitly so frame timing cannot make assertions flaky.
func set_manual_clock_enabled(is_enabled: bool) -> void:
	_playback.is_manual_clock_enabled = is_enabled


func set_headless_playback_allowed(is_allowed: bool) -> void:
	_playback.is_headless_playback_allowed = is_allowed


func set_transition_duration_seconds(duration_seconds: float) -> void:
	_playback.duration_seconds = maxf(MINIMUM_TRANSITION_DURATION_SECONDS, duration_seconds)


func get_transition_duration_seconds() -> float:
	return _playback.duration_seconds


func is_transition_running() -> bool:
	return _playback.is_running


func is_settling_layout() -> bool:
	return _playback.is_running and _playback.phase_name == PHASE_SETTLING_LAYOUT


func can_reverse_transition() -> bool:
	return _playback.is_running and _playback.phase_name == PHASE_PLAYING


func get_active_direction_name() -> String:
	return _playback.direction_name


func get_last_completed_direction_name() -> String:
	return _playback.last_completed_direction_name


func get_progress_fraction() -> float:
	return _playback.progress_fraction


func get_animated_item_count() -> int:
	return _animated_items.size()


func get_animated_items() -> Array[BetterDotBlocksTransitionLayout.TransitionLineItem]:
	return _animated_items


func get_overlay_bounds_global() -> Rect2:
	return _sources.overlay_bounds_global


## Nullable until the block side has been measured (at once for Melt, after relayout for Freeze).
func get_block_view_capture() -> BetterDotBlocksTransitionLayout.BlockViewCapture:
	return _sources.block_capture


## Nullable until the CodeEdit side has been measured (at once for Freeze, after relayout for Melt).
func get_code_view_capture() -> BetterDotBlocksTransitionLayout.CodeViewCapture:
	return _sources.code_capture


func can_animate_asynchronously() -> bool:
	if not _playback.is_animations_enabled or not is_inside_tree():
		return false
	if _playback.is_headless_playback_allowed:
		return true
	return DisplayServer.get_name() != HEADLESS_DISPLAY_SERVER_NAME


func play_melt_transition(
	workspace_state: BetterDotBlocksWorkspaceState,
	workspace_view: BetterDotBlocksWorkspaceView,
	code_edit: CodeEdit,
	overlay_bounds_global: Rect2,
	on_finished_callback: Callable = Callable()
) -> void:
	_begin_transition(TRANSITION_DIRECTION_MELT, workspace_state, on_finished_callback)
	_bind_sources(workspace_view, code_edit, overlay_bounds_global)
	_start_or_complete_playback()


func play_freeze_transition(
	workspace_state: BetterDotBlocksWorkspaceState,
	workspace_view: BetterDotBlocksWorkspaceView,
	code_edit: CodeEdit,
	overlay_bounds_global: Rect2,
	on_finished_callback: Callable = Callable()
) -> void:
	_begin_transition(TRANSITION_DIRECTION_FREEZE, workspace_state, on_finished_callback)
	_bind_sources(workspace_view, code_edit, overlay_bounds_global)
	_start_or_complete_playback()


## Turns a running transition around from its current visual state, so rapid
## toggling glides back instead of jumping to the end first.
func reverse_transition(on_finished_callback: Callable = Callable()) -> bool:
	if not can_reverse_transition():
		return false
	_playback.direction_name = _resolve_opposite_direction(_playback.direction_name)
	_playback.elapsed_seconds = maxf(0.0, _playback.duration_seconds - _playback.elapsed_seconds)
	_playback.progress_fraction = END_PROGRESS_FRACTION - _playback.progress_fraction
	_playback.is_reversed = true
	_playback.completion_callback = on_finished_callback
	_playback.started_ticks_milliseconds = Time.get_ticks_msec()
	_apply_frame_state()
	queue_redraw()
	return true


func advance_transition_by_seconds(delta_seconds: float) -> void:
	if not _playback.is_running or _playback.phase_name != PHASE_PLAYING:
		return
	_playback.elapsed_seconds += maxf(0.0, delta_seconds)
	_playback.progress_fraction = clampf(
		_playback.elapsed_seconds / _playback.duration_seconds,
		START_PROGRESS_FRACTION,
		END_PROGRESS_FRACTION
	)
	_apply_frame_state()
	queue_redraw()
	if _playback.progress_fraction >= END_PROGRESS_FRACTION:
		complete_transition_immediately()


## Pins the overlay at an exact fraction for frame captures; never completes the transition.
func set_manual_progress_fraction(progress_fraction: float) -> void:
	_playback.progress_fraction = clampf(progress_fraction, START_PROGRESS_FRACTION, END_PROGRESS_FRACTION)
	_playback.elapsed_seconds = _playback.progress_fraction * _playback.duration_seconds
	_apply_frame_state()
	queue_redraw()


func complete_transition_immediately() -> void:
	set_process(false)
	visible = false
	modulate = Color.WHITE
	if not _playback.is_running:
		return
	var completed_direction: String = _playback.direction_name
	var pending_callback: Callable = _playback.completion_callback
	var bound_workspace: BetterDotBlocksWorkspaceState = _playback.bound_workspace_state
	_reset_playback_to_idle(completed_direction)
	if bound_workspace != null:
		bound_workspace.mode.is_transition_animating = false
	if pending_callback.is_valid():
		pending_callback.call()
	transition_finished.emit(completed_direction)


func compute_eased_progress_at(progress_fraction: float) -> float:
	return ease(clampf(progress_fraction, START_PROGRESS_FRACTION, END_PROGRESS_FRACTION), EASE_IN_OUT_CURVE)


## How far each line has travelled from its block position toward its CodeEdit position.
func compute_code_side_fraction_at(direction_name: String, progress_fraction: float) -> float:
	var eased_fraction: float = compute_eased_progress_at(progress_fraction)
	if direction_name == TRANSITION_DIRECTION_FREEZE:
		return END_PROGRESS_FRACTION - eased_fraction
	return eased_fraction


func compute_block_presence_at_progress(direction_name: String, progress_fraction: float) -> float:
	var clamped_progress: float = clampf(progress_fraction, START_PROGRESS_FRACTION, END_PROGRESS_FRACTION)
	if direction_name == TRANSITION_DIRECTION_MELT:
		return END_PROGRESS_FRACTION - smoothstep(START_PROGRESS_FRACTION, SHELL_FADE_SPAN_FRACTION, clamped_progress)
	if direction_name == TRANSITION_DIRECTION_FREEZE:
		return smoothstep(END_PROGRESS_FRACTION - SHELL_FADE_SPAN_FRACTION, END_PROGRESS_FRACTION, clamped_progress)
	return 0.0


func compute_palette_presence_at_progress(direction_name: String, progress_fraction: float) -> float:
	return END_PROGRESS_FRACTION - compute_code_side_fraction_at(direction_name, progress_fraction)


func evaluate_item_baseline_pixels(item_index: int, progress_fraction: float) -> Vector2:
	if item_index < 0 or item_index >= _animated_items.size():
		return Vector2.ZERO
	var line_item: BetterDotBlocksTransitionLayout.TransitionLineItem = _animated_items[item_index]
	var code_side_fraction: float = compute_code_side_fraction_at(_playback.direction_name, progress_fraction)
	return line_item.block_baseline_pixels.lerp(line_item.code_baseline_pixels, code_side_fraction)


func _process(delta_seconds: float) -> void:
	if not _playback.is_running:
		set_process(false)
		return
	if _has_exceeded_safety_timeout():
		complete_transition_immediately()
		return
	if _playback.phase_name == PHASE_SETTLING_LAYOUT:
		_advance_layout_settling()
		return
	if not _playback.is_manual_clock_enabled:
		advance_transition_by_seconds(minf(delta_seconds, MAXIMUM_FRAME_STEP_SECONDS))


func _begin_transition(
	direction_name: String,
	workspace_state: BetterDotBlocksWorkspaceState,
	on_finished_callback: Callable
) -> void:
	if _playback.is_running:
		complete_transition_immediately()
	_playback.is_running = true
	_playback.is_reversed = false
	_playback.phase_name = PHASE_SETTLING_LAYOUT
	_playback.direction_name = direction_name
	_playback.progress_fraction = START_PROGRESS_FRACTION
	_playback.elapsed_seconds = 0.0
	_playback.settle_frame_count = 0
	_playback.started_ticks_milliseconds = Time.get_ticks_msec()
	_playback.bound_workspace_state = workspace_state
	_playback.completion_callback = on_finished_callback
	if workspace_state != null:
		workspace_state.mode.is_transition_animating = true


func _bind_sources(
	workspace_view: BetterDotBlocksWorkspaceView,
	code_edit: CodeEdit,
	overlay_bounds_global: Rect2
) -> void:
	_sources = TransitionSources.new()
	_sources.workspace_view = workspace_view
	_sources.code_edit = code_edit
	_sources.overlay_bounds_global = overlay_bounds_global
	_animated_items.clear()


func _start_or_complete_playback() -> void:
	var has_valid_bounds: bool = _sources.overlay_bounds_global.has_area()
	if not can_animate_asynchronously() or not has_valid_bounds:
		complete_transition_immediately()
		return
	_sources.font = BetterDotBlocksTransitionLayout.resolve_code_edit_font(_sources.code_edit, get_theme_default_font())
	_capture_source_side()
	_rebuild_animated_items()
	_show_overlay()
	set_process(true)


func _reset_playback_to_idle(completed_direction: String) -> void:
	if is_instance_valid(_sources.workspace_view):
		_sources.workspace_view.set_palette_slide_offset_pixels(0.0)
	_playback.is_running = false
	_playback.is_reversed = false
	_playback.phase_name = PHASE_IDLE
	_playback.progress_fraction = END_PROGRESS_FRACTION
	_playback.last_completed_direction_name = completed_direction
	_playback.direction_name = TRANSITION_DIRECTION_IDLE
	_playback.completion_callback = Callable()
	_playback.bound_workspace_state = null
	_sources = TransitionSources.new()


func _has_exceeded_safety_timeout() -> bool:
	if _playback.is_manual_clock_enabled:
		return false
	var allowed_milliseconds: int = (
		int(_playback.duration_seconds * MILLISECONDS_PER_SECOND) + SAFETY_MARGIN_MILLISECONDS
	)
	return Time.get_ticks_msec() - _playback.started_ticks_milliseconds > allowed_milliseconds


func _capture_source_side() -> void:
	var source_image: Image = _capture_viewport_image()
	_sources.source_texture = _create_region_texture(source_image, _sources.overlay_bounds_global)
	if _playback.direction_name == TRANSITION_DIRECTION_MELT:
		_capture_block_side()
		_capture_palette_texture(source_image)
		return
	_capture_code_side()


func _capture_block_side() -> void:
	_sources.block_capture = BetterDotBlocksTransitionLayout.capture_block_view(
		_sources.workspace_view,
		_playback.bound_workspace_state,
		_sources.overlay_bounds_global.position,
		_sources.font
	)


func _capture_code_side() -> void:
	_sources.code_capture = BetterDotBlocksTransitionLayout.capture_code_view(
		_sources.code_edit,
		_sources.overlay_bounds_global.position,
		_sources.font
	)


func _capture_palette_texture(source_image: Image) -> void:
	if source_image == null or _sources.block_capture == null:
		return
	var palette_bounds_global: Rect2 = Rect2(
		_sources.block_capture.palette_bounds_pixels.position + _sources.overlay_bounds_global.position,
		_sources.block_capture.palette_bounds_pixels.size
	)
	var palette_texture: Texture2D = _create_region_texture(source_image, palette_bounds_global)
	if palette_texture != null:
		_cached_palette_texture = palette_texture


func _capture_viewport_image() -> Image:
	if DisplayServer.get_name() == HEADLESS_DISPLAY_SERVER_NAME or not is_inside_tree():
		return null
	var viewport_texture: ViewportTexture = get_viewport().get_texture()
	if viewport_texture == null:
		return null
	var captured_image: Image = viewport_texture.get_image()
	if captured_image == null or captured_image.is_empty():
		return null
	return captured_image


func _create_region_texture(source_image: Image, region_global: Rect2) -> Texture2D:
	if source_image == null:
		return null
	var image_region: Rect2 = get_viewport().get_canvas_transform() * region_global
	var image_bounds: Rect2 = Rect2(Vector2.ZERO, Vector2(source_image.get_size()))
	var clipped_region: Rect2i = Rect2i(image_region.intersection(image_bounds))
	if not clipped_region.has_area():
		return null
	return ImageTexture.create_from_image(source_image.get_region(clipped_region))


func _show_overlay() -> void:
	custom_minimum_size = Vector2.ZERO
	global_position = _sources.overlay_bounds_global.position
	size = _sources.overlay_bounds_global.size
	modulate = Color.WHITE
	visible = true
	queue_redraw()


func _advance_layout_settling() -> void:
	_playback.settle_frame_count += 1
	if _playback.settle_frame_count == SCROLL_SYNC_FRAME_NUMBER:
		_synchronize_target_scroll()
	if _playback.settle_frame_count < TARGET_CAPTURE_FRAME_NUMBER:
		queue_redraw()
		return
	if _playback.direction_name == TRANSITION_DIRECTION_MELT:
		_capture_code_side()
	else:
		_capture_block_side()
	_rebuild_animated_items()
	_playback.phase_name = PHASE_PLAYING
	_apply_frame_state()
	queue_redraw()


## Like Droplet, the target view scrolls so the source's top visible line stays
## at the top, which keeps glides short in long scripts.
func _synchronize_target_scroll() -> void:
	if _playback.direction_name == TRANSITION_DIRECTION_MELT:
		_scroll_code_edit_to_first_block_line()
		return
	_scroll_workspace_to_first_code_line()


func _scroll_code_edit_to_first_block_line() -> void:
	if not is_instance_valid(_sources.code_edit) or _sources.block_capture == null:
		return
	var block_line_numbers: Array = _sources.block_capture.lines_by_number.keys()
	if block_line_numbers.is_empty():
		return
	var first_line_index: int = int(block_line_numbers.min()) - 1
	_sources.code_edit.set_line_as_first_visible(clampi(first_line_index, 0, _sources.code_edit.get_line_count() - 1))


func _scroll_workspace_to_first_code_line() -> void:
	if not is_instance_valid(_sources.workspace_view) or _sources.code_capture == null:
		return
	_sources.workspace_view.scroll_canvas_to_line_number(_sources.code_capture.first_visible_line_number)


func _rebuild_animated_items() -> void:
	_animated_items = BetterDotBlocksTransitionLayout.pair_line_items(
		_sources.block_capture,
		_sources.code_capture
	)


func _apply_frame_state() -> void:
	_apply_overlay_fade()
	_apply_live_palette_slide()


## Freeze slides the real palette (it is laid out under the overlay already);
## Melt has to use a captured image because the palette is hidden by then.
func _is_using_live_palette() -> bool:
	if _playback.direction_name != TRANSITION_DIRECTION_FREEZE or _sources.block_capture == null:
		return false
	return _playback.phase_name == PHASE_PLAYING and is_instance_valid(_sources.workspace_view)


func _apply_live_palette_slide() -> void:
	if not is_instance_valid(_sources.workspace_view):
		return
	if not _is_using_live_palette():
		_sources.workspace_view.set_palette_slide_offset_pixels(0.0)
		return
	var palette_presence_fraction: float = compute_palette_presence_at_progress(
		_playback.direction_name,
		_playback.progress_fraction
	)
	var palette_width_pixels: float = _sources.block_capture.palette_bounds_pixels.size.x
	_sources.workspace_view.set_palette_slide_offset_pixels(
		(END_PROGRESS_FRACTION - palette_presence_fraction) * palette_width_pixels
	)


func _compute_live_palette_right_pixels() -> float:
	var palette_bounds: Rect2 = _sources.block_capture.palette_bounds_pixels
	var palette_presence_fraction: float = compute_palette_presence_at_progress(
		_playback.direction_name,
		_playback.progress_fraction
	)
	return palette_bounds.end.x - ((END_PROGRESS_FRACTION - palette_presence_fraction) * palette_bounds.size.x)


func _apply_overlay_fade() -> void:
	var fade_fraction: float = smoothstep(
		OVERLAY_FADE_START_FRACTION,
		END_PROGRESS_FRACTION,
		_playback.progress_fraction
	)
	modulate = Color(1.0, 1.0, 1.0, END_PROGRESS_FRACTION - fade_fraction)


func _resolve_opposite_direction(direction_name: String) -> String:
	if direction_name == TRANSITION_DIRECTION_MELT:
		return TRANSITION_DIRECTION_FREEZE
	return TRANSITION_DIRECTION_MELT


func _is_dark_theme() -> bool:
	if _sources.block_capture != null:
		return _sources.block_capture.is_dark_theme
	var workspace_state: BetterDotBlocksWorkspaceState = _playback.bound_workspace_state
	return workspace_state == null or workspace_state.mode.is_dark_theme


func _draw() -> void:
	if not _playback.is_running or _sources.font == null:
		return
	var progress_fraction: float = _playback.progress_fraction
	var code_side_fraction: float = compute_code_side_fraction_at(_playback.direction_name, progress_fraction)
	var block_presence_fraction: float = compute_block_presence_at_progress(_playback.direction_name, progress_fraction)
	var background_color: Color = _resolve_background_color(code_side_fraction)
	_draw_background(background_color)
	_draw_sliding_gutter(code_side_fraction, block_presence_fraction)
	_draw_block_shells(block_presence_fraction, background_color)
	_draw_line_texts(code_side_fraction, block_presence_fraction)
	_draw_sliding_palette(compute_palette_presence_at_progress(_playback.direction_name, progress_fraction))
	_draw_source_crossfade(progress_fraction)


func _resolve_background_color(code_side_fraction: float) -> Color:
	var block_background_color: Color = BetterDotBlocksPaletteTheme.resolve_canvas_surface_color(_is_dark_theme())
	var code_background_color: Color = block_background_color
	if _sources.code_capture != null:
		code_background_color = _sources.code_capture.background_color
	return block_background_color.lerp(code_background_color, code_side_fraction)


func _draw_background(background_color: Color) -> void:
	var background_left_pixels: float = 0.0
	if _is_using_live_palette():
		background_left_pixels = maxf(0.0, _compute_live_palette_right_pixels())
	draw_rect(
		Rect2(Vector2(background_left_pixels, 0.0), Vector2(size.x - background_left_pixels, size.y)),
		background_color,
		true
	)


func _draw_sliding_gutter(code_side_fraction: float, block_presence_fraction: float) -> void:
	if _sources.block_capture == null or block_presence_fraction <= MINIMUM_VISIBLE_ALPHA_FRACTION:
		return
	var block_gutter_bounds: Rect2 = _sources.block_capture.gutter_bounds_pixels
	var code_gutter_left_pixels: float = block_gutter_bounds.position.x
	if _sources.code_capture != null:
		code_gutter_left_pixels = _sources.code_capture.gutter_right_pixels - block_gutter_bounds.size.x
	var gutter_bounds: Rect2 = Rect2(
		Vector2(lerpf(block_gutter_bounds.position.x, code_gutter_left_pixels, code_side_fraction), 0.0),
		Vector2(block_gutter_bounds.size.x, size.y)
	)
	var gutter_color: Color = BetterDotBlocksPaletteTheme.resolve_gutter_background_color(_is_dark_theme())
	var border_color: Color = BetterDotBlocksPaletteTheme.resolve_panel_border_color(_is_dark_theme())
	gutter_color.a = block_presence_fraction
	border_color.a = block_presence_fraction
	draw_rect(gutter_bounds, gutter_color, true)
	draw_line(
		Vector2(gutter_bounds.end.x, 0.0),
		Vector2(gutter_bounds.end.x, size.y),
		border_color,
		BORDER_LINE_WIDTH_PIXELS
	)


func _draw_block_shells(block_presence_fraction: float, background_color: Color) -> void:
	if block_presence_fraction <= MINIMUM_VISIBLE_ALPHA_FRACTION or _sources.block_capture == null:
		return
	var scale_fraction: float = _sources.block_capture.scale_fraction
	for line_item: BetterDotBlocksTransitionLayout.TransitionLineItem in _animated_items:
		if not line_item.has_block_shell:
			continue
		_draw_single_block_shell(line_item, block_presence_fraction, scale_fraction, background_color)


## Shells are faded by blending toward the background instead of using alpha,
## so a C-block and its nested children do not stack into muddy overlaps.
func _draw_single_block_shell(
	line_item: BetterDotBlocksTransitionLayout.TransitionLineItem,
	opacity_fraction: float,
	scale_fraction: float,
	background_color: Color
) -> void:
	var local_polygon: PackedVector2Array = _build_shell_polygon(line_item, scale_fraction)
	var translated_polygon: PackedVector2Array = Transform2D(0.0, line_item.shell_position_pixels) * local_polygon
	var fill_color: Color = background_color.lerp(line_item.fill_color, opacity_fraction)
	var outline_color: Color = background_color.lerp(
		BetterDotBlocksPaletteTheme.resolve_border_color(line_item.fill_color),
		opacity_fraction
	)
	draw_colored_polygon(translated_polygon, fill_color)
	draw_polyline(
		BetterDotBlocksPolygonGeometry.build_closed_outline(translated_polygon),
		outline_color,
		BetterDotBlocksPaletteTheme.BLOCK_OUTLINE_WIDTH_PIXELS * maxf(1.0, scale_fraction),
		true
	)


func _build_shell_polygon(
	line_item: BetterDotBlocksTransitionLayout.TransitionLineItem,
	scale_fraction: float
) -> PackedVector2Array:
	if line_item.compound_body_height_pixels <= 0.0:
		return BetterDotBlocksPolygonGeometry.build_statement_polygon(
			line_item.shell_size_pixels.x,
			line_item.shell_size_pixels.y,
			scale_fraction
		)
	return BetterDotBlocksPolygonGeometry.build_compound_polygon(
		line_item.shell_size_pixels.x,
		line_item.shell_size_pixels.y,
		line_item.compound_body_height_pixels,
		0.0,
		scale_fraction
	)


func _draw_line_texts(code_side_fraction: float, block_presence_fraction: float) -> void:
	var font_size_pixels: int = _resolve_interpolated_font_size(code_side_fraction)
	var text_color: Color = _resolve_interpolated_text_color(block_presence_fraction)
	var line_number_color: Color = _resolve_interpolated_line_number_color(code_side_fraction)
	var gutter_right_pixels: float = _resolve_interpolated_gutter_right(code_side_fraction)
	for line_item: BetterDotBlocksTransitionLayout.TransitionLineItem in _animated_items:
		var baseline_pixels: Vector2 = line_item.block_baseline_pixels.lerp(
			line_item.code_baseline_pixels,
			code_side_fraction
		)
		if baseline_pixels.y < 0.0 or baseline_pixels.y - float(font_size_pixels) > size.y:
			continue
		draw_string(_sources.font, baseline_pixels, line_item.code_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size_pixels, text_color)
		_draw_line_number(line_item.line_number, gutter_right_pixels, baseline_pixels.y, font_size_pixels, line_number_color)
	_draw_blank_line_numbers(code_side_fraction, font_size_pixels, gutter_right_pixels, line_number_color)


# Blank lines have no text to animate, but both views number them, so their numbers travel
# with the lines around them instead of vanishing for the length of the animation.
func _draw_blank_line_numbers(
	code_side_fraction: float,
	font_size_pixels: int,
	gutter_right_pixels: float,
	line_number_color: Color
) -> void:
	var baselines_by_line_number: Dictionary = {}
	for line_item: BetterDotBlocksTransitionLayout.TransitionLineItem in _animated_items:
		baselines_by_line_number[line_item.line_number] = line_item.block_baseline_pixels.lerp(
			line_item.code_baseline_pixels,
			code_side_fraction
		).y
	var animated_line_numbers: Array = baselines_by_line_number.keys()
	animated_line_numbers.sort()
	for pair_index: int in range(animated_line_numbers.size() - 1):
		var upper_line_number: int = animated_line_numbers[pair_index]
		var lower_line_number: int = animated_line_numbers[pair_index + 1]
		_draw_numbers_between_lines(
			upper_line_number,
			lower_line_number,
			baselines_by_line_number,
			font_size_pixels,
			gutter_right_pixels,
			line_number_color
		)


func _draw_numbers_between_lines(
	upper_line_number: int,
	lower_line_number: int,
	baselines_by_line_number: Dictionary,
	font_size_pixels: int,
	gutter_right_pixels: float,
	line_number_color: Color
) -> void:
	var upper_baseline_pixels: float = baselines_by_line_number[upper_line_number]
	var lower_baseline_pixels: float = baselines_by_line_number[lower_line_number]
	var line_gap_count: int = lower_line_number - upper_line_number
	for missing_line_number: int in range(upper_line_number + 1, lower_line_number):
		var gap_fraction: float = float(missing_line_number - upper_line_number) / float(line_gap_count)
		var baseline_pixels: float = lerpf(upper_baseline_pixels, lower_baseline_pixels, gap_fraction)
		_draw_line_number(missing_line_number, gutter_right_pixels, baseline_pixels, font_size_pixels, line_number_color)


func _draw_line_number(
	line_number: int,
	gutter_right_pixels: float,
	baseline_vertical_pixels: float,
	font_size_pixels: int,
	line_number_color: Color
) -> void:
	var line_label: String = str(line_number)
	var label_width_pixels: float = _sources.font.get_string_size(
		line_label,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		font_size_pixels
	).x
	draw_string(
		_sources.font,
		Vector2(gutter_right_pixels - label_width_pixels, baseline_vertical_pixels),
		line_label,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		font_size_pixels,
		line_number_color
	)


func _resolve_interpolated_font_size(code_side_fraction: float) -> int:
	var block_font_size_pixels: int = BetterDotBlocksPaletteTheme.CODE_FONT_SIZE_PIXELS
	if _sources.block_capture != null:
		block_font_size_pixels = _sources.block_capture.font_size_pixels
	var code_font_size_pixels: int = block_font_size_pixels
	if _sources.code_capture != null:
		code_font_size_pixels = _sources.code_capture.font_size_pixels
	if _sources.block_capture == null:
		block_font_size_pixels = code_font_size_pixels
	return int(roundf(lerpf(float(block_font_size_pixels), float(code_font_size_pixels), code_side_fraction)))


## Dark block text only reads well while the pastel shell behind it is visible,
## so the text color follows the shell opacity rather than the glide.
func _resolve_interpolated_text_color(block_presence_fraction: float) -> Color:
	var code_text_color: Color = BetterDotBlocksPaletteTheme.resolve_unselected_category_text_color(_is_dark_theme())
	if _sources.code_capture != null:
		code_text_color = _sources.code_capture.text_color
	return code_text_color.lerp(BetterDotBlocksPaletteTheme.BLOCK_TEXT_COLOR, block_presence_fraction)


func _resolve_interpolated_line_number_color(code_side_fraction: float) -> Color:
	var block_line_number_color: Color = BetterDotBlocksPaletteTheme.resolve_gutter_text_color(_is_dark_theme())
	var code_line_number_color: Color = block_line_number_color
	if _sources.code_capture != null:
		code_line_number_color = _sources.code_capture.line_number_color
	return block_line_number_color.lerp(code_line_number_color, code_side_fraction)


func _resolve_interpolated_gutter_right(code_side_fraction: float) -> float:
	var block_gutter_right_pixels: float = 0.0
	var code_gutter_right_pixels: float = 0.0
	if _sources.block_capture != null:
		block_gutter_right_pixels = _sources.block_capture.gutter_bounds_pixels.end.x - GUTTER_TEXT_PADDING_PIXELS
		code_gutter_right_pixels = block_gutter_right_pixels
	if _sources.code_capture != null:
		code_gutter_right_pixels = _sources.code_capture.gutter_right_pixels
	if _sources.block_capture == null:
		block_gutter_right_pixels = code_gutter_right_pixels
	return lerpf(block_gutter_right_pixels, code_gutter_right_pixels, code_side_fraction)


func _draw_sliding_palette(palette_presence_fraction: float) -> void:
	if _sources.block_capture == null or _is_using_live_palette():
		return
	var palette_bounds: Rect2 = _sources.block_capture.palette_bounds_pixels
	if palette_bounds.size.x < MINIMUM_PALETTE_WIDTH_PIXELS:
		return
	var slide_offset_pixels: float = (END_PROGRESS_FRACTION - palette_presence_fraction) * palette_bounds.size.x
	var slid_bounds: Rect2 = Rect2(palette_bounds.position - Vector2(slide_offset_pixels, 0.0), palette_bounds.size)
	if slid_bounds.end.x <= MINIMUM_PALETTE_WIDTH_PIXELS:
		return
	var palette_texture: Texture2D = _resolve_palette_texture(palette_bounds.size)
	if palette_texture != null:
		draw_texture_rect(palette_texture, slid_bounds, false)
	else:
		_draw_procedural_palette(slid_bounds)
	var border_color: Color = BetterDotBlocksPaletteTheme.resolve_panel_border_color(_is_dark_theme())
	draw_line(Vector2(slid_bounds.end.x, 0.0), Vector2(slid_bounds.end.x, size.y), border_color, BORDER_LINE_WIDTH_PIXELS)


func _resolve_palette_texture(palette_size_pixels: Vector2) -> Texture2D:
	if _cached_palette_texture == null:
		return null
	var size_difference: Vector2 = (_cached_palette_texture.get_size() - palette_size_pixels).abs()
	if size_difference.x > PALETTE_TEXTURE_SIZE_TOLERANCE_PIXELS or size_difference.y > PALETTE_TEXTURE_SIZE_TOLERANCE_PIXELS:
		return null
	return _cached_palette_texture


func _draw_procedural_palette(palette_bounds: Rect2) -> void:
	var is_dark: bool = _is_dark_theme()
	var scale_fraction: float = _sources.block_capture.scale_fraction
	draw_rect(palette_bounds, BetterDotBlocksPaletteTheme.resolve_palette_surface_color(is_dark), true)
	var header_height_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(DRAWER_HEADER_HEIGHT_PIXELS, scale_fraction)
	draw_line(
		Vector2(palette_bounds.position.x, header_height_pixels),
		Vector2(palette_bounds.end.x, header_height_pixels),
		BetterDotBlocksPaletteTheme.resolve_divider_color(is_dark),
		float(BetterDotBlocksPaletteTheme.CATEGORY_DIVIDER_HEIGHT_PIXELS)
	)
	for preview_index: int in range(DRAWER_PREVIEW_COUNT):
		_draw_procedural_palette_preview(palette_bounds, preview_index, scale_fraction, is_dark)


func _draw_procedural_palette_preview(
	palette_bounds: Rect2,
	preview_index: int,
	scale_fraction: float,
	is_dark: bool
) -> void:
	var margin_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(DRAWER_PREVIEW_MARGIN_PIXELS, scale_fraction)
	var preview_height_pixels: float = BetterDotBlocksPaletteTheme.scale_pixels(DRAWER_PREVIEW_HEIGHT_PIXELS, scale_fraction)
	var preview_step_pixels: float = preview_height_pixels + BetterDotBlocksPaletteTheme.scale_pixels(DRAWER_PREVIEW_GAP_PIXELS, scale_fraction)
	var preview_origin: Vector2 = Vector2(
		palette_bounds.position.x + margin_pixels,
		BetterDotBlocksPaletteTheme.scale_pixels(DRAWER_PREVIEW_TOP_OFFSET_PIXELS, scale_fraction) + (float(preview_index) * preview_step_pixels)
	)
	var preview_width_pixels: float = palette_bounds.size.x * DRAWER_PREVIEW_WIDTH_FRACTION
	var category_id: String = DRAWER_PREVIEW_CATEGORY_IDS[preview_index % DRAWER_PREVIEW_CATEGORY_IDS.size()]
	var preview_polygon: PackedVector2Array = Transform2D(0.0, preview_origin) * BetterDotBlocksPolygonGeometry.build_statement_polygon(
		preview_width_pixels,
		preview_height_pixels,
		scale_fraction
	)
	draw_colored_polygon(preview_polygon, BetterDotBlocksPaletteTheme.resolve_block_fill_color(category_id, is_dark))


func _draw_source_crossfade(progress_fraction: float) -> void:
	if _sources.source_texture == null or _playback.is_reversed:
		return
	var source_alpha_fraction: float = END_PROGRESS_FRACTION - smoothstep(
		START_PROGRESS_FRACTION,
		SOURCE_CROSSFADE_SPAN_FRACTION,
		progress_fraction
	)
	if source_alpha_fraction <= MINIMUM_VISIBLE_ALPHA_FRACTION:
		return
	draw_texture_rect(
		_sources.source_texture,
		Rect2(Vector2.ZERO, size),
		false,
		Color(1.0, 1.0, 1.0, source_alpha_fraction)
	)
