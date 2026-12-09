extends RefCounted
## Headless checks for issue #5 sizing (code-font matching, palette proportion, zoom scope)
## and issue #3 dark/light surface re-sync. Run from run_headless_tests.gd.

const NARROW_SCRIPT_TAB_WIDTH_PIXELS: float = 874.0
const MEDIUM_SCRIPT_TAB_WIDTH_PIXELS: float = 1200.0
const WIDE_SCRIPT_TAB_WIDTH_PIXELS: float = 1834.0
const HIGH_DENSITY_SCRIPT_TAB_WIDTH_PIXELS: float = 775.0
const WORKSPACE_HEIGHT_PIXELS: float = 700.0
const USER_DRAGGED_SPLIT_OFFSET_PIXELS: int = 500
const PIXEL_TOLERANCE: float = 1.0

var _assert_true: Callable
var _assert_equals: Callable


func run(scene_tree: SceneTree, assert_true: Callable, assert_equals: Callable) -> void:
	_assert_true = assert_true
	_assert_equals = assert_equals
	_verify_code_font_scale_math()
	_verify_zoom_scope_and_scale_floor()
	_verify_palette_width_proportions()
	await _verify_workspace_palette_split(scene_tree)
	_verify_theme_surface_resync(scene_tree)


func _verify_code_font_scale_math() -> void:
	_assert_true.call(
		is_equal_approx(BetterDotBlocksThemeDetector.compute_proportional_scale_fraction(1.5, 14), 1.5),
		"HiDPI 1.5x with the default code font scales blocks by exactly 1.5x (issue #5)"
	)
	_assert_true.call(
		is_equal_approx(
			BetterDotBlocksThemeDetector.compute_proportional_scale_fraction(1.0, 20),
			20.0 / 14.0
		),
		"A 20 px code font scales block text to 20 px (issue #5)"
	)
	var unscaled_at_one_and_half: int = BetterDotBlocksThemeDetector.compute_unscaled_font_size_pixels(21, 1.5)
	var unscaled_at_double: int = BetterDotBlocksThemeDetector.compute_unscaled_font_size_pixels(28, 2.0)
	_assert_true.call(
		unscaled_at_one_and_half == 14 and unscaled_at_double == 14,
		"Script editor font overrides are unscaled so HiDPI scale is not applied twice (issue #5)"
	)


func _verify_zoom_scope_and_scale_floor() -> void:
	var workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	workspace.mode.editor_scale_fraction = 1.5
	workspace.set_zoom_fraction(2.0)
	_assert_true.call(
		is_equal_approx(workspace.compute_interface_scale_fraction(), 1.5)
		and is_equal_approx(workspace.compute_effective_scale_fraction(), 3.0),
		"Canvas zoom scales the canvas but not the palette or toolbar (issue #5)"
	)
	workspace.mode.editor_scale_fraction = 0.5
	_assert_true.call(
		is_equal_approx(
			workspace.compute_interface_scale_fraction(),
			BetterDotBlocksWorkspaceState.MINIMUM_INTERFACE_SCALE_FRACTION
		),
		"Tiny code fonts are floored to a legible interface scale"
	)


func _verify_palette_width_proportions() -> void:
	var minimum_width_pixels: float = float(BetterDotBlocksPaletteTheme.PALETTE_MINIMUM_WIDTH_PIXELS)
	var maximum_width_pixels: float = float(BetterDotBlocksPaletteTheme.PALETTE_MAXIMUM_WIDTH_PIXELS)
	_assert_true.call(
		is_equal_approx(_palette_width(NARROW_SCRIPT_TAB_WIDTH_PIXELS, 1.0), minimum_width_pixels),
		"Narrow Script tab clamps the palette to its minimum width"
	)
	_assert_true.call(
		is_equal_approx(
			_palette_width(MEDIUM_SCRIPT_TAB_WIDTH_PIXELS, 1.0),
			MEDIUM_SCRIPT_TAB_WIDTH_PIXELS * BetterDotBlocksPaletteTheme.PALETTE_WIDTH_WINDOW_FRACTION
		),
		"Medium Script tab gives the palette its window-proportional share"
	)
	_assert_true.call(
		is_equal_approx(_palette_width(WIDE_SCRIPT_TAB_WIDTH_PIXELS, 1.0), maximum_width_pixels),
		"Wide Script tab caps the palette so the canvas gets the extra room"
	)
	_assert_true.call(
		is_equal_approx(
			_palette_width(HIGH_DENSITY_SCRIPT_TAB_WIDTH_PIXELS, 1.5),
			HIGH_DENSITY_SCRIPT_TAB_WIDTH_PIXELS * BetterDotBlocksPaletteTheme.PALETTE_MAXIMUM_WINDOW_FRACTION
		),
		"HiDPI palette never takes more than its maximum window fraction"
	)
	_assert_true.call(
		is_equal_approx(_palette_width(0.0, 1.0), minimum_width_pixels),
		"Palette width falls back to the minimum before layout"
	)


func _verify_workspace_palette_split(scene_tree: SceneTree) -> void:
	var workspace_view: BetterDotBlocksWorkspaceView = _create_workspace_view(scene_tree, true)
	workspace_view.size = Vector2(MEDIUM_SCRIPT_TAB_WIDTH_PIXELS, WORKSPACE_HEIGHT_PIXELS)
	await scene_tree.process_frame
	await scene_tree.process_frame
	var expected_width_pixels: float = _palette_width(MEDIUM_SCRIPT_TAB_WIDTH_PIXELS, 1.0)
	var initial_width_pixels: float = workspace_view.get_palette_column_width_pixels()
	_assert_true.call(
		absf(initial_width_pixels - expected_width_pixels) <= PIXEL_TOLERANCE,
		"Workspace palette column follows the window-proportional width (issue #5)"
	)

	workspace_view.call("_handle_zoom_step_requested", 5)
	await scene_tree.process_frame
	_assert_true.call(
		absf(workspace_view.get_palette_column_width_pixels() - initial_width_pixels) <= PIXEL_TOLERANCE,
		"Zooming the canvas leaves the palette width unchanged (issue #5)"
	)

	workspace_view.dragged.emit(USER_DRAGGED_SPLIT_OFFSET_PIXELS)
	workspace_view.split_offset = USER_DRAGGED_SPLIT_OFFSET_PIXELS
	workspace_view.size = Vector2(WIDE_SCRIPT_TAB_WIDTH_PIXELS, WORKSPACE_HEIGHT_PIXELS)
	await scene_tree.process_frame
	_assert_equals.call(
		workspace_view.split_offset,
		USER_DRAGGED_SPLIT_OFFSET_PIXELS,
		"A user-dragged palette divider survives window resizes"
	)
	workspace_view.free()


func _verify_theme_surface_resync(scene_tree: SceneTree) -> void:
	var workspace_view: BetterDotBlocksWorkspaceView = _create_workspace_view(scene_tree, true)
	var dark_canvas_color: Color = _read_panel_color(workspace_view.get_canvas_panel())
	var workspace: BetterDotBlocksWorkspaceState = workspace_view.get("_workspace_state")
	workspace.mode.is_dark_theme = false
	workspace_view.apply_theme_and_scale()
	var light_canvas_color: Color = _read_panel_color(workspace_view.get_canvas_panel())
	_assert_true.call(
		dark_canvas_color == BetterDotBlocksPaletteTheme.DARK_CANVAS_SURFACE_COLOR
		and light_canvas_color == BetterDotBlocksPaletteTheme.SURFACE_WHITE_COLOR,
		"Canvas surface re-syncs between dark and light editor themes (issue #3)"
	)
	workspace_view.free()


func _create_workspace_view(scene_tree: SceneTree, is_dark_theme: bool) -> BetterDotBlocksWorkspaceView:
	var catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()
	var workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	workspace.mode.is_dark_theme = is_dark_theme
	catalog.populate_workspace_palette(workspace)
	var workspace_view: BetterDotBlocksWorkspaceView = BetterDotBlocksWorkspaceView.new()
	scene_tree.root.add_child(workspace_view)
	workspace_view.initialize_workspace(workspace, catalog)
	return workspace_view


func _read_panel_color(panel: PanelContainer) -> Color:
	var panel_style: StyleBoxFlat = panel.get_theme_stylebox("panel") as StyleBoxFlat
	if panel_style == null:
		return Color.TRANSPARENT
	return panel_style.bg_color


func _palette_width(workspace_width_pixels: float, scale_fraction: float) -> float:
	return BetterDotBlocksPaletteTheme.compute_palette_width_pixels(workspace_width_pixels, scale_fraction)
