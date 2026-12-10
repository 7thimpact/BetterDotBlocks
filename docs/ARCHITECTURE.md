# BetterDotBlocks Architecture

This page is for contributors. It explains how text becomes blocks and back again, where each piece lives, and how changes are tested.

## Design goals

1. **Byte-for-byte round trips.**
   - Parsing a script and serializing it again must give back the exact same text.
   - Every feature is measured against that.
2. **Edits keep the script parseable.**
   - Tree edits go through placement rules.
   - Those rules refuse or repair any result Godot could not parse.
3. **Pure GDScript.**
   - There is no GDExtension and there are no native dependencies.
   - Everything in the editor is `@tool`.
4. **The text is the source of truth.**
   - The block tree is rebuilt from the script text.
   - Edits are written back through `CodeEdit`, so Godot's own undo history, save, and error checking keep working.

## Folder map (`addons/better_dot_blocks/`)

| Folder | Responsibility |
| --- | --- |
| `better_dot_blocks_plugin.gd` | `EditorPlugin` entry point. Creates the script editor bridge. |
| `integration/` | Glue to Godot's script editor: `script_editor_bridge.gd` (the Show Blocks / Show Text toggle, reading and writing `CodeEdit`, caret and selection hand-off), `code_edit_line_patcher.gd` (minimal line patches so undo stays granular), `script_error_monitor.gd` and `script_error_reader.gd` (live error and warning dots), `editor_theme_detector.gd` (dark or light theme, scale, font size). |
| `language/` | Text ↔ tree. `gdscript_parser.gd` (lines → `BlockNode` tree), the structure, statement and declaration classifiers (which template a line is), `gdscript_socket_expander.gd` (nested value blocks inside sockets), `gdscript_expression_parser.gd`, `gdscript_serializer.gd` (tree → text) and the language adapter interfaces. |
| `state/` | The editable model and the rules for editing it: `block_node.gd`, `block_template.gd`, `block_socket_data.gd`, `block_tree_editor.gd` (insert, move, delete, replace), `block_placement_rules.gd`, `branch_chain.gd` (`if` / `elif` / `else` groups), `block_group_mover.gd` (stacks and multi-select), `block_clipboard_transfer.gd`, `block_keyboard_navigator.gd`, `block_line_locator.gd` (node ↔ line number), `palette_category.gd`, `palette_memory_store.gd` (recent searches and pins). |
| `catalog/` | Where blocks come from: `gdscript_palette_catalog.gd` (built-in GDScript templates), `bdbc_yaml_parser.gd`, `bdbc_yaml_document_reader.gd` and `bdbc_yaml_v2_loader.gd` (YAML presets), `preset_statement_matcher.gd` (recognizes preset-written lines on reload), `droplet_palette_theme.gd` (category colours). |
| `ui/` | Controls: `block_workspace_view.gd` (top-level view and shortcuts), `block_canvas_panel.gd` (scrolling and zooming canvas), `droplet_block_widget.gd` (draws one block and its children), `block_polygon_geometry.gd` (notches, tabs and bevels), `socket_code_area.gd`, `socket_option_picker.gd`, palette drawer, header and search bar, box selection overlay, drop slot resolver, error display, and the melt / freeze transition animator and layout. |
| `runtime/` | Static helper classes called by preset-generated code at game runtime (operators, lists, speech, motion, control, broadcasts). |
| `config/` | `config.yaml`, `presets/*.yaml` (the 9 Scratch-style packs), and `reference/conversion_table_all.csv`. |

## The pipeline

```
script text
   │  GdscriptParser
   ▼
lines ─► split_trailing_comment ─► match branch? ─► preset match? ─► multi-line join
   │                                                                    │
   │      structure classifier (regex rules, BODY_REQUIRED / FORBIDDEN) ◄┘
   │      statement / declaration classifiers
   │      socket expander (nested value blocks)
   ▼
BlockNode tree  ◄──── BlockTreeEditor (placement rules, branch chains, stacks)
   │  GdscriptSerializer
   ▼
script text (identical to the input when nothing was edited)
```

### Parsing

1. **Splitting.** The text is split into lines. Each node records its indentation, blank-line spacing and `line_number` (counted from 1), so the serializer can reproduce them exactly.
2. **Trailing comments.**
   - `split_trailing_comment` separates code from a trailing `# comment`.
   - It is quote-aware.
   - For multi-line statements it only looks at the last physical line.
3. **Multi-line statements.**
   - Bracket-continued and `\`-continued lines are joined into one logical statement.
   - Line breaks and inner comments are replaced by private-use stand-in characters (U+E000 to U+E8FF) so the classifiers see a single line.
   - The stand-ins are restored when the statement is written back.
4. **Classification.**
   - The structure classifier tries ordered regex rules.
   - Each rule names a template id and whether a body is required or forbidden.
   - **Order matters:** lambda and annotated `func` rules come before property and `match` rules.
   - Lines no rule claims fall through to the statement classifier (assignments, compound assignments, calls, `return`, …), then to a generic code block.
5. **Presets.** `preset_statement_matcher.gd` checks whether a line matches a YAML block's generated code. If it does, it rebuilds that block with its inputs filled in. Blocks for the script's node type win ties.

### Serializing

`gdscript_serializer.gd` walks the tree and writes:

- the original indentation;
- each block's template filled with its socket values;
- trailing comments and blank lines.

When the source is clean, an untouched node writes back exactly the text it was parsed from.

### Editing

Every user action becomes a call on `BlockTreeEditor`:

1. `BlockPlacementRules` decides whether the target is legal and where class-level blocks and script headers really belong.
2. `BranchChain` keeps `if` / `elif` / `else` together.
3. `BlockGroupMover` handles stacks and multi-selection.
4. The serialized result is written into the `CodeEdit` as a minimal line patch (`code_edit_line_patcher.gd`), so each edit is a single undo step.

### View switching

- **Show Blocks.** `script_editor_bridge.gd` reads the caret line before building the tree. It then uses `BlockLineLocator.find_node_id_at_line` to select and reveal the block on that line.
- **Show Text.** After writing back, the bridge serializes once more to learn each node's line. It then puts the caret on the first non-blank character of the selected block's line.

## Coding rules

`PLAN.md` holds the full list. In short:

- No abbreviations.
- Explicit static types.
- Booleans start with `is_`, `has_` or `can_`.
- At most 2 levels of nesting; use guard clauses.
- Functions of roughly 20 lines.
- Named constants, not magic numbers.
- `@tool` on editor scripts.
- Comments explain *why*, not what.
- No `Utils` or `Helpers` classes.
- Dictionaries are named `<things>_by_<key>`.

## Testing

```bash
godot4 --headless --import                              # register class_name scripts
godot4 --headless -s res://tests/run_headless_tests.gd  # full suite
godot4 --headless --editor --quit-after 200             # editor load check (look for SCRIPT ERROR)
```

- **Runner.** `tests/run_headless_tests.gd` runs every `*_checks.gd` file:
  - source fidelity;
  - script structure;
  - placement;
  - drag and drop;
  - clipboard;
  - multi-select;
  - keyboard navigation;
  - trailing comments;
  - variable typing;
  - dropdown options;
  - preset recognition;
  - YAML v2 and broadcasts;
  - error display and issue dots;
  - palette search and pins;
  - sizing and theme;
  - transitions;
  - game runtime.
- **What a passing run means.** The suite currently passes all 608 checks. It also compiles every preset block with its default inputs.
- **Running the editor locally.** Opening the editor can rewrite `project.godot`. Restore it before committing.
- **Fixtures.** Test fixtures live in `tests/fixtures/`.
- **Adding a new form of GDScript.** Add a round-trip case to the source-fidelity checks first. Then add the classifier rule and the template.

## Adding a block template

1. **Template.** Add a constant id and its template in `catalog/gdscript_palette_catalog.gd`. A template is a list of text parts around sockets, plus a body flag.
2. **Recognition.** Add a structure-classifier rule, or statement-classifier logic, that recognizes the written form. Place it before any broader rule that would otherwise claim the line.
3. **Nested values.** If any socket can hold nested value blocks, map the template id to those socket indexes in `gdscript_socket_expander.gd`.
4. **Tests.** Add round-trip and template-id checks, then run the full suite.
