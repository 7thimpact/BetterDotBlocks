# BetterDotBlocks User Guide

BetterDotBlocks puts a Droplet-style block editor inside Godot 4's **Script** tab. Each script can be shown as blocks or as text. Both views edit the same `.gd` file, and switching between them never rewrites code you didn't touch.

- [1. Installing](#1-installing)
- [2. Blocks and text](#2-blocks-and-text)
- [3. The palette](#3-the-palette)
- [4. Editing blocks](#4-editing-blocks)
- [5. Keyboard reference](#5-keyboard-reference)
- [6. How blocks are placed](#6-how-blocks-are-placed)
- [7. Which GDScript becomes blocks](#7-which-gdscript-becomes-blocks)
- [8. Live errors and warnings](#8-live-errors-and-warnings)
- [9. Scratch-style preset blocks](#9-scratch-style-preset-blocks)
- [10. Writing your own presets](#10-writing-your-own-presets)
- [11. Known limitations](#11-known-limitations)
- [12. Troubleshooting](#12-troubleshooting)

---

## 1. Installing

1. Copy the `addons/better_dot_blocks/` folder into your project's `addons/` folder.
2. Open **Project → Project Settings → Plugins** and enable **BetterDotBlocks**.
3. Open any `.gd` script in the **Script** tab. Use the **Show Blocks** / **Show Text** button to switch views.

Requirements:

- Godot **4.3 or newer**.
- The addon is plain GDScript, so there is nothing to compile.
- Keep the addon folder in the project if you use the Scratch-style presets. Some preset blocks call small helper classes that ship with it (see [§9](#9-scratch-style-preset-blocks)).

---

## 2. Blocks and text

### Switching views

| Action | What happens |
| --- | --- |
| **Show Blocks** | Text lines "freeze" into blocks and the palette slides open. The block the caret was in is selected and scrolled into view. |
| **Show Text** | Block shells "melt" away into Godot's normal `CodeEdit`. The caret goes to the first character of the selected block's line. |

### What is saved

The block view keeps a model of the script, and writing that model back reproduces the original text **byte for byte**. All of the following survive a round trip:

- indentation (tabs, or any number of spaces);
- blank lines and trailing spaces;
- comments at any column, including column 0 inside a function;
- `;` terminators and triple-quoted strings.

Only the lines you edit change.

### Undo

Every block edit is a single step in the script's own undo history. `Ctrl+Z` therefore undoes block edits in either view, and text edits are undone the normal way.

---

## 3. The palette

The palette lists blocks by category, for example **Variables**, **Control flow**, **Classes & signals**, **Operators** and **Sensing**, plus the Scratch-style preset packs.

- **Filter dropdown.** Preset categories are filtered by the script's `extends` type (`Node2D`, `CharacterBody2D`, `Node3D`, `CharacterBody3D`). You can also choose a type by hand.
- **Search** (`Ctrl+F`, `Cmd+F` on macOS).
  - Matches block labels, category names, the generated GDScript (for example `is_key_pressed`) and preset notes.
  - Results are grouped under their categories.
  - `Enter` inserts the best match and `Esc` clears the search.
- **Recent searches.** Your last 5 searches that you used a result from appear as chips under the search field.
- **Pinned.** Right-click a palette block and choose **Pin to Pinned** to keep it in the **Pinned** category at the top. Right-click it again to **Unpin**.
- **Where these are stored.** Recent searches and pins are saved per project in `.godot/editor/better_dot_blocks_palette.cfg`, which is outside version control.

The palette follows the editor's dark or light theme, `editor_scale` and `code_font_size`.

---

## 4. Editing blocks

### Adding blocks

- **Drag** a block from the palette onto the canvas. Highlighted drop slots show where it will land:
  - between blocks;
  - inside the body of a C-block (`func`, `if`, `elif`, `else`, `for`, `while`, `match`, …);
  - at the top level.
- **Value blocks** (reporters such as operators, logic, sensing and motion values) can be dropped into the white input **sockets** of other blocks.
- **Search + Enter** inserts the best search match after the selected block.

### Typing into sockets

Click any socket to type GDScript into it directly.

- Sockets of multi-line statements (wrapped calls, multi-line arrays or dictionaries, `\` continuations) open a multi-line code area with line numbers.
- Dropdown sockets (preset inputs with options) show option labels. **Type a value…** lets you enter custom code.

### Moving blocks

- **Stacks.** Dragging a block brings every block below it in the same body, like a Scratch stack.
  - At the top level, a stack stops before the next function, so dragging one line never drags the rest of the file.
  - Hold `Ctrl` (`Cmd`) when you start the drag to move only that block.
- **Keyboard.** `Alt+Up` / `Alt+Down` swap the selected block with its neighbour, as one undo step.

### Selecting several blocks

- `Shift`-click, `Ctrl`-click or `Cmd`-click blocks to add them to the selection.
- Drag a box over empty canvas space to select everything inside it.
- Dragging any selected block moves the whole selection.
- Click empty space to clear the selection.

### Deleting blocks

- Press `Delete` or `Backspace` with blocks selected.
- Drag blocks back over the palette.
- Right-click a block and choose **Delete**.

### Clipboard

| Shortcut | Action |
| --- | --- |
| `Ctrl+C` | Copy the selected blocks |
| `Ctrl+X` | Cut |
| `Ctrl+V` | Paste after the selected block (replacing a lone `pass`), or at the end of the script when nothing is selected |
| `Ctrl+D` | Duplicate |
| Right-click → **Copy as GDScript** / **Paste Below** | Menu versions of copy and paste |

Blocks travel through the **system clipboard as GDScript text**. That means you can:

- copy blocks into the text view, another script, or a chat message;
- paste GDScript copied from anywhere back in as blocks.

Pasted code is re-indented to the script's own style. Space-indented code pasted into a tab script is converted, and the other way round.

### Variable types

Right-click a `var` or `const` block and open **Variable Type** to switch between three forms:

- untyped: `var x = 0`
- inferred: `var x := 0`
- explicit type: `var x: int = 0`

The menu suggests the type of the current value first, for example `int` for `0` or `String` for `"hi"`.

---

## 5. Keyboard reference

The block shortcuts below work only while the **block canvas** has focus. Keys typed into a socket, the search field or another palette control are left alone.

| Key | Action |
| --- | --- |
| `Up` / `Down` | Select the previous / next block in reading order (blank lines are skipped) |
| `Alt+Up` / `Alt+Down` | Swap the block with its neighbour in the same body. An `if` moves with its `elif` / `else` branches. |
| `Enter` / `F2` | Put the caret in the selected block's first socket |
| `Escape` | Clear the selection |
| `Delete` / `Backspace` | Delete the selected blocks |
| `Ctrl+C` / `Ctrl+X` / `Ctrl+V` / `Ctrl+D` | Copy / cut / paste / duplicate |
| `Ctrl+Z` | Undo |
| `Ctrl+Shift+Z` / `Ctrl+Y` | Redo |
| `Ctrl+F` | Focus the palette search |
| `Ctrl` + mouse wheel, `Ctrl` + `+` / `-` / `0` | Zoom in / out / reset (the `− 100% +` controls do the same) |

On macOS, use `Cmd` in place of `Ctrl`.

---

## 6. How blocks are placed

Edits that would leave a script Godot cannot parse are refused or adjusted automatically.

### `if` chains stay together

An `if` travels with its `elif` and `else` branches when it is deleted, dragged on its own, copied or cut. Blocks dropped or pasted between branches land after the whole chain.

### Class-level blocks go to the class level

If you drop one of these blocks inside a function body, it lands at the top level just below that function:

- functions, signals, enums and inner classes;
- `@export` variables;
- event hats such as **when green flag clicked**.

Dropping an event hat for a function the script already has adds the hat's blocks to that function rather than writing a duplicate. For example, a second **when flag clicked** joins the existing `_ready`.

### Script headers go to the top

`@tool`, `@icon`, `@static_unload`, `extends` and `class_name` blocks always go to the header area at the top of the script, with `@tool` first.

Dropping a header the script already has **replaces** it, so dropping **extends Node2D** changes the base class. On a one-line `class_name Player extends Base`, only the `extends` part changes and the class name stays.

### Refused moves

These moves are refused:

- an `elif` or `else` with no `if` before it;
- `set:` / `get:` accessors outside a property;
- `match` branches outside a `match`;
- plain statements among accessors or match branches;
- functions, signals or classes inside a function.

### Automatic repairs

- A body left with only comments gets `pass`.
- A property whose accessors are all gone drops its trailing `:`.
- An empty `match` gets a `_:` catch-all.
- The script's final newline is kept when blocks land at the end.

---

## 7. Which GDScript becomes blocks

On all 462 scripts of Godot's official demo projects, every line except 6 becomes a real block. Each of those 6 lines holds two `;`-separated statements.

| Area | Forms |
| --- | --- |
| Script structure | `extends`, `class_name`, `class_name X extends Y`, `@tool`, `@icon`, `signal`, named and anonymous `enum` (also one-line `enum State {IDLE, RUN}`), inner `class Name` / `class Name extends Base` |
| Functions | `func`, typed `func … -> Type`, `static func`, one-line `func f(): return 1`, functions annotated on the same line (`@rpc("any_peer") func sync():`) |
| Variables | `var`, `const`, `:=`, typed `var x: T = v`, `@export` / `@onready` / `@export_range(…)` and any other annotation, properties with `set(value):` / `get:` bodies, inline `get = get_speed` |
| Control flow | `if` / `elif` / `else`, `for`, `while`, `match` with pattern branches, `break`, `continue`, `return`, `pass`, `breakpoint`, `await`, and one-line forms of `if` / `elif` / `else` / `while` / `for` |
| Assignment | `=` and every compound operator (`+=` `-=` `*=` `/=` `**=` `%=` `<<=` `>>=` `|=` `&=` `^=`), with any spacing |
| Lambdas | Inline lambdas in expressions, plus lambdas with a body (`var on_done = func():` holding statements) |
| Comments | `#` comments, `##` doc comments, `#region` / `#endregion`, and trailing comments after code (shown in grey beside the block) |
| Multi-line | Wrapped call arguments, multi-line arrays and dictionaries, `\` continuations, and comments between those lines |
| Literals | `&"name"`, `^"path"`, `r"raw"`, `0x…`, `0b…`, `1_000`, `1e5`, typed `Array[T]` / `Dictionary[K, V]` |
| Names | Non-ASCII identifiers (`var größe`, `func 移動()`) work like ASCII ones |

A line that matches none of these still becomes a generic **code** block, so the file still saves exactly as written.

---

## 8. Live errors and warnings

The block view's line gutter shows:

- a **red dot** on each line Godot reports an error for;
- a **yellow dot** on lines with warnings.

Dots update within about a second of an edit. Hover a dot to read Godot's messages for that line; warnings include their code, such as `UNUSED_VARIABLE`.

---

## 9. Scratch-style preset blocks

Nine preset packs ship in `config/presets/`: motion, looks, sound, events, control, sensing, operators, variables and lists. They cover `Node2D`, `CharacterBody2D`, `Node3D` and `CharacterBody3D`.

- **Labels and inputs.** Friendly labels such as `move () steps` show each input's default in its socket.
- **They come back when you reopen.** A line written by a preset block, such as `position.x = 10` from **set x to ()**, parses back into that preset block with its inputs filled in.
  - When several presets match, blocks for the script's own node type win ties.
  - Ordinary code such as `print(…)` keeps its normal block.
- **Broadcasts.**
  - `broadcast ()`, `broadcast () with ()` and their **and wait** versions reach every node in the running game that has a **when I receive ()** block for that message. No groups or setup are needed.
  - A value sent with **with ()** arrives in the receiving node as `content` (the **received content** block).
- **Loops.**
  - `forever` and `while ()` start with `await get_tree().process_frame`, so an endless loop cannot freeze the game. Start them from a `_ready`-style hat (**when flag clicked**), not from `_process`.
  - `repeat ()` always ends, so it stays synchronous.

### Runtime helpers

Some preset blocks call static helper classes that ship with the addon:

| Class | Used for |
| --- | --- |
| `BetterDotBlocksOperatorLibrary` | Degree trig, `log10`, `log2`, `gcd`, `lcm`, letter ranges, expression evaluation |
| `BetterDotBlocksListLibrary` | `reversed_copy` |
| `BetterDotBlocksSpeechLibrary` | `speak_text`, `stop_speaking` (speaks when `audio/general/text_to_speech` is enabled) |
| `BetterDotBlocksMotionLibrary` | `get_mouse_position_3d` |
| `BetterDotBlocksControlLibrary` | `wait_seconds_or_until` |
| `BetterDotBlocksBroadcasts` | `broadcast`, `broadcast_and_wait` |

---

## 10. Writing your own presets

1. Create a `.yaml` or `.yml` file anywhere under `addons/better_dot_blocks/config/`.
2. Start it with the header `BDBC: 2`. Legacy `BDBC: True` files also load.

```yaml
BDBC: 2
category: My Blocks
node_types: [Node2D, CharacterBody2D]     # or `any`

blocks:
  jump with power (power):
    inputs: {power: 400}
    code: velocity.y = -{power}
    Node2D: ~                              # not available for plain Node2D
    note: "Tooltip text"
  on floor?:
    shape: value
    code: is_on_floor()
  face (direction):
    code: scale.x = {direction}
    options:
      direction:
        left: -1
        right: 1
```

### Rules

- **Inputs.** `(name)` in a label creates a socket. `{name}` in the code is where its value goes. Defaults must be valid GDScript, because the headless suite compiles every preset block with its defaults.
- **Shapes.** `shape:` is `value`, `statement`, `c-block` or `hat`. A code line ending in `:` makes a C-block automatically.
- **Node-type code.** A key named after a node type (`CharacterBody2D:`) overrides `code` for that type, and `~` hides the block for it.
  - `CharacterBody2D` falls back to `Node2D` and then to `code`.
  - `CharacterBody3D` falls back to `Node3D` and then to `code`.
  - A node-type key can also be a map with its own `code`, `inputs`, `options` and `note`.
- **Options.** An input listed under `options:` becomes a dropdown that maps option labels to code. It starts on its first option.
- **Load order and merging.**
  - Files load recursively, subfolders first, so a top-level `config.yaml` loads last.
  - Categories with the same title merge.
  - A block key defined again in a later file replaces the earlier block.

---

## 11. Known limitations

- **`;` lines.** A line holding two `;`-separated statements stays a single generic code block.
- **Default annotation block.** The default annotation palette block is `@tool`, so it always goes to the script top. Edit its socket after dropping it to get a different annotation.
- **`extends` in inner classes.** An `extends` block dropped on its own inside an inner class is treated as a script header and goes to the top of the script.
- **CRLF and BOM files.** Files with Windows line endings or a byte-order mark are not part of the tested round-trip set.
- **Moves can still break code.** Moves keep the script *parseable*, but a move can still produce semantic errors, for example using a variable before it is declared. Check the error dots after large rearrangements.

---

## 12. Troubleshooting

| Symptom | Fix |
| --- | --- |
| No **Show Blocks** button | Check that the plugin is enabled under Project Settings → Plugins, and that a `.gd` script is open. |
| Preset category missing | Check the palette filter dropdown and the script's `extends` type. The Events category shows for every script type. |
| A custom YAML file doesn't load | Check that it starts with `BDBC: 2` and lives under `addons/better_dot_blocks/config/`. Look in the Output panel for parse messages. |
| Keyboard shortcuts do nothing | Click an empty spot on the block canvas so it has focus. Shortcuts don't fire while a socket or palette control is focused. |
| Generated code calls `BetterDotBlocks…Library` and fails in an export | The runtime helpers live in the addon folder, so keep `addons/better_dot_blocks/` in the exported project. |
