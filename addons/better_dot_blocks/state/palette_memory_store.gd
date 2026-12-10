@tool
class_name BetterDotBlocksPaletteMemoryStore
extends RefCounted
## Saves recent palette searches and pinned blocks so they survive editor restarts.

const SECTION_PALETTE: String = "palette"
const KEY_RECENT_SEARCHES: String = "recent_searches"
const KEY_PINNED_TEMPLATE_IDS: String = "pinned_template_ids"
const STORAGE_FILE_NAME: String = "better_dot_blocks_palette.cfg"
const FALLBACK_STORAGE_DIRECTORY_PATH: String = "user://"

## Empty disables persistence, which keeps headless tests from touching real editor files.
var storage_file_path: String = ""


func _init(file_path: String = "") -> void:
	storage_file_path = file_path


## Per-project editor settings live under .godot/, which projects already keep out of version control.
static func resolve_editor_storage_file_path() -> String:
	if not Engine.is_editor_hint():
		return FALLBACK_STORAGE_DIRECTORY_PATH.path_join(STORAGE_FILE_NAME)
	var project_settings_directory: String = (
		EditorInterface.get_editor_paths().get_project_settings_dir()
	)
	if project_settings_directory.is_empty():
		return FALLBACK_STORAGE_DIRECTORY_PATH.path_join(STORAGE_FILE_NAME)
	return project_settings_directory.path_join(STORAGE_FILE_NAME)


func load_into_workspace(workspace: BetterDotBlocksWorkspaceState) -> bool:
	if storage_file_path.is_empty() or workspace == null:
		return false
	if not FileAccess.file_exists(storage_file_path):
		return false
	var config_file: ConfigFile = ConfigFile.new()
	if config_file.load(storage_file_path) != OK:
		return false
	var stored_searches: Array[String] = _read_string_list(config_file, KEY_RECENT_SEARCHES)
	if stored_searches.size() > BetterDotBlocksWorkspaceState.MAXIMUM_RECENT_SEARCH_COUNT:
		stored_searches.resize(BetterDotBlocksWorkspaceState.MAXIMUM_RECENT_SEARCH_COUNT)
	workspace.palette.recent_searches = stored_searches
	workspace.palette.pinned_template_ids = _read_string_list(config_file, KEY_PINNED_TEMPLATE_IDS)
	return true


func save_from_workspace(workspace: BetterDotBlocksWorkspaceState) -> bool:
	if storage_file_path.is_empty() or workspace == null:
		return false
	var config_file: ConfigFile = ConfigFile.new()
	config_file.set_value(
		SECTION_PALETTE,
		KEY_RECENT_SEARCHES,
		PackedStringArray(workspace.palette.recent_searches)
	)
	config_file.set_value(
		SECTION_PALETTE,
		KEY_PINNED_TEMPLATE_IDS,
		PackedStringArray(workspace.palette.pinned_template_ids)
	)
	return config_file.save(storage_file_path) == OK


## Tolerates hand-edited or older files: anything that is not a list of strings reads as empty.
static func _read_string_list(config_file: ConfigFile, key: String) -> Array[String]:
	var string_list: Array[String] = []
	var stored_value: Variant = config_file.get_value(SECTION_PALETTE, key, PackedStringArray())
	if not (stored_value is PackedStringArray or stored_value is Array):
		return string_list
	for stored_entry: Variant in stored_value:
		var entry_text: String = str(stored_entry).strip_edges()
		if entry_text.is_empty() or string_list.has(entry_text):
			continue
		string_list.append(entry_text)
	return string_list
