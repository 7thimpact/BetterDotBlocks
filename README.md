# BetterDotBlocks

**BetterDotBlocks** is a pure-GDScript **Godot 4.3+** `EditorPlugin` (`addons/better_dot_blocks/`) modeled on Code.org's [Droplet](https://github.com/droplet-editor/droplet). It embeds a **Show Blocks / Show Text** mode toggle directly inside Godot's built-in **Script** tab so learners and developers can build real `.gd` scripts visually with draggable Droplet blocks, custom community `.yaml` block presets, and smooth **Melt / Freeze** block-to-text transitions.

## Documentation

- [User Guide](docs/USER_GUIDE.md): installing, views, palette, editing, shortcuts, placement rules, supported GDScript, presets, limitations, troubleshooting.
- [Architecture](docs/ARCHITECTURE.md): folder map, parse → classify → serialize pipeline, editing model, testing, adding templates.
- [QoL features](docs/QOL_FEATURES.md)

## Features

- **Authentic Droplet Block System (`Script` Tab Integration):**
  - Compact, text-height procedural beveled blocks (statement blocks with top puzzle notch & bottom tab, beveled reporter/value blocks, C-shaped compound indent blocks, and sleek gray comment blocks).
  - **Animated Melt & Freeze Transitions:** Smoothly melts colored block shells away as code translates into Godot's native `CodeEdit` on **Show Text**, and freezes text lines back into blocks as the palette slides open on **Show Blocks**.
  - **Keeps your place:** **Show Text** puts the caret on the selected block's line, and **Show Blocks** selects the block the caret was in and scrolls to it.
- **Full Drag-and-Drop Editing:**
  - Drag blocks from the palette **or** pick up and drag existing blocks anywhere on the canvas to reorder, nest inside `func` / `if` / `elif` / `else` / `for` / `while` C-blocks, or un-nest back to top-level with live Droplet drop-slot highlights.
  - Drop reporter/value blocks (`Operators`, `Logic`, `Sensing`, `Motion` reporters) directly into white input sockets, or click any socket to type GDScript inline.
  - Class-level palette blocks (functions, signals, enums, classes, `@export` vars, event hats such as **when green flag clicked**) dropped inside a function body land at the top level just below that function. An event hat for a function the script already has (a second **when flag clicked** when `_ready` exists) adds its blocks to that function instead of writing a duplicate.
  - Script headers (`@tool`, `extends`, `class_name`) go to the top of the script wherever they are dropped, `@tool` first. Dropping one the script already has replaces it, so dropping **extends Node2D** changes the base class (also on a one-line `class_name Player extends Base`, which keeps its name).
  - Drag any canvas block back over the left palette area to remove it (or select a block and press `Delete` / `Backspace`, or right-click to `Duplicate` / `Delete`).
  - **Stacks and multi-select:** dragging a block brings every block below it in the same body, like a Scratch stack (at the script's top level a stack stops before the next function, so one line never drags the rest of the file). Hold `Ctrl` (`Cmd` on macOS) when you start the drag to move just that block. `Shift`/`Ctrl`/`Cmd`-click blocks, or drag a box over empty canvas space, to select several blocks; dragging any of them moves them together, and `Delete`, `Backspace` or dropping them on the palette removes them all. Click empty space to clear the selection.
  - `Ctrl+C` / `Ctrl+X` / `Ctrl+V` copy, cut and paste the selected blocks, and `Ctrl+D` duplicates them (`Cmd` on macOS); the right-click menu also has **Copy as GDScript** and **Paste Below**. Blocks travel through the system clipboard as GDScript text, so you can copy blocks into the text view, another script or a chat, and paste code copied from anywhere back in as blocks. Pasted blocks land right after the selected block (replacing a lone `pass`), or at the end of the script when nothing is selected. Pasted code is re-indented to the script's own style (tabs or spaces).
  - **Keyboard navigation:** with a block selected, `Up` / `Down` select the previous / next block in reading order (blank lines are skipped), `Alt+Up` / `Alt+Down` swap the block (an `if` with its `elif` / `else` branches) with its neighbour in the same body as one undo step, `Enter` or `F2` puts the caret in its first socket, and `Escape` clears the selection. Keys typed inside a socket are left alone.
  - `Ctrl+Z` undoes and `Ctrl+Shift+Z` / `Ctrl+Y` redoes block edits (`Cmd` on macOS). Every block edit is one step in the script's own undo history, so undo works the same in block and text view.
- **Whole Scripts as Blocks:**
  - The **Classes & signals** category covers script structure: `signal`, named and anonymous `enum` (one-line `enum State {IDLE, RUN}` too), `class Name` / `class Name extends Base` inner classes, `static func`, typed `func` with a return type, properties with `set(value):` / `get:` accessors (annotated ones too, such as `@export var x: int = 0:` with `set`/`get` bodies, and inline `var speed := 1.0: get = get_speed`), annotations (`@export`, `@onready`, `@tool`, `@export_range(...)` and any other), `##` doc comments, and comments without a space (`#region`, `#endregion`). Non-ASCII names (`var größe`, `func 移動()`) work like ASCII ones.
  - **Control flow** adds `match` with its pattern branches, `breakpoint`, and one-line forms: `if condition: statement`, `elif`, `else`, `while`, `for`, and one-line `func` / `static func`.
  - Every compound assignment (`+=` `-=` `*=` `/=` `**=` `%=` `<<=` `>>=` `|=` `&=` `^=`, with any spacing) is a block. So are lambdas with a body (`var on_done = func():` holding its statements) and functions annotated on the same line (`@rpc("any_peer") func sync():`, `@abstract func area() -> float`).
  - Variables come as `var () = ()`, `var () := ()` and `var (): (Type) = ()` blocks. Right-click any `var` / `const` block and pick **Variable Type** to switch it between untyped (`=`), inferred (`:=`) or an explicit type: the menu suggests the type of the current value first (for example `int` for `0` or `String` for `"hi"`), then common types.
  - **Byte-for-byte saves:** real game scripts (players, enemies, state machines) open as blocks and save back exactly as written. Unusual body indentation, comments at any column (including column-0 comments inside a function), mixed whitespace, triple-quoted strings, `;` terminators and trailing spaces all survive.
  - **Trailing comments:** a comment after code on the same line (`pass # Replace with function body.`) stays with its block: the code is a normal block, the comment shows in grey beside it, and both are written back unchanged.
  - **Multi-line statements are real blocks:** wrapped call arguments, multi-line dictionaries and arrays, and `\` continuations become normal blocks. Their sockets edit in a multi-line code area with per-line numbers. Comments between the lines (even ones with quotes in them) stay in the socket, and a comment after the closing line is the block's trailing comment.
  - **Tabs or spaces:** space-indented scripts are fully supported. New and pasted blocks follow the script's own indentation step (tabs, or N spaces), and cut/paste keeps it even after the last block showing it has moved. Space-indented code pasted into a tab script is converted, and vice versa.
  - **Edits keep the script parseable:**
    - An `if` travels with its `elif` / `else` when it is deleted, dragged on its own, copied or cut; blocks dropped or pasted between branches land after the chain.
    - Moves Godot couldn't parse are refused: an `elif` / `else` with no `if`, `set` / `get` outside a property, match branches outside a `match`, plain statements among accessors or branches, and functions, signals or classes inside a function.
    - A body left with only comments gets `pass`, a property whose accessors are all gone drops its colon, an empty `match` gets a `_:` catch-all, and the script's closing newline is kept when blocks land at the end.
  - **Tested on Godot's demo projects:** all 462 scripts of Godot's official demo projects, in tab and space-indented variants, round-trip exactly, and all but 6 of their 29,641 lines become real blocks (the 6 hold two `;`-separated statements each).
  - Large scripts stay responsive: a 1,000-line script opens in under a second, and an edit redraws in a few dozen milliseconds.
- **Live Errors & Warnings:**
  - The block view's line gutter shows a **red dot** on every line Godot reports an error for and a **yellow dot** on lines with warnings, updating within about a second of each edit. Hover a dot to read Godot's messages for that line (warnings include their code, such as `UNUSED_VARIABLE`).
- **Block Search & Pinned Blocks:**
  - Type in the palette's **Search blocks** field (`Ctrl+F`, `Cmd+F` on macOS) to search every category the current filter shows, by block label, category name, generated GDScript (for example `is_key_pressed`), or preset note. Results are grouped under category headings; press `Enter` to insert the best match, `Esc` to clear.
  - Your **5 most recent searches** appear as one-click chips under the field. A search counts once you use one of its results.
  - Right-click any palette block and choose **Pin to Pinned** to keep it in the **Pinned** category at the top of the palette; right-click again to **Unpin**.
  - Recent searches and pins are saved per project in `.godot/editor/better_dot_blocks_palette.cfg`, so they survive editor restarts and stay out of version control.
- **Dark Mode, Window-Adjusted Viewport & Zoom:**
  - Automatically matches Godot 4's active **Dark Mode** or **Light Mode** theme, HiDPI `editor_scale`, and `code_font_size`.
  - Responsive split layout gives maximum viewport space to the block canvas, with interactive zoom controls (`− 100% +`, `Ctrl + Mouse Wheel`, `Ctrl + +` / `-` / `0`).
- **Custom YAML Block Presets (`BDBC: 2`, or legacy `BDBC: True`) & Built-In GDScript Preset Packs:**
  - Drop any number of `.yaml` / `.yml` preset files with a `BDBC: 2` header into `addons/better_dot_blocks/config/` (or `config/presets/`).
  - Files load recursively from `config/`, subfolders first, so top-level files such as `config.yaml` load last. Categories with the same title in several files merge, and a block key redefined in a later file replaces the earlier block.
  - Ships with **9 PenguinMod/Scratch-to-GDScript 4.x preset packs** (`motion`, `looks`, `sound`, `events`, `control`, `sensing`, `operators`, `variables`, `lists` across `Node2D`, `CharacterBody2D`, `Node3D`, and `CharacterBody3D`), automatically filtered by the script's `extends` type or selectable via the palette filter dropdown.
  - Friendly palette labels (such as `move () steps`) show each input's default in its socket and expand into real GDScript blocks on the canvas.
  - **Broadcasts** are global and can carry content: `broadcast ()` / `broadcast () with ()` (and their `and wait` versions) reach every node in the running game that has a **when I receive ()** block for that message, with no groups or setup. The sent value arrives as `content` (the **received content** block). The Events category shows for every script type.
  - **Preset blocks come back when you reopen a script.** A line written by a YAML block (for example `position.x = 10` from **set x to ()**, or a `func _on_broadcast_...` receiver) parses back into that block, with its inputs filled in, instead of a generic code block. Blocks for the script's own node type win ties, and ordinary code such as `print(...)` or `func _ready()` keeps its normal blocks.

## Custom YAML Config Format (`BDBC: 2`)

Create any `.yaml` file inside `addons/better_dot_blocks/config/`. Each block is written once:

```yaml
BDBC: 2
category: Motion
node_types: [Node2D, CharacterBody2D, Node3D, CharacterBody3D]   # or `any`: shown for every script

blocks:
  move (steps) steps:                 # (steps) is a socket in the label
    inputs: {steps: 10}               # default value of each input (GDScript, written as-is)
    code: position += {steps} * Vector2.RIGHT.rotated(rotation)   # {steps} is where the value goes
    CharacterBody2D: |                # per-node-type code, only where it differs
      velocity = {steps} * Vector2.RIGHT.rotated(rotation)
      move_and_slide()
    Node3D: ~                         # `~` = not available for that node type
    note: "shown in the block's tooltip"
  x position:
    shape: value                      # value (reporter), statement, c-block or hat; lines ending in `:` are C-blocks
    code: position.x
  facing: Vector2.RIGHT.rotated(rotation)   # shorthand: a label with only shared code
  go to (target):
    code: position = {target}
    options:                          # a dropdown input: option label -> the code it writes
      target:
        mouse-pointer: get_global_mouse_position()
        middle: get_viewport_rect().size / 2.0
```

- `CharacterBody2D` falls back to `Node2D`, then to `code`; `CharacterBody3D` falls back to `Node3D`, then to `code`.
- A node-type key can also be a map with its own `code`, `inputs` overrides and `note`, e.g. a different default for 3D.
- Inputs may appear in the code in any order; the palette still shows each default in its label slot.
- An input with `options:` is a dropdown. It starts on its first option (unless `inputs` gives a default) and shows the option's label instead of its code; **Type a value…** in the dropdown lets you write custom code. A node-type map can have its own `options`. Reopened scripts show the chosen option again.
- Older `BDBC: True` files still load unchanged.

### Runtime helpers used by presets

Some Scratch/PenguinMod blocks have no one-line GDScript equivalent. Presets call small static helpers that ship with the addon, so generated scripts compile as long as the addon folder stays in the project:

| Class | Helpers |
| --- | --- |
| `BetterDotBlocksOperatorLibrary` | `sin_deg`, `cos_deg`, `tan_deg`, `asin_deg`, `acos_deg`, `atan_deg`, `log10`, `log2`, `gcd`, `lcm`, `letters_from_to`, `evaluate_expression` |
| `BetterDotBlocksListLibrary` | `reversed_copy` |
| `BetterDotBlocksSpeechLibrary` | `speak_text`, `stop_speaking` (prints, and speaks when `audio/general/text_to_speech` is enabled) |
| `BetterDotBlocksMotionLibrary` | `get_mouse_position_3d` |
| `BetterDotBlocksControlLibrary` | `wait_seconds_or_until` (checks every frame, and stops quietly if the node is freed) |
| `BetterDotBlocksBroadcasts` | `broadcast(message, content)`, `broadcast_and_wait(message, content)` (global: reaches every node in the running scene tree that has `_on_broadcast_<message>(content)`, which is what the **when I receive ()** block writes) |

Scratch loops yield every frame but GDScript loops do not, so the preset `forever` and `while ()` blocks start their body with `await get_tree().process_frame`. That keeps an endless loop from freezing the game. Start such loops from a `_ready`-style hat (`when flag clicked`), not from `_process`, which would start a new loop every frame. `repeat ()` always ends, so it stays synchronous.

Every `[INPUT,X]` autofill must itself be valid GDScript: dropdown-style inputs default to the code for their first option (for example `KEY_SPACE`, `get_global_mouse_position()`), and the comment beside each entry lists the code for the other options. The headless suite compiles every preset block with its defaults.

## Running Automated Verification

```bash
godot4 --headless --import
godot4 --headless -s res://tests/run_headless_tests.gd
```
