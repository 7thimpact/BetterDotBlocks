@tool
class_name BetterDotBlocksThemeDetector
extends RefCounted
## Synchronizes Godot 4 editor dark/light theme, HiDPI scale, and code font size into workspace state.

const DEFAULT_IS_DARK_THEME: bool = true
const DARK_LUMINANCE_THRESHOLD_FRACTION: float = 0.5
const MINIMUM_OPAQUE_ALPHA_FRACTION: float = 0.05

const DEFAULT_EDITOR_SCALE_FRACTION: float = 1.0
const MINIMUM_EDITOR_SCALE_FRACTION: float = 0.5
const MAXIMUM_EDITOR_SCALE_FRACTION: float = 4.0

const DEFAULT_CODE_FONT_SIZE_PIXELS: int = 14
const REFERENCE_CODE_FONT_SIZE_PIXELS: float = 14.0
const MINIMUM_CODE_FONT_SIZE_PIXELS: int = 8
const MAXIMUM_CODE_FONT_SIZE_PIXELS: int = 48

const SETTING_HIGHLIGHT_BACKGROUND_COLOR: String = "text_editor/theme/highlighting/background_color"
const SETTING_THEME_PRESET: String = "interface/theme/preset"
const SETTING_THEME_BASE_COLOR: String = "interface/theme/base_color"
const SETTING_CODE_FONT_SIZE: String = "interface/editor/code_font_size"

const CODE_EDIT_BACKGROUND_COLOR_NAME: String = "background_color"
const CODE_EDIT_FONT_SIZE_NAME: String = "font_size"
const CODE_EDIT_THEME_TYPE: String = "CodeEdit"
const EDITOR_DARK_COLOR_NAME: String = "dark_color_1"
const EDITOR_BASE_COLOR_NAME: String = "base_color"
const EDITOR_THEME_TYPE: String = "Editor"
const EDITOR_INTERFACE_SINGLETON_NAME: String = "EditorInterface"
const EDITOR_NODE_CLASS_NAME: String = "EditorNode"
const LIGHT_PRESET_KEYWORD: String = "light"
const DARK_PRESET_KEYWORD: String = "dark"


static func is_live_editor_available() -> bool:
	if not Engine.is_editor_hint():
		return false
	if not Engine.has_singleton(EDITOR_INTERFACE_SINGLETON_NAME):
		return false
	var main_loop: MainLoop = Engine.get_main_loop()
	if not (main_loop is SceneTree):
		return false
	var active_scene_tree: SceneTree = main_loop as SceneTree
	var root_window: Window = active_scene_tree.root
	if not is_instance_valid(root_window):
		return false
	return _has_editor_node_child(root_window)


static func is_color_dark(surface_color: Color) -> bool:
	return surface_color.get_luminance() < DARK_LUMINANCE_THRESHOLD_FRACTION


static func compute_proportional_scale_fraction(
	raw_editor_scale_fraction: float,
	code_font_size_pixels: int
) -> float:
	var clamped_scale_fraction: float = clampf(
		raw_editor_scale_fraction,
		MINIMUM_EDITOR_SCALE_FRACTION,
		MAXIMUM_EDITOR_SCALE_FRACTION
	)
	var clamped_font_size_pixels: int = clampi(
		code_font_size_pixels,
		MINIMUM_CODE_FONT_SIZE_PIXELS,
		MAXIMUM_CODE_FONT_SIZE_PIXELS
	)
	var font_ratio_fraction: float = (
		float(clamped_font_size_pixels) / REFERENCE_CODE_FONT_SIZE_PIXELS
	)
	return clamped_scale_fraction * font_ratio_fraction


static func compute_unscaled_font_size_pixels(
	scaled_font_size_pixels: int,
	raw_editor_scale_fraction: float
) -> int:
	var clamped_scale_fraction: float = clampf(
		raw_editor_scale_fraction,
		MINIMUM_EDITOR_SCALE_FRACTION,
		MAXIMUM_EDITOR_SCALE_FRACTION
	)
	var unscaled_font_size_pixels: int = roundi(
		float(scaled_font_size_pixels) / clamped_scale_fraction
	)
	return _clamp_code_font_size_pixels(unscaled_font_size_pixels)


func synchronize_workspace_theme_and_scale(
	workspace_state: BetterDotBlocksWorkspaceState,
	active_code_edit: CodeEdit = null
) -> bool:
	if workspace_state == null:
		return false

	var detected_is_dark_theme: bool = detect_is_dark_theme(active_code_edit)
	var detected_font_size_pixels: int = detect_code_font_size_pixels(active_code_edit)
	var raw_scale_fraction: float = detect_raw_editor_scale_fraction()
	var detected_scale_fraction: float = compute_proportional_scale_fraction(
		raw_scale_fraction,
		detected_font_size_pixels
	)

	var mode_state: BetterDotBlocksWorkspaceState.WorkspaceModeState = workspace_state.mode
	var has_theme_changed: bool = mode_state.is_dark_theme != detected_is_dark_theme
	var has_font_changed: bool = (
		mode_state.base_code_font_size_pixels != detected_font_size_pixels
	)
	var has_scale_changed: bool = not is_equal_approx(
		mode_state.editor_scale_fraction,
		detected_scale_fraction
	)

	mode_state.is_dark_theme = detected_is_dark_theme
	mode_state.base_code_font_size_pixels = detected_font_size_pixels
	mode_state.editor_scale_fraction = detected_scale_fraction
	return has_theme_changed or has_font_changed or has_scale_changed


func detect_is_dark_theme(active_code_edit: CodeEdit = null) -> bool:
	if _has_code_edit_background_override(active_code_edit):
		var override_color: Color = active_code_edit.get_theme_color(
			CODE_EDIT_BACKGROUND_COLOR_NAME
		)
		return is_color_dark(override_color)

	if is_live_editor_available():
		return _detect_live_editor_is_dark_theme(active_code_edit)

	if _has_themed_code_edit_background(active_code_edit):
		var themed_color: Color = active_code_edit.get_theme_color(
			CODE_EDIT_BACKGROUND_COLOR_NAME,
			CODE_EDIT_THEME_TYPE
		)
		return is_color_dark(themed_color)

	return DEFAULT_IS_DARK_THEME


## Returns the code font size before editor scaling, so callers can multiply by editor scale once.
func detect_code_font_size_pixels(active_code_edit: CodeEdit = null) -> int:
	var editor_settings: EditorSettings = fetch_live_editor_settings()
	if _has_numeric_setting(editor_settings, SETTING_CODE_FONT_SIZE):
		var configured_value: Variant = editor_settings.get_setting(SETTING_CODE_FONT_SIZE)
		return _clamp_code_font_size_pixels(int(configured_value))

	# The script editor's override already includes editor scale (and its own text zoom),
	# so it is unscaled here to avoid applying HiDPI scale twice.
	if _has_code_edit_font_size_override(active_code_edit):
		var override_font_size_pixels: int = active_code_edit.get_theme_font_size(
			CODE_EDIT_FONT_SIZE_NAME
		)
		return compute_unscaled_font_size_pixels(
			override_font_size_pixels,
			detect_raw_editor_scale_fraction()
		)

	if _has_themed_code_edit_font_size(active_code_edit):
		var themed_font_size_pixels: int = active_code_edit.get_theme_font_size(
			CODE_EDIT_FONT_SIZE_NAME,
			CODE_EDIT_THEME_TYPE
		)
		return _clamp_code_font_size_pixels(themed_font_size_pixels)

	return DEFAULT_CODE_FONT_SIZE_PIXELS


func detect_raw_editor_scale_fraction() -> float:
	if not is_live_editor_available():
		return DEFAULT_EDITOR_SCALE_FRACTION
	var live_scale_fraction: float = EditorInterface.get_editor_scale()
	return clampf(
		live_scale_fraction,
		MINIMUM_EDITOR_SCALE_FRACTION,
		MAXIMUM_EDITOR_SCALE_FRACTION
	)


func detect_effective_editor_scale_fraction(active_code_edit: CodeEdit = null) -> float:
	var raw_scale_fraction: float = detect_raw_editor_scale_fraction()
	var font_size_pixels: int = detect_code_font_size_pixels(active_code_edit)
	return compute_proportional_scale_fraction(raw_scale_fraction, font_size_pixels)


func fetch_live_editor_settings() -> EditorSettings:
	if not is_live_editor_available():
		return null
	return EditorInterface.get_editor_settings()


func fetch_live_base_control() -> Control:
	if not is_live_editor_available():
		return null
	return EditorInterface.get_base_control()


static func _has_editor_node_child(root_window: Window) -> bool:
	for child_node: Node in root_window.get_children():
		if child_node.get_class() == EDITOR_NODE_CLASS_NAME:
			return true
	return false


func _detect_live_editor_is_dark_theme(active_code_edit: CodeEdit) -> bool:
	var editor_settings: EditorSettings = fetch_live_editor_settings()
	if _has_opaque_color_setting(editor_settings, SETTING_HIGHLIGHT_BACKGROUND_COLOR):
		var highlight_background: Color = editor_settings.get_setting(
			SETTING_HIGHLIGHT_BACKGROUND_COLOR
		)
		return is_color_dark(highlight_background)

	if _has_live_code_edit_background(active_code_edit):
		var code_edit_background: Color = active_code_edit.get_theme_color(
			CODE_EDIT_BACKGROUND_COLOR_NAME,
			CODE_EDIT_THEME_TYPE
		)
		return is_color_dark(code_edit_background)

	if _has_opaque_color_setting(editor_settings, SETTING_THEME_BASE_COLOR):
		var theme_base_color: Color = editor_settings.get_setting(SETTING_THEME_BASE_COLOR)
		return is_color_dark(theme_base_color)

	if _has_preset_theme_hint(editor_settings):
		return _evaluate_preset_is_dark(editor_settings)

	return _detect_base_control_is_dark_theme()


func _detect_base_control_is_dark_theme() -> bool:
	var base_control: Control = fetch_live_base_control()
	if not is_instance_valid(base_control):
		return DEFAULT_IS_DARK_THEME
	if base_control.has_theme_color(EDITOR_DARK_COLOR_NAME, EDITOR_THEME_TYPE):
		var dark_panel_color: Color = base_control.get_theme_color(
			EDITOR_DARK_COLOR_NAME,
			EDITOR_THEME_TYPE
		)
		if dark_panel_color.a > MINIMUM_OPAQUE_ALPHA_FRACTION:
			return is_color_dark(dark_panel_color)
	if base_control.has_theme_color(EDITOR_BASE_COLOR_NAME, EDITOR_THEME_TYPE):
		var editor_base_color: Color = base_control.get_theme_color(
			EDITOR_BASE_COLOR_NAME,
			EDITOR_THEME_TYPE
		)
		if editor_base_color.a > MINIMUM_OPAQUE_ALPHA_FRACTION:
			return is_color_dark(editor_base_color)
	return DEFAULT_IS_DARK_THEME


static func _has_opaque_color_setting(
	editor_settings: EditorSettings,
	setting_path: String
) -> bool:
	if editor_settings == null or not editor_settings.has_setting(setting_path):
		return false
	var setting_value: Variant = editor_settings.get_setting(setting_path)
	if typeof(setting_value) != TYPE_COLOR:
		return false
	var setting_color: Color = setting_value
	return setting_color.a > MINIMUM_OPAQUE_ALPHA_FRACTION


static func _has_numeric_setting(
	editor_settings: EditorSettings,
	setting_path: String
) -> bool:
	if editor_settings == null or not editor_settings.has_setting(setting_path):
		return false
	var setting_type: int = typeof(editor_settings.get_setting(setting_path))
	return setting_type == TYPE_INT or setting_type == TYPE_FLOAT


static func _has_preset_theme_hint(editor_settings: EditorSettings) -> bool:
	if editor_settings == null or not editor_settings.has_setting(SETTING_THEME_PRESET):
		return false
	var preset_value: Variant = editor_settings.get_setting(SETTING_THEME_PRESET)
	if typeof(preset_value) != TYPE_STRING:
		return false
	var normalized_preset: String = String(preset_value).to_lower()
	var has_light_keyword: bool = normalized_preset.contains(LIGHT_PRESET_KEYWORD)
	var has_dark_keyword: bool = normalized_preset.contains(DARK_PRESET_KEYWORD)
	return has_light_keyword or has_dark_keyword


static func _evaluate_preset_is_dark(editor_settings: EditorSettings) -> bool:
	var preset_name: String = String(editor_settings.get_setting(SETTING_THEME_PRESET)).to_lower()
	if preset_name.contains(LIGHT_PRESET_KEYWORD):
		return false
	return true


static func _has_code_edit_background_override(active_code_edit: CodeEdit) -> bool:
	if not is_instance_valid(active_code_edit):
		return false
	if not active_code_edit.has_theme_color_override(CODE_EDIT_BACKGROUND_COLOR_NAME):
		return false
	var override_color: Color = active_code_edit.get_theme_color(CODE_EDIT_BACKGROUND_COLOR_NAME)
	return override_color.a > MINIMUM_OPAQUE_ALPHA_FRACTION


static func _has_themed_code_edit_background(active_code_edit: CodeEdit) -> bool:
	if not is_instance_valid(active_code_edit) or active_code_edit.theme == null:
		return false
	return _has_live_code_edit_background(active_code_edit)


static func _has_live_code_edit_background(active_code_edit: CodeEdit) -> bool:
	if not is_instance_valid(active_code_edit):
		return false
	if not active_code_edit.has_theme_color(CODE_EDIT_BACKGROUND_COLOR_NAME, CODE_EDIT_THEME_TYPE):
		return false
	var background_color: Color = active_code_edit.get_theme_color(
		CODE_EDIT_BACKGROUND_COLOR_NAME,
		CODE_EDIT_THEME_TYPE
	)
	return background_color.a > MINIMUM_OPAQUE_ALPHA_FRACTION


static func _has_code_edit_font_size_override(active_code_edit: CodeEdit) -> bool:
	if not is_instance_valid(active_code_edit):
		return false
	if not active_code_edit.has_theme_font_size_override(CODE_EDIT_FONT_SIZE_NAME):
		return false
	return active_code_edit.get_theme_font_size(CODE_EDIT_FONT_SIZE_NAME) > 0


static func _has_themed_code_edit_font_size(active_code_edit: CodeEdit) -> bool:
	if not is_instance_valid(active_code_edit) or active_code_edit.theme == null:
		return false
	if not active_code_edit.has_theme_font_size(CODE_EDIT_FONT_SIZE_NAME, CODE_EDIT_THEME_TYPE):
		return false
	var font_size_pixels: int = active_code_edit.get_theme_font_size(
		CODE_EDIT_FONT_SIZE_NAME,
		CODE_EDIT_THEME_TYPE
	)
	return font_size_pixels > 0


static func _clamp_code_font_size_pixels(font_size_pixels: int) -> int:
	return clampi(
		font_size_pixels,
		MINIMUM_CODE_FONT_SIZE_PIXELS,
		MAXIMUM_CODE_FONT_SIZE_PIXELS
	)
