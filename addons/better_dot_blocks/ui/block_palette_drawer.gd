@tool
class_name BetterDotBlocksPaletteDrawer
extends PanelContainer
## Scrollable white Droplet block drawer displaying template previews for the active category.

signal template_activated(template_id: String)

const DRAWER_BORDER_WIDTH_PIXELS: int = 1

var _scroll_area: ScrollContainer = null
var _template_stack: VBoxContainer = null


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_apply_surface_style()
	_build_scroll_hierarchy()


func show_templates(templates: Array[BetterDotBlocksTemplate]) -> void:
	if _template_stack == null:
		return
	_clear_template_widgets()
	if _scroll_area != null:
		_scroll_area.scroll_vertical = 0

	for template: BetterDotBlocksTemplate in templates:
		if template == null:
			continue
		var preview_widget: BetterDotBlocksBlockWidget = _create_preview_widget(template)
		_template_stack.add_child(preview_widget)


func _apply_surface_style() -> void:
	var surface_style: StyleBoxFlat = StyleBoxFlat.new()
	surface_style.bg_color = BetterDotBlocksPaletteTheme.SURFACE_WHITE_COLOR
	surface_style.border_width_right = DRAWER_BORDER_WIDTH_PIXELS
	surface_style.border_color = BetterDotBlocksPaletteTheme.PANEL_BORDER_COLOR
	add_theme_stylebox_override("panel", surface_style)


func _build_scroll_hierarchy() -> void:
	_scroll_area = ScrollContainer.new()
	_scroll_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll_area.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(_scroll_area)

	var content_margin: MarginContainer = MarginContainer.new()
	content_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var padding_pixels: int = BetterDotBlocksPaletteTheme.PALETTE_DRAWER_PADDING_PIXELS
	content_margin.add_theme_constant_override("margin_left", padding_pixels)
	content_margin.add_theme_constant_override("margin_right", padding_pixels)
	content_margin.add_theme_constant_override("margin_top", padding_pixels)
	content_margin.add_theme_constant_override("margin_bottom", padding_pixels)
	_scroll_area.add_child(content_margin)

	_template_stack = VBoxContainer.new()
	_template_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_template_stack.add_theme_constant_override(
		"separation",
		BetterDotBlocksPaletteTheme.PALETTE_BLOCK_SPACING_PIXELS
	)
	content_margin.add_child(_template_stack)


func _create_preview_widget(template: BetterDotBlocksTemplate) -> BetterDotBlocksBlockWidget:
	var preview_widget: BetterDotBlocksBlockWidget = BetterDotBlocksBlockWidget.new()
	preview_widget.configure_for_palette_template(template)
	preview_widget.palette_template_clicked.connect(_handle_template_clicked)
	return preview_widget


func _handle_template_clicked(template_id: String) -> void:
	template_activated.emit(template_id)


func _clear_template_widgets() -> void:
	if _template_stack == null:
		return
	for existing_child: Node in _template_stack.get_children():
		_template_stack.remove_child(existing_child)
		existing_child.queue_free()
