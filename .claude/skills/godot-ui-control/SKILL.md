---
name: godot-ui-control
description: >
  Godot 4.7 Control-node API for menus and HUDs: anchors, Containers, Theme and StyleBox, focus
  neighbours and stretch settings, with a headless layout check. Use when Godot UI overlaps or
  drifts on resize, buttons ignore the gamepad, or an invisible panel swallows clicks. Not for
  engine-neutral UI rules (`game-ui-ux`; load both) or rebinding (`input-systems`).
---

# Godot UI / Control nodes (4.x)

Lay out responsive UI with `Control` anchors and `Container` nodes, style it with a
`Theme`, make it navigable by keyboard and gamepad, and prove the layout holds at more
than one screen size. Targets **Godot 4.7** (see Version notes). Design rules (what a good
HUD or menu needs) live in `game-ui-ux`; load both for engine UI work.

## When to use

- HUDs, menus, inventories, dialog boxes or settings screens built from `Control` nodes;
  UI that must adapt to window size; theming; focus navigation for controller/keyboard.

**When *not* to use:** in-world `Node2D`/sprites → `godot-nodes-scenes`; UI tweens →
`godot-animation`; rebinding → `input-systems`; card hands and VN text boxes →
`card-game` / `visual-novel`.

## Core workflow

1. **Read the stretch settings first.** `project.godot` `[display]` holds
   `window/size/viewport_width`/`viewport_height`. Tactics uses `canvas_items` and
   `expand` to accommodate wider or taller windows.
2. **Use `Control` nodes for UI**, not `Node2D`, and put HUDs under a `CanvasLayer` so the
   game camera does not move them.
3. **Anchor top-level panels; let Containers place their children.** Outside containers,
   set anchors with presets (`set_anchors_and_offsets_preset()`). Inside a `VBoxContainer`,
   `HBoxContainer`, `GridContainer` or `MarginContainer`, the container owns position and
   size; steer it with `size_flags_*`. In a `.tscn`, a Full Rect panel reads:

   ```ini
   [node name="PauseMenu" type="Control"]
   anchors_preset = 15
   anchor_right = 1.0
   anchor_bottom = 1.0
   grow_horizontal = 2
   grow_vertical = 2
   ```

   Keep whatever `layout_mode` line Godot wrote; it records whether anchors or a parent
   container drive the node.
4. **Style with one `Theme`.** Set a project-wide theme with `gui/theme/custom="res://ui/theme.tres"`
   in `project.godot`, or assign `theme` on the top Control; children inherit it. Use
   per-node `add_theme_*_override` only for exceptions.
5. **Wire focus.** Give the first button focus when a menu opens (`grab_focus()`), keep
   `focus_mode = FOCUS_ALL` on anything a gamepad must reach, and set
   `focus_neighbor_*` only where the automatic geometry guess is wrong.
6. **Connect signals** (`pressed`, `toggled`, `text_submitted`, `value_changed`).
7. **Test fixed controls and viewport sizes** with `python3 tools/run_contracts.py --test ui srpg_ui`.
   Keep fixed nodes in the scene. Follow [layout rules](../../../rules/ui-layout.md) for dynamic
   children and [godot-debug](../../../.dsh/skills/godot-debug/SKILL.md) for visual checks.

## Patterns

### 1. Full Rect from code (anchors *and* offsets)

```gdscript
extends Control

func _ready() -> void:
    # Setting only anchors (or `anchors_preset`) keeps the old offsets, so the rect
    # would not snap to the preset. This moves anchors AND resets offsets.
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
```

### 2. A menu from containers, with initial focus

```gdscript
extends VBoxContainer    # children stack vertically, auto-sized

func _ready() -> void:
    for child in get_children():
        if child is Button:
            child.pressed.connect(_on_button_pressed.bind(child.name))
    # Give the first button focus so a gamepad can navigate immediately.
    if get_child_count() > 0:
        (get_child(0) as Control).grab_focus()

func _on_button_pressed(which: StringName) -> void:
    match which:
        "PlayButton":  get_tree().change_scene_to_file("res://game.tscn")
        "QuitButton":  get_tree().quit()
```

### 3. One child takes the leftover space

```gdscript
func _ready() -> void:
    $Label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
    $Spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL   # grows to fill
```

## Gotchas

- **Mixing manual position with Containers.** A container child cannot keep its own
  position or anchors; the container overwrites them on every sort. To nudge, rotate or
  scale one (a hover pop), set `offset_transform_enabled = true` and use
  `offset_transform_position`/`_rotation`/`_scale`, which the container leaves alone.
- **Anchors vs offsets.** Anchors are fractions of the parent; offsets are pixels from the
  anchored point. Positioning with anchors at 0 makes UI ignore window size.
- **UI under a `Node2D`** doesn't theme, anchor or take focus correctly. Keep UI in a
  `Control` subtree, under a `CanvasLayer` for HUDs.
- **Gamepad does nothing** → nothing has focus. Call `grab_focus()` when the screen opens;
  plain `Control`s default to `FOCUS_NONE`, `FOCUS_CLICK` is mouse-only, and
  `grab_focus()` on a `FOCUS_NONE` control only prints a warning.
- **Invisible full-rect panel swallows clicks** → its `mouse_filter` is `STOP`. Set
  `MOUSE_FILTER_IGNORE` on decorative panels and HUD roots.
- **Looks right in the editor, cramped or off-screen on ultrawide or 4:3** → stretch
  `aspect` is `keep` (black bars) or the panel is anchored to a corner instead of the
  edge it should follow. Test the effective viewport sizes in [srpg_ui_contract.gd](../../../game/tests/srpg_ui_contract.gd).
  For scrolling views, check the container bounds and allow clipped content.
- **Theme vs override.** Per-node `add_theme_*_override` calls beat the inherited `Theme`;
  many of them defeat central theming and make restyling slow.
- **`rect_*` properties are renamed.** Godot 3's `rect_size`/`rect_position`/`rect_min_size`
  are now `size`/`position`/`custom_minimum_size`.

## References

- Read `references/layout-and-theming.md` when you need the anchor/offset maths, every
  Container type, size-flag values, building a Theme and StyleBox in code, focus neighbour
  wiring, offset transforms, the built-in `VirtualJoystick`, or common Control signals.

## Related skills

- `game-ui-ux` for engine-neutral rules: scaling, safe areas, focus flow, screen stack.
- `godot-animation` for Tween-based UI transitions.
- `godot-signals-groups` for wiring UI events to game logic.
- `input-systems` for rebindable input and multi-device focus.
- `card-game` / `visual-novel` for UI-heavy genre templates.

## Version notes

Last verified: 2026-11-11 against Godot 4.7.2-stable (released 2026-08-18).

- `Control.offset_transform_*` and the `VirtualJoystick` node are new in 4.7.
- The engine defaults differ from [the Tactics viewport](../../../game/project.godot).

Sources: [Control @ 4.7.2-stable](https://github.com/godotengine/godot/blob/4.7.2-stable/doc/classes/Control.xml),
[ProjectSettings @ 4.7.2-stable](https://github.com/godotengine/godot/blob/4.7.2-stable/doc/classes/ProjectSettings.xml),
[main.cpp @ 4.7.2-stable](https://github.com/godotengine/godot/blob/4.7.2-stable/main/main.cpp),
[Multiple resolutions](https://docs.godotengine.org/en/stable/tutorials/rendering/multiple_resolutions.html),
[Godot 4.7 release](https://godotengine.org/releases/4.7).
