# BetterDotBlocks: Quality-of-Life Feature Proposal

**Goal:** make the block view feel like Scratch / PenguinMod to author in (approachable palette, dropdowns, hats, "Make a Variable") while keeping Droplet's model: every block is exactly the GDScript text beside its line number, and switching views never loses or rewrites anything the user didn't touch.

**How to read this.** Features are ordered by value per effort within each tier. Each one is written so it can become a GitHub issue directly. Sizes assume one agent working with headless tests: **S** is a day or less, **M** is 2–4 days, **L** is 1–2 weeks. All new code follows the PLAN.md coding rules (clean naming, nested state with at most 3 dot levels, no nesting deeper than 2 levels, `@tool`). "Mimics" names the reference behaviour being copied.

Grounded against `claude/github-issues-review-u6mfdy` at `c587fad`. That includes a headless render of `examples/sample_player.gd` in dark mode, the Sensing CB2D palette, and probes of the parser, serializer and tree editor.

---

## 0. Baseline and scheduling

### 0.1 Gaps found on `c587fad` (hand to the in-flight agents, verify before starting)

These are half-done features that the README already advertises. Several features below assume they work.

| # | Gap (verified) | Where | Owner |
|---|---|---|---|
| B1 | Palette click and canvas drop call `insert_template_into_workspace()`, which passes **no catalog**. Multi-line presets (e.g. *CB2D if on edge, bounce*) then serialize with every line after the first at the wrong indent, and `if () then () else ()` never spawns its `else:`. The catalog path (`insert_template_at_position(..., catalog)`) is correct. | `ui/block_workspace_view.gd::_insert_template_by_id`, `state/block_tree_editor.gd` | drag/drop |
| B2 | Several widget signals are never connected. Selection, context-menu **Duplicate**, socket drops, and drag-to-palette trash all do nothing. There is no `Delete` key handler, and nothing emits `move_requested`. Canvas blocks have no drop target: `evaluate_canvas_drop` / `perform_canvas_drop` are called but not implemented, and the canvas accepts only palette drags. | `ui/droplet_block_widget.gd` (`block_selected`, `duplicate_requested`, `item_dropped_into_socket`), `ui/block_canvas_panel.gd`, `ui/block_palette_drawer.gd` / `ui/palette_category_header.gd` (`canvas_block_trashed`) | drag/drop |
| B3 | Every socket keystroke replaces the whole `CodeEdit.text`. Checked headlessly in Godot 4.3: `set_text` is undoable, but it **moves the caret to line 1 and clears breakpoints**. | `integration/script_editor_bridge.gd::flush_blocks_to_code_edit` | fixed by feature 4 |

### 0.2 Which features touch in-flight work

In-flight areas: **A** is drag/drop and styling (`ui/droplet_block_widget.gd`, `state/block_tree_editor.gd`). **B** is transitions (`ui/mode_transition_animator.gd`, `integration/script_editor_bridge.gd`). **C** is sizing and theme (`catalog/droplet_palette_theme.gd`, `integration/editor_theme_detector.gd`, layout/metrics in canvas, palette and header).

| Can start now (no A/B/C files) | After A | After B | After C |
|---|---|---|---|
| 1 Preset recognition, 2 menus (parser/catalog half), 3 prefix strip + tooltip text, 4 indent preservation (parser/serializer half), 5 search backend, 12 hats (YAML/classifier half), 14 comments (classifier half) | 2 dropdown widget, 7 keyboard, 8 context menu, 10 shapes, 11 Make a Variable, 15 collapse, 16 drag modes, 19 nested expressions | 4 diff sync, 6 caret sync, 9 undo, 17 error marks | 5 search field, 10 shapes, 11 button row, 21 colour schemes, 22 flyout |

---

## Tier 1: highest value per effort

### 1. Preset recognition on parse (friendly blocks survive a round trip) · `M` · mimics: Droplet + Scratch
**Copies:** Droplet re-derives blocks from text every time, and text that matches a palette block *becomes* that block. Scratch blocks keep their identity.
**Value:** Today a "move (10) steps" block becomes a generic `compound_assign_add` block (or a raw line) the next time the script is opened, because `reload_blocks_from_active_script()` runs on every toggle and tab switch. Its category colour, tooltip, help note and (after feature 2) dropdowns are lost. Every preset-aware feature depends on this.
**Change:**
- New `catalog/preset_pattern_matcher.gd` (`BetterDotBlocksPresetPatternMatcher`), built by `BetterDotBlocksPaletteCatalog` after `load_presets_from_directory()`. For each single-line preset template it compiles `code_pattern` into an anchored `RegEx`: literal segments are escaped, and each `{n}` becomes a lazy capture group. It pre-filters by the longest literal segment (`String.contains`) before running the regex.
- Accept a match only if every capture has balanced brackets and quotes (reuse `BetterDotBlocksGdscriptClassifier._bracket_delta` / `_advance_quote_state`).
- Skip **generic** patterns with fewer than `MINIMUM_LITERAL_CHARACTER_COUNT` (≈6) non-space literal characters outside sockets. Otherwise `{0} += {1}` ("change () by ()") would swallow every `+=`, and `({0}) ({1}) ({2})` would swallow every operator.
- Ambiguity: the same snippet exists in four node-type categories. Prefer the category visible under `resolve_effective_node_filter()`. The parser learns `extends` from a quick first-lines scan before classifying.
- `BetterDotBlocksGdscriptClassifier.classify_statement()`: after keyword and compound-header classification, before compound-assignment, call and raw fallback, try `catalog.match_preset_statement(text, node_filter)`. Build the node with `_instantiate_with_values()` so sockets hold the captured text.
- Stage 2 (separate issue): multi-line presets match a run of consecutive sibling statements.

**Accept (headless):**
- For every single-line, non-generic preset template, `serialize(create_from_template(t))` reparses to a node with `template_id == t.identity.template_id` (under that template's node filter), and the text round-trips byte-for-byte.
- `x += 1` still classifies as `compound_assign_add`.
- The existing `_verify_parser_and_serializer_round_trip` and `_verify_lossless_raw_fallback` stay green.

### 2. Real dropdown sockets driven by YAML menus · `M` · mimics: Scratch + Droplet
**Copies:** Scratch's `[space ▾]` dropdown inputs. Droplet's per-argument `dropdown` option lists, where the socket stays editable text with an arrow.
**Value:** About 70 preset lines describe dropdown options that today live only in YAML comments ("dropdown: space -> KEY_SPACE, up arrow -> KEY_UP …"). Users see raw `KEY_SPACE`, `MOUSE_BUTTON_WHEEL_UP` and a clipped `Time.get_datetim…` in the palette (confirmed in the render). Issue #9's remaining item, issue #7's remaining item.
**YAML syntax (backward compatible):**
```yaml
BDBC: True
Menus:                       # new optional top-level section, same 2-level shape as Categories
  keys:
    space: KEY_SPACE         # label: GDScript (first entry is the default)
    up arrow: KEY_UP
    left arrow: KEY_LEFT
  datetime_parts:
    year: Time.get_datetime_dict_from_system()["year"]
    month: Time.get_datetime_dict_from_system()["month"]
Categories:
  Sensing Node2D:
    N2D key (v) pressed?: Input.is_key_pressed(([MENU,keys,KEY_SPACE]))
    N2D current (v): ([MENU,datetime_parts])          # default omitted -> first option's code
```
- `[MENU,<menu_id>,<default>]`: `menu_id` is an identifier, so it cannot contain commas. Everything after the second comma is the literal default and may itself contain commas. It follows the same `( … )` wrapping rule as `[INPUT,…]`.
- `[INPUT,X]` is unchanged and means a free-text socket. Files without `Menus:` behave exactly as today.
- **Defaults stay valid GDScript:** the default is either the literal default or the first option's code. The loader `push_warning`s if a menu id is unknown, and then the socket degrades to free text.
- Fix marker scanning to close on the **matching** `]` (depth count), so defaults like `…["year"]` work. Existing files parse identically.
- Menus merge across files like categories: a later file's menu with the same id replaces the earlier one.

**Change:**
- `catalog/bdbc_yaml_parser.gd`: parse the `Menus:` section and `[MENU,…]` in `_parse_snippet_tokens()`. Add `ParsedPresetResult.menus`.
- New `state/socket_menu.gd` (`BetterDotBlocksSocketMenu`): `menu_id`, `option_labels: Array[String]`, `option_codes: Array[String]`, `labels_by_code: Dictionary`.
- `BetterDotBlocksTemplate.TemplateFormat.socket_menu_ids: Array[String]`, with `""` meaning free text.
- `BetterDotBlocksSocketData.menu_id: String = ""`, copied by `duplicate_socket()` and `_build_default_sockets()`.
- `BetterDotBlocksPaletteCatalog.menus_by_id`.
- Widget (`droplet_block_widget.gd::_create_socket_line_edit`): a socket with a menu draws a `▾` affordance, and clicking it opens a `PopupMenu` of labels. The socket text stays editable (Droplet). When `current_text` equals an option's code, the socket *displays* the label (e.g. `space ▾`). Serialization always writes the code.
- Migrate the bundled presets' dropdown comments into `Menus:`. Keep the comments as authoring notes.

**Schedule:** parser, catalog and data work can start now. The widget part waits for A. It relies on feature 1 so that menus survive a reparse.
**Accept:**
- Headless: `Input.is_key_pressed(([MENU,keys,KEY_SPACE]))` yields a template with `default_socket_values == ["KEY_SPACE"]` and `socket_menu_ids == ["keys"]`.
- Selecting "up arrow" sets `current_text == "KEY_UP"`, and the serialized line is `Input.is_key_pressed(KEY_UP)`.
- `_verify_preset_blocks_compile` passes after migration.
- A pre-feature YAML file loads with identical templates.

### 3. Palette labels without the node prefix, and GDScript tooltips everywhere · `S` · mimics: Scratch + Droplet (Code.org palette tooltips)
**Copies:** Scratch palettes show "move (10) steps", not "CB2D move (10) steps". Code.org's Droplet palette shows the code or docs on hover.
**Value:** Every preset block starts with a 4-character node-type tag that the filter already shows (see the render). It wastes about 40 px of a roughly 260 px drawer and pushes sockets off-screen. Core templates (`print`, `if`, `for`…) have no tooltip at all, and canvas blocks set `tooltip_text = ""`.
**Change:**
- Catalog, at preset load: if a palette label starts with the category's `NODE_TAG_ABBREVIATIONS_BY_TAG` value plus a space, strip it from `palette_label_segments`. Keep the full key in a new `TemplateIdentity.display_key` for search (feature 5) and help.
- `_register_statement/_value/_compound` fill `tooltip_summary` with `GDScript: <expanded default code>`.
- `configure_for_canvas_node()` sets a tooltip of the preset name plus its note when the node's `template_id` resolves to a preset (works with feature 1).

**Accept:** the palette label for `CB2D move () steps` starts with `move`. Every palette template has a non-empty `tooltip_summary`. A canvas node created from a preset has a tooltip containing the preset note.

### 4. Edit the text, don't rewrite it (indent style, caret, breakpoints, minimal-diff sync) · `M` · mimics: Droplet
**Copies:** Droplet's "blocks are the text". A block edit is a local text edit, and nothing else in the file moves.
**Value:** Today the first block edit converts a space-indented file to tabs, puts the caret on line 1 and clears every breakpoint (B3). This is the most likely reason a Godot user would abandon block mode.
**Change:**
- `gdscript_parser.gd`: detect the document's indent unit (tab or N spaces) from the first indented line. Store it in `WorkspaceDocumentState.indentation_unit`. `gdscript_serializer.gd` uses it instead of the `INDENTATION_UNIT` constant.
- `script_editor_bridge.gd::flush_blocks_to_code_edit`: diff old and new serialized text by common prefix and suffix lines. Replace only the changed line range inside `begin_complex_operation()` / `end_complex_operation()` (`remove_text` + `insert_text_at_caret`). Then restore the caret line/column and `scroll_vertical`. Breakpoints, bookmarks and folds on untouched lines are kept by `TextEdit`'s own line bookkeeping.
- Debounce socket keystrokes. The model updates immediately, but the flush runs on `SOCKET_FLUSH_DELAY_SECONDS` (≈0.4 s) or on focus exit. That keeps the undo history coarse (feature 9) and avoids per-keystroke reparsing by Godot's script validator.

**Schedule:** parser and serializer half now. Bridge half after B.
**Accept (headless, real `CodeEdit`):**
- A 4-space-indented script stays 4-space after a socket edit.
- With a breakpoint on line 10 and the caret on line 20, editing a socket on line 3 leaves the breakpoint on line 10 and the caret on line 20.
- One `undo()` restores the previous text.

### 5. Palette search · `S`–`M` · mimics: Snap! "find blocks" (Ctrl+F); Scratch-family palettes
**Status: implemented**, plus the 5 most recent searches as chips and a Pinned category (right-click a block → Pin), both saved per project. See README "Block Search & Pinned Blocks".
**Copies:** type to filter blocks across all categories, then click or press Enter to insert.
**Value:** 671 templates across 42 categories. Finding "key pressed" means guessing the category. Search also exposes the YAML notes ("closest alternative …").
**Change:**
- `BetterDotBlocksPaletteCatalog.search_templates(query, node_filter) -> Array[BetterDotBlocksTemplate]`. Scoring, best first: word-prefix match on `display_key`, then substring of the label, then substring of `code_pattern`, then substring of the note. It respects `list_visible_categories_for_workspace()`.
- `block_palette_drawer.gd`: a `LineEdit` above the template stack. A non-empty query shows results grouped under thin category headings with accent bars. Esc clears. Enter inserts the first result at the current target (same path as a palette click).
- Canvas `Ctrl/Cmd+F` focuses the field.

**Schedule:** backend now. The field waits for C (drawer layout).
**Accept:** with the CharacterBody2D filter, `search_templates("key pressed")` ranks the CB2D `key () pressed?` template first and returns no N2D/N3D templates. An empty query restores the selected category. Enter on a result inserts exactly one block.

### 6. Caret and block-selection sync across the toggle · `S`–`M` · mimics: Droplet
**Copies:** Droplet's melt and freeze keep the same lines on screen and keep the cursor's line.
**Value:** Toggling currently resets your place. On a 300-line script, "Show Blocks" lands at the top with nothing selected.
**Change:**
- `script_editor_bridge.gd::_enable_block_mode`: after the reparse, find the deepest node whose `line_number` range contains `get_caret_line() + 1`. Set `selected_node_id`, and scroll the canvas so the block's offset from the viewport top equals the caret line's.
- `_disable_block_mode`: put the caret on the selected node's line and keep the first visible line.
- `block_canvas_panel.gd`: add `scroll_node_into_view(node_id, offset_pixels)` and `find_node_id_at_line(line)`.

**Schedule:** after B. The animator already computes matching line positions.
**Accept (headless):** caret on line 25, then Show Blocks, gives a selected node whose `line_number` is 25 (or whose body contains it). Select the node on line 12, then Show Text, and the caret line is 11 (0-based).

### 7. Keyboard editing, and clipboard as GDScript text · `M` · mimics: Droplet (copy/paste is text) + Godot editor conventions
**Copies:** Droplet copies blocks as text and parses pasted text into blocks.
**Value:** No keyboard path exists today: no `Delete`, and no way to move a block without dragging (B2). Pasting code from docs or forums straight into block view is a strong "one-to-one" demo.
**Change:** canvas-level `_unhandled_key_input` in `block_canvas_panel.gd`, routed to `BetterDotBlocksTreeEditor`:
- `Up`/`Down` select the previous or next block in line order. `Left`/`Right` select the parent or first child.
- `Enter`/`F2` focus the first socket. `Tab`/`Shift+Tab` cycle sockets, then move to the next block. `Esc` returns from a socket to block selection.
- `Delete`/`Backspace` delete. `Ctrl+D` duplicates. `Alt+Up/Down` reorders via the existing `move_node_within_parent()`.
- `Ctrl+C/X` put the selected block's serialized GDScript on `DisplayServer.clipboard_set()`.
- `Ctrl+V` dedents the clipboard, parses it with `BetterDotBlocksGdscriptAdapter.parse_source_into_blocks()`, and inserts after the selection through a new `insert_nodes_at(workspace, nodes, container_id, index)`.
- Use the built-in `ui_copy` / `ui_paste` / `ui_cut` actions so platform bindings (Cmd on macOS) work.
- A focused socket `LineEdit` keeps its native shortcuts.

**Schedule:** after A.
**Accept (headless, `push_input`):** select line 5, press Down, and line 6 is selected. `Alt+Up` swaps two statements. Pasting `"if x:\n\tprint(x)"` inserts one `control_if` with one child, and the document text contains those two lines at the right indent.

### 8. Context-menu essentials: comment out, add comment, copy, help · `S` · mimics: Scratch (Add Comment, Duplicate, Scratch 2.0's Help) + Droplet comment blocks
**Copies:** Scratch's right-click menu, mapped to GDScript.
**Value:** "Comment out" is the most-used debugging move in text mode, and today it has no block-mode equivalent. The preset notes are useful help but are only visible in a palette tooltip.
**Change:** extend `_open_context_popup_menu()` in `droplet_block_widget.gd`:
- **Comment out / Uncomment.** Prefix each serialized line with `# `, which gives comment blocks. Uncomment strips the prefix and reparses.
- **Add comment above.** Inserts a focused `comment_line` block.
- **Copy as GDScript.**
- **Help.** For preset blocks, show the note and the source preset file. Track `source_file_path` on the template. For engine calls and callbacks, open the class reference via `EditorInterface.get_script_editor().goto_help(...)` if available in 4.3, otherwise the online docs URL.
- Duplicate works once B2 is wired.

**Schedule:** after A.
**Accept:** comment out a 3-line `if` block and the text gains `# ` on exactly those lines. Uncomment restores the original text byte-for-byte.

---

## Tier 2: high value, more coupling

### 9. Undo/redo in block view (one history shared with text mode) · `M` · mimics: both
**Copies:** Scratch's Ctrl+Z on the workspace. Droplet has one document with one history.
**Value:** No undo exists in block view. A wrong drop or delete is unrecoverable without switching to text.
**Design:** use the **bound `CodeEdit`'s own undo stack** rather than a parallel `EditorUndoRedoManager` history, which would fight the script editor over the same text. Every block mutation becomes one complex text operation (feature 4). In block view, `ui_undo` / `ui_redo` call `_bound_code_edit.undo()` / `redo()`, then reparse, re-render and reselect by line (feature 6). Text-mode Ctrl+Z then also undoes block edits, which matches Droplet.
**Change:** `script_editor_bridge.gd` (shortcut routing, reparse after undo) and `block_canvas_panel.gd` (key capture when no socket has focus).
**Depends on:** 4. **Schedule:** after B.
**Accept (headless):** delete a block, Ctrl+Z, and the block is back with the same text and line. Three debounced socket edits are undone in at most three steps. Redo reapplies.

### 10. Boolean (hexagon) vs reporter (round) shapes, and drop hints · `M` · mimics: Scratch
**Copies:** Scratch draws booleans as hexagons, reporters as rounded blocks, and boolean inputs as hexagonal holes.
**Value:** Learners can see what fits where, e.g. `key () pressed?` belongs in `if`, `mouse x` does not. All value blocks currently share one shape.
**Change:**
- Add `enum ValueKind { ANY, BOOLEAN }` in `block_template.gd`, plus `TemplateIdentity.value_kind`, `BlockNodeContent.value_kind`, and `BetterDotBlocksSocketData.accepted_value_kind`.
- Inference: core logic templates (`==`, `!=`, `>`, `<`, `and`, `or`, `not`) are BOOLEAN. So are YAML keys ending in `?` and comments starting `reporter (bool)` (64 today). Core `if` / `elif` / `while` sockets accept BOOLEAN.
- **YAML:** a new `<>` display slot alongside `()` and `(v)` marks a boolean socket (`N2D wait until <>`, `N2D <> and <>`). `_find_next_display_slot()` learns the token, and existing keys are unaffected.
- `block_polygon_geometry.gd`: add a hexagon-end value polygon. Draw boolean sockets as hex outlines behind a transparent `LineEdit`.
- While dragging, compatible sockets glow and incompatible ones dim. Strictness is an open question.

**Schedule:** after A and C (geometry, styling).
**Accept:** the `logic_and` template has `value_kind == BOOLEAN`. The `if` socket has `accepted_value_kind == BOOLEAN`. `can_drop_payload_into_socket` reports compatibility per the chosen rule. Polygon tests cover the hex shape.

### 11. Make a Variable / Make a List / Make a Block, and a "This script" palette · `M` · mimics: Scratch
**Copies:** Scratch's buttons at the top of Variables and My Blocks, and per-variable reporter blocks in the palette.
**Value:** The variables and lists presets assume the identifiers already exist ("the loader must declare each variable" in the YAML header), and nothing declares them.
**Change:**
- New `ui/variable_creation_dialog.gd` (`ConfirmationDialog` parented to the editor base control). It asks for a name (identifier and uniqueness validated, snake_case hint), a type (inferred, `int`, `float`, `bool`, `String`, `Vector2`, `Array`), an initial value and an `@export` toggle. It inserts `var name: Type = value` after the last top-level declaration via a new `insert_declaration()` in the tree editor, then pops and selects it.
- "Make a List" inserts `var name: Array = []`. "Make a Block" inserts `func name(params) -> void:` plus `pass`.
- `block_palette_drawer.gd`: a button row above the Variables, Lists and Functions templates. A synthetic "This script" category is rebuilt on each parse from the document: one reporter per `var`/`const`, `name = ()`, `name += ()`, and one call block per user `func`.

**Schedule:** after A (tree editor) and C (drawer layout).
**Accept:** Make a Variable with `score`, `int`, `0` inserts `var score: int = 0` directly after the last existing top-level `var`. The "This script" category then lists a `score` reporter. A duplicate name is rejected.

### 12. Event hat blocks that create or merge callback functions · `M` · mimics: Scratch (hats) on top of Droplet (functions are C-blocks)
**Copies:** Scratch's rounded-top "when … " blocks that start scripts.
**Value:** 48 events entries are `null`, and only three map to functions. Dropping a second `_ready` hat today creates a duplicate function, which is a parse error.
**Change:**
- Hats are function-header blocks for engine callbacks: `_ready`, `_process`, `_physics_process`, `_input`, `_unhandled_input`, `_enter_tree`, `_exit_tree`, `_on_*`. Add `BlockNodeStructure.is_event_hat` (set in `_classify_function_header`). Render with a rounded cap instead of the top notch (`block_polygon_geometry.gd`). Hats drop only at top level.
- **Insert semantics:** if the function already exists, select it and scroll to it instead of duplicating. A hat with a guard line (key, mouse wheel) inserts only the guard `if` inside the existing function.
- **YAML (backward compatible):** a `|` snippet whose first line is a column-0 `func …:` header is a hat. The rest is its guard. `[PARAM,0]` resolves to the target function's first parameter name, so merging into `_unhandled_input(ev)` still works.
  ```yaml
  N2D when (v) key pressed: |
    func _unhandled_input(event: InputEvent) -> void:
        if [PARAM,0] is InputEventKey and [PARAM,0].pressed and not [PARAM,0].echo and [PARAM,0].keycode == ([MENU,keys,KEY_SPACE]):
  ```
  This makes *when key pressed*, *when mouse is scrolled*, *when stop sign clicked* (`_exit_tree`) and the *when ()* condition hat usable. Signal-connection hats (*when this sprite clicked*) stay `null`.

**Schedule:** YAML and classifier now. Geometry and insert after A.
**Accept:** inserting *when blue flag clicked* twice yields one `func _ready()`. The key hat on a script that has `_unhandled_input(ev)` inserts an `if ev is InputEventKey …` as its first child. The result compiles (extend `_verify_preset_blocks_compile` to hats).

### 13. Plugin settings in Editor Settings · `S` · enabler
**Value:** Several features need a user choice: drag mode, colour scheme, animation on/off (the animator already has `set_animations_enabled`), and label mode.
**Change:** register `better_dot_blocks/*` keys with `EditorSettings.add_property_info()` in `better_dot_blocks_plugin.gd`. Read them in the bridge, which already listens for `settings_changed`. Land this with the first feature that needs a setting.
**Accept:** toggling `better_dot_blocks/animate_transitions` off makes the next toggle complete synchronously.

### 14. Trailing and doc comments as first-class (Scratch block comments) · `S`–`M` · mimics: Scratch (comments attached to blocks) + Droplet (comments preserved)
**Value:** Any statement with a trailing `# note` currently drops to a raw line and loses its sockets (verified: `var speed = 3  # pixels per frame`). `##` doc comments render as raw code.
**Change:** the classifier splits a top-level trailing comment into `BlockNodeContent.trailing_comment`, using the existing quote-aware scanning. The serializer re-appends it with the original spacing. The widget shows it as a muted note tab at the block's right edge, editable on click. The context menu's "Add comment" (feature 8) offers "attach to block" as well as "line above". `##` lines become comment blocks with a doc-comment style.
**Accept:** `var speed = 3  # pixels per frame` classifies as `declare_variable` with a trailing comment and round-trips byte-for-byte.

### 15. Collapse and expand C-blocks (mirrors code folding) · `S`–`M` · mimics: both (Godot folding; Blockly-family collapse)
**Value:** Long `_physics_process` bodies dominate the canvas. Text mode can fold, but block mode can't.
**Change:** a view-only collapsed set keyed by header line number and text in `WorkspaceDocumentState`. A chevron on the C-block spine toggles it. A collapsed block shows its header plus a "▸ 12 lines" badge, and the gutter skips the hidden numbers. On toggle, read and apply `CodeEdit.is_line_folded()` / `fold_line()`, so folds carry across views.
**Schedule:** after A (widget) and B (bridge).
**Accept:** fold line 22 in text, Show Blocks, and that `func` is collapsed. Expand it, Show Text, and line 22 is unfolded. The serialized text is unchanged either way.

### 16. Drag modes: single block (Droplet) vs stack (Scratch), plus lasso selection · `M` · mimics: both
**Copies:** Scratch drags a block and everything under it. Droplet drags one block, and lasso-selects a run of blocks to move together.
**Change:**
- `WorkspaceDocumentState.selected_node_ids` holds a contiguous run within one parent.
- Tree editor: `relocate_node_run(first_node_id, count, target_container_id, index)`, plus delete, duplicate and comment-out for runs.
- The drag payload gains `node_ids`. Modifier rule: `Alt`/`Option`-drag takes the block and all following siblings (Scratch), or the inverse per setting (feature 13).
- Rubber-band selection on empty canvas.

**Schedule:** after A.
**Accept:** Alt-dragging the 2nd of 4 statements into an `if` moves statements 2–4 in order. A plain drag moves only one.

### 17. Error highlighting mapped to blocks · `M` · mimics: Droplet (refuses to freeze broken text and points at the line)
**Value:** A typo in a socket makes the script invalid, and block view gives no sign of it.
**Change:** after a debounced flush and on entering block view, check validity with `GDScript.new()`, `source_code`, `reload() != OK`. Get the error line from the script editor's own validation of the bound `CodeEdit` (marked line background after `text_editor/completion/idle_parse_delay`). Map it to the node via the serializer's `line_number`. Draw a red outline and gutter dot, with the message as the tooltip. If the line can't be found, show a "Script has errors" strip with a Show Text button.
**Schedule:** after B. The detection fragility is open question 6.
**Accept (headless):** setting a socket to `print((` marks the document invalid, and the node on that line is flagged. Fixing it clears the flag.

### 18. Unavailable preset blocks shown greyed, with their alternative · `S` · mimics: Scratch (palette discoverability)
**Value:** 194 `null` entries ("touching ()?", "loud?", the switch/case blocks) silently vanish. Their notes ("closest alternative: an Area2D overlap check") are exactly what a Scratch user searching for them needs.
**Change:** the YAML parser emits a disabled template for `null` entries (`TemplateStructure.is_unavailable`), with the comment as tooltip. The palette draws it desaturated and not draggable. Search (feature 5) includes it, ranked last.
**Accept:** the Sensing CB2D palette contains a disabled `() touching ()?` whose tooltip mentions Area2D. Dragging it does nothing.

---

## Tier 3: larger bets

### 19. Nested expression blocks inside sockets · `L` · mimics: Droplet + Scratch (reporters nest in inputs)
**Value:** This is the core of both references. Today sockets are flat text, and dropping a reporter flattens it into text (`drop_template_into_socket`), so it can't be dragged back out. The render shows `float(step_index) * move_speed_pixels_per_second` as one opaque socket.
**Change:**
- `BetterDotBlocksSocketData.nested_block: BetterDotBlocksNode = null`.
- The classifier recursively parses socket text into operator, logic, call and preset-reporter nodes (feature 1's matcher, at expression level). It keeps the original spacing and parentheses as literal segments so the round trip stays byte-exact, and leaves text as text whenever parsing is uncertain.
- The serializer formats nested nodes. The widget renders nested widgets in sockets with drag-out support.
- Stage it: operators and logic first, then calls, then preset reporters.

**Depends on:** 1, 10, A. **Accept:** `a + b * 2` parses to nested add/multiply nodes and round-trips exactly. Dragging the inner block out leaves `a + ` plus an empty socket.

### 20. Friendly-label canvas mode, with label-to-code melt (issue #7) · `L` · mimics: Scratch on canvas, Droplet in transition
**Copies:** issue #7: "The name 'N2D move () steps' will expand with the animation to the actual code."
**Change:** a label-mode setting (feature 13). In Friendly mode, preset-recognized nodes (feature 1) render `palette_label_segments` with the same sockets. Multi-line presets show one block spanning N gutter lines ("5–6"). The melt animation morphs label text into code (`mode_transition_animator.gd`). Code mode stays the default (Droplet).
**Depends on:** 1, B. **Accept:** in Friendly mode the node for `position += 10 * (…)` displays `move (10) steps` while serialization is unchanged.

### 21. Colour schemes and accessibility · `M` · mimics: Scratch (category colours, high-contrast mode)
**Change:**
- `BetterDotBlocksPaletteTheme` gets a `ColorScheme` enum. **Droplet** is today's pastels. **Scratch** uses the category hues only: Motion `#4C97FF`, Looks `#9966FF`, Sound `#CF63CF`, Events `#FFBF00`, Control `#FFAB19`, Sensing `#5CB1D6`, Operators `#59C059`, Variables `#FF8C1A`, Lists `#FF661A`, My Blocks `#FF6680`. Core categories map Output→Looks, Functions→My Blocks, Logic/Operators→Operators, Control flow→Control. **High contrast** uses light fills, black text and 2 px outlines.
- Text colour is chosen per fill for a WCAG contrast of at least 4.5:1.
- A "reduce motion" setting disables transitions.

**Schedule:** after C. **Accept:** every scheme/category pair meets 4.5:1 text contrast (headless check over `resolve_block_fill_color`).

### 22. Continuous palette flyout · `M` · mimics: Scratch
**Copies:** all visible categories in one scrolling column with headings. Clicking a category scrolls to it, and scrolling highlights the current category.
**Value:** The header grid scrolls at 165 px with 15+ categories (visible in the render). This is an optional layout via feature 13; Droplet's one-category view stays available.
**Schedule:** after C. **Accept:** selecting "Sensing" scrolls the drawer so the Sensing heading is at the top. Scrolling to Looks highlights Looks.

### 23. Remember block mode per script · `S` · mimics: Code.org (per-file view state)
**Change:** the bridge keeps `block_view_by_script_path`, so switching tabs restores each script's last view instead of a single global `is_block_view`. **Schedule:** after B.

---

## Non-goals

- **Scratch's stage, sprites, costumes, sound editor, or `.sb3` import/export.** Presets map Scratch *concepts* to Godot nodes and APIs only.
- **Scratch or PenguinMod art, icons, sounds or fonts.** Category hues are referenced for colour parity, and block shapes stay procedural (`block_polygon_geometry.gd`).
- **Free-floating scripts at arbitrary x/y, and Scratch's "Clean up blocks".** In the Droplet model, line order *is* block order. Formatting is Godot's job.
- **A second source of truth.** No block-layout sidecar files: the `.gd` text is the only saved artifact. Friendly identities are recomputed (feature 1).
- **Full GDScript coverage in the classifier** (`match`, lambdas, inner classes, signals). That is separate work, and raw blocks remain the lossless fallback.
- **A verbatim port of Droplet's CoffeeScript (#8).** We copy behaviour, not code.

## Open questions for the maintainer

1. **Default drag mode:** Droplet single-block or Scratch stack (feature 16)?
2. **Boolean strictness (feature 10):** refuse round reporters in hexagon sockets like Scratch, or allow them with a warning tint like Droplet's permissive text?
3. **Menu syntax (feature 2):** is `[MENU,id,default]` plus a `Menus:` section acceptable for community presets, and should menu ids be global across files (later file wins) or per file?
4. **Hat merging (feature 12):** is editing an existing `_unhandled_input` body acceptable, or should a hat always create a new handler and refuse when one exists?
5. **Default canvas label mode once feature 20 exists:** GDScript (Droplet, current README) or friendly labels (Scratch, issue #7)?
6. **Error detection (feature 17)** relies on reading the script editor's own `CodeEdit` validation marks, because 4.3 exposes no error API. Is that fragility acceptable?
7. **Node prefix (feature 3):** is "CB2D" needed anywhere, e.g. under the "All Presets" filter where four Motion categories coexist, or is the category title enough?
8. **Unavailable blocks (feature 18):** show greyed by default, or behind a setting?
