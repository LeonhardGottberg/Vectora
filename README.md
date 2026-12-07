# Vectora

**Standalone prop placer and YMAP editor for RedM.**

Vectora lets you fly through the world with a free camera, place objects, propsets and plants, move and rotate them with a 3D gizmo, and organise everything into YMAPs. 
YMAPs are saved automatically on the client and can be exported as `.ymap.xml` for use in your own map resources, or imported from existing `.ymap.xml` files to keep editing them in-game.

**Coming from Spooner?** On first start, Vectora reads your existing Spooner database, copies it over and converts it to its own format, so you won't lose your existing projects.

It has no framework dependency: no database, no ESX/VORP/RSG. Permissions use the server's built-in ACE system.

- **Version:** 2.0.0
- **Game:** RedM (`rdr3`), Lua 5.4

---

## Foreword

Anyone who has ever ridden through the world of Red Dead Redemption 2 knows the thought: *what if there were a cabin right here?* A camp by the river, a busier main street, a saloon that exists on no other server. 
Bringing ideas like these to life should take imagination and a little patience, not a paid license.

That is why I brought this project back to life. I saw prop placers being sold for money, and it didn't sit right with me. **I want everyone to have the chance to shape the world of RDR2**, 
whether you run a large roleplay server or are just placing your very first fence post.

Vectora is meant to be a **community-driven project**. It belongs to the people who build with it, and it grows with every idea, bug report, translation and line of code you share. 
If something is missing, speak up. If you can improve it, join in.

### A special thank you to kibook

With [Spooner](https://github.com/kibook/spooner), kibook was one of the first to give us the means to shape the world of RDR2 at all. 
Countless towns, camps and hideouts began with that tool, and so did the inspiration for this one.

Thank you, kibook, for your work and for opening that door for all of us. Vectora is my way of helping to keep it open.

*— Leon*

---

## Table of contents

- [Foreword](#foreword)
- [Features at a glance](#features-at-a-glance)
- [Installation](#installation)
- [Permissions](#permissions)
- [Getting started](#getting-started)
- [Controls](#controls)
- [Features in detail](#features-in-detail)
  - [Free camera editor](#free-camera-editor)
  - [Spawn catalogue](#spawn-catalogue)
  - [Placing props](#placing-props)
  - [Selection](#selection)
  - [Gizmo (move and rotate)](#gizmo-move-and-rotate)
  - [Snapping](#snapping)
  - [Cloning](#cloning)
  - [Deleting](#deleting)
  - [Plant brush](#plant-brush)
  - [Properties menu](#properties-menu)
  - [YMAP properties (export values)](#ymap-properties-export-values)
  - [Active YMAPs (X)](#active-ymaps-x)
  - [Projects: load, import and export (J)](#projects-load-import-and-export-j)
  - [Undo and redo](#undo-and-redo)
  - [Entity handles](#entity-handles)
  - [Help, language and UI scale](#help-language-and-ui-scale)
- [YMAP export details](#ymap-export-details)
- [YMAP import details](#ymap-import-details)
- [Data storage](#data-storage)
- [Migrating from Spooner](#migrating-from-spooner)
- [Commands](#commands)
- [Configuration](#configuration)
- [Custom objects](#custom-objects)
- [Languages](#languages)
- [Credits](#credits)

---

## Features at a glance

- Free-flying editor camera with adjustable speed
- Searchable spawn catalogue of over 11,000 objects, about 900 propsets and over 200 plants, with favourites and a live 3D preview
- 3D gizmo for moving and rotating, with axis and plane handles, world and local space, and grid or angle snapping
- Multi-selection by Ctrl-click or a selection frame, so groups can be moved, rotated, cloned and deleted together
- Plant brush to paint plants onto the ground with adjustable radius and density, and erase them again
- Several YMAPs open at the same time, with one active YMAP for new props and drag-and-drop to move props between YMAPs
- Saves automatically after every change
- Export to `.ymap.xml`, with correct entity and streaming extents, and plants written as instanced `PropInstanceList` data
- Import from `.ymap.xml` (entities and plant instances), Vectora JSON and full backups
- Load a saved YMAP relative to the camera as a moved copy, which works well for reusable prefabs
- Per-prop YMAP values: LOD distance, LOD level, priority, flags, tint and more
- Undo and redo for every editing action
- Physics modes (static, floating, dynamic), collision, visibility, invincibility and health
- Fine-grained ACE permissions and a per-player entity limit
- Six languages: English, German, Polish, French, Spanish and Portuguese

---

## Installation

1. Copy the `vectora` folder into your server's `resources` directory.
2. Add the resource to your `server.cfg`:
   ```cfg
   ensure vectora
   ```
3. Set up permissions. Either copy the lines you need from `permissions.cfg` into your `server.cfg`, or execute the file, adjusting the path to where you placed the resource:
   ```cfg
   exec resources/vectora/permissions.cfg
   ```
   By default only `group.admin` gets full access:
   ```cfg
   add_ace group.admin vectora allow
   ```
4. Make sure your admins are in `group.admin`, for example:
   ```cfg
   add_principal identifier.license:xxxxxxxx group.admin
   ```
   The server console command `vectora_whois` prints the identifiers of connected players together with ready-to-paste `add_principal` lines (see [Commands](#commands)).
5. Restart the server, or run `refresh` and then `ensure vectora`.

---

## Permissions

Vectora uses ACE permissions under the root node `vectora`. Granting `vectora` gives everything. For finer control, grant individual nodes (all of them are listed and commented in `permissions.cfg`):

| Node | Allows |
|---|---|
| `vectora.view` | Opening the editor (required for everything else) |
| `vectora.noEntityLimit` | No entity limit (otherwise `Config.MaxEntities`, default **10**) |
| `vectora.spawn.object` | Spawning objects (also covers custom objects) |
| `vectora.spawn.propset` | Spawning propsets |
| `vectora.spawn.plantYFT` | Spawning plants and using the plant brush |
| `vectora.spawn.byName` | Spawning any model by typing its name, even if it is not in the catalogue |
| `vectora.modify.own[.networked/.nonNetworked]` | Editing props that belong to your own open YMAPs |
| `vectora.modify.other[.networked/.nonNetworked]` | Editing other entities, such as world objects or other players' props |
| `vectora.delete.own[...]` / `vectora.delete.other[...]` | Deleting your own or other entities |
| `vectora.properties.position` | Moving (gizmo, position fields, place on ground) |
| `vectora.properties.rotation` | Rotating |
| `vectora.properties.freeze` | Switching physics to static or dynamic |
| `vectora.properties.gravity` | Switching physics to floating |
| `vectora.properties.collision` | Toggling collision |
| `vectora.properties.visible` | Toggling visibility |
| `vectora.properties.invincible` | Toggling invincibility |
| `vectora.properties.health` | Setting health |
| `vectora.properties.clone` | Cloning |
| `vectora.properties.goTo` | "Fly there" (camera jumps to the entity) |
| `vectora.properties.registerAsNetworked` | Registering an entity as networked |

Permissions are checked on the server and sent to the client when the editor opens. After changing ACEs, run `vectora_refresh_perms` in the server console to push the new permissions to all players.

Adding existing world objects to a YMAP ("Add to database") requires `vectora.noEntityLimit` **and** a `vectora.modify.other.*` permission.

---

## Getting started

1. Press **Del** (or type `/vectora`) to open the editor. The camera detaches and the HUD appears.
2. Press **X** to open *Active YMAPs* and create a new YMAP, for example `valentine_saloon`. New props are placed into the active YMAP. If no YMAP exists when you place your first prop, Vectora asks for a name and then places the prop.
3. Press **F** to open the catalogue, search for a model and select it.
4. Aim the mouse pointer and press **E** to place the prop on the surface under the pointer.
5. Left-click the prop to select it and drag the gizmo handles to move it. Press **R** to switch to rotate.
6. When you are done, press **J**, open the **Export** tab, choose **YMAP (.ymap.xml)** and copy the generated text into a `.ymap.xml` file in your map resource.

Your work is saved automatically. Closing the editor or restarting the game does not lose anything; reopen it with **J → YMAPs → Load**.

---

## Controls

All bindings are RedM input actions and can be changed in `shared/config.lua` (`Config.Controls` and `Config.GizmoControls`). The keys below are the default keyboard and mouse bindings, as shown in the in-game legend.

### Editor

| Key | Action |
|---|---|
| **Del** | Toggle the editor on/off |
| **W A S D** | Move the camera |
| **Space / Shift** | Camera up / down |
| **Mouse wheel** | Camera speed |
| **Hold right mouse button** | Look around (cursor hidden) |
| **E** | Place the selected model at the pointer |
| **Left click** on a prop | Select it and open the gizmo |
| **Left mouse drag** | Selection frame (props of open YMAPs only) |
| **Ctrl + left click / drag** | Add props to or toggle props in the selection |
| **Tap right mouse button** on a prop | Delete it (a group is deleted after a confirmation) |
| **Q** | Plant brush on/off (only with a plant selected) |

### Gizmo

| Key | Action |
|---|---|
| **Left mouse drag** on a handle | Move or rotate |
| **Left click** next to the gizmo | Select another prop, start a frame, or deselect |
| **Hold right mouse button** | Look around; while dragging, cancels the drag |
| **R** | Switch between move and rotate |
| **B** | Switch between world and local space |
| **G** | Snapping on/off |
| **I** | Next snap step |
| **Shift** (while dragging) | Fine snap: 0.1 m / 5° |
| **Ctrl** (while dragging) | Coarse snap: 1 m / 15° |
| **Ctrl + Shift** (while dragging) | Coarsest snap: 5 m / 45° |
| **U** | Place on ground (single prop only) |
| **C** | Clone in place (the whole selection) |

### Plant brush

| Key | Action |
|---|---|
| **Hold left mouse button and drag** | Paint plants |
| **Mouse wheel** | Brush circle larger / smaller |
| **Ctrl + mouse wheel** | Density higher / lower |
| **Tap right mouse button** | Delete all plants inside the circle |
| **Hold right mouse button** | Look around |
| **Q** | Back to the normal mouse |

### Menus

| Key | Action |
|---|---|
| **F** | Spawn catalogue |
| **Tab** | Properties of the target under the pointer, or of the selected prop |
| **X** | Active YMAPs |
| **J** | Projects (load, import, export) |
| **H** | Help and settings |
| **M** | Entity handles in the world on/off |
| **1** | Show / hide the key legend |
| **2** | Switch language |
| **Esc** | Close menu |

---

## Features in detail

### Free camera editor

Opening the editor replaces the gameplay camera with a scripted free camera that starts where the gameplay camera was. Your character stays where it is. Movement speed is changed with the mouse wheel; the range and step size are set in `Config.Camera`.

The HUD shows:

- camera speed and compass heading
- the model currently selected for placing
- the target under the pointer: model, database ID, network ID and world coordinates
- gizmo state: mode, space, snap step and the value of the current drag
- the active YMAP and how many YMAPs are open
- entity count and limit
- plant brush state: radius, density and number of plants placed
- undo and redo buttons

Only one editor action runs at a time. If the editor keeps failing on every frame, it switches itself off and shows a message, so the game stays playable.

### Spawn catalogue

Press **F** to open the catalogue. It has four tabs, each shown only if you have the matching permission:

- **Objects** – from `data/objects.json` (over 11,100 models)
- **Plants** – from `data/plantYFTs.json`; these are exported as instanced plants (over 230 models)
- **Propsets** – from `data/propsets.json`
- **Custom objects** – from `data/customObjects.json` (see [Custom objects](#custom-objects))

Features:

- **Search** by model name. If you type several words, a model must contain all of them.
- **Favourites:** mark models with the star and filter with "Favourites only". Favourites are saved on your PC.
- **Live preview:** hovering a model, or moving through the list with the arrow keys, shows a slowly spinning, semi-transparent preview in front of the camera. Objects and plants have a preview; propsets do not.
- **Keyboard:** arrow keys move through the list and **Enter** selects.
- **Spawn by name:** with `vectora.spawn.byName`, any search text can be used as a model name, even if it is not in the catalogue.
- **Clear selection** removes the current model.

The catalogue closes after you choose a model. Selecting a plant shows a hint that **Q** starts the plant brush.

### Placing props

Press **E** to place the selected model where the pointer hits the world. The prop:

- faces the same direction as the camera
- is placed on the ground
- starts as **static** (frozen) by default (`Config.Physics.DefaultObject`)
- belongs to the **active YMAP**

A **propset** is expanded into its individual objects. Each object becomes its own prop, so you can edit or delete parts of it.

Placing is blocked when you have reached your entity limit or lack the spawn permission.

### Selection

- **Left click** a prop to select it. The gizmo opens on it.
- **Drag** with the left mouse button to draw a selection frame. Every prop of an open YMAP whose centre is inside the frame is selected.
- **Ctrl + click** toggles a single prop in the selection; **Ctrl + drag** adds everything in the frame.
- **Left click** on empty space deselects.

Selected props are outlined with a bounding box. The prop under the pointer gets a hover outline.

### Gizmo (move and rotate)

The gizmo works on one prop or on a whole selection.

- **Move mode:** three axis arrows (X red, Y green, Z blue) and three plane handles (XY, XZ, YZ) for moving along two axes at once. Handles that point straight at the camera are greyed out and locked, because dragging them would be unreliable.
- **Rotate mode:** three rings around the prop. When a ring is seen edge-on, dragging uses screen movement instead.
- **World / local space (B):** handles are aligned with the world axes or with the prop's own axes.
- **Groups** move and rotate around their common centre, and keep their arrangement.
- **Guides:** while dragging, guide lines show the axis and the start position. In rotate mode an arc shows the angle.
- **Network control:** for networked entities the gizmo requests network control first. If control is not granted yet, it shows "Waiting for network control …".
- **Right mouse button** while dragging cancels the drag and puts the props back where they started.
- **U** places a single prop on the ground and keeps its heading.

### Snapping

Press **G** to turn snapping on. While it is on, a grid (move) or angle ticks (rotate) are drawn at the gizmo.

- Grid steps: 0.01, 0.1, 0.5, 1.0 m
- Angle steps: 1°, 5°, 15°, 45°
- Press **I** to go to the next step.

The modifier keys snap a single drag even when snapping is off:

- **Shift:** 0.1 m / 5°
- **Ctrl:** 1 m / 15°
- **Ctrl + Shift:** 5 m / 45°

All steps can be changed in `Config.Gizmo`.

### Cloning

Press **C** with the gizmo open to clone the selected prop or the whole selection in place. The selection then moves to the clones, so you can drag them away straight away. Clones go into the active YMAP. If no YMAP exists yet, Vectora asks for a name first.

### Deleting

- **Tap the right mouse button** on a prop to delete it.
- If the prop is part of a multi-selection, Vectora asks once and then deletes the whole selection.
- Props can also be deleted from *Active YMAPs* (X) and from the properties menu.

Deleting can be undone.

### Plant brush

The plant brush paints plants from the plant list onto the ground.

1. Select a plant in the catalogue (**F → Plants**).
2. Press **Q** to turn on the brush. A circle follows the ground under the pointer.
3. Hold the left mouse button and drag to paint. Plants are spread randomly with a minimum distance, so they don't overlap, and each gets a random heading.
4. **Mouse wheel** changes the circle radius (0.5–30 m). **Ctrl + mouse wheel** changes the density (0.05–4 plants per m²).
5. **Tap the right mouse button** to delete all plants inside the circle. Only plants are deleted (`Config.Brush.EraseOnlyPlants`).

You can paint with different plant models over each other; spacing is kept per model. Each brush stroke is a single undo step. Painted plants are exported as instanced plants (see [YMAP export details](#ymap-export-details)).

### Properties menu

Press **Tab** while pointing at a prop, or with a prop selected, to open its properties. The menu can also be opened from *Active YMAPs*.

It shows the entity's handle, database ID, YMAP, network ID, whether you have network control, and its current state. If you may not modify the entity, the menu is read-only.

**Placement tab**

- **Position:** type exact X/Y/Z coordinates and set them.
- **Rotation:** type pitch / roll / yaw in degrees (game order ZXY), or **Reset** to 0/0/0.
- **Place on ground**
- **Open gizmo:** closes the menu and opens the gizmo on this entity.

**Physics**

- **Physics mode:**
  - *Static* – frozen; does not move or fall.
  - *Floating* – can move but has no gravity, so it stays in the air.
  - *Dynamic* – full physics: falls, rolls and reacts to impacts. Collision is always on.
- **Collision** on/off (not possible in dynamic mode).
- Floating and dynamic are not allowed on objects that belong to the game world, because this can crash the game. Clone the world object and change the clone instead.
- Breakable items such as bottles are prevented from shattering (`Config.Physics.PreventBreaking`).

**State**

- **Visible**
- **Invincible**
- **Health**

**Actions tab**

- **Fly there:** moves the camera in front of the entity. Your character stays where it is.
- **Add to database / Remove from database:** add an existing world object to the active YMAP, or remove a prop from its YMAP without deleting it from the world.
- **Request control** and **Register as networked**
- **Delete**

Every change in this menu is recorded for undo.

### YMAP properties (export values)

In *Active YMAPs* (X) each prop has a **Properties** button for the values written to the exported YMAP. Only values that differ from the default are stored, and they are highlighted. Each field can be reset on its own, or all at once.

**Props (`CEntityDef`)**

- Flags
- LOD distance (`-1` = model value) and child LOD distance
- LOD level (`LODTYPES_DEPTH_HD`, `…_ORPHANHD`, …)
- Priority (`PRI_REQUIRED`, `PRI_OPTIONAL_*`)
- Tint, blend age layer, blend age dirt
- Power grid ID

The panel also shows the flags that will actually be exported. Vectora adds **+32** for static props and **+1** for props that are tilted (pitch or roll not zero).

**Plants (instances)**

- Flags, LOD distance, instance LOD distance, child LOD distance
- LOD level and priority
- Tint (per plant)
- Power grid ID
- Entity promotion, pre-bake collision

Plants with the same model and the same values form one instance group on export; tint applies per plant.

Defaults for both types are set in `Config.Ymap.Entity` and `Config.Ymap.Plant`.

### Active YMAPs (X)

This panel shows every YMAP that is currently open, as a tree:

- **New YMAP:** creates a YMAP, saves it immediately and makes it active.
- **Click a YMAP** to make it active. New, cloned and painted props go into the active YMAP.
- **Expand / collapse** a YMAP to see its props, with ID, model and physics mode.
- **Filter** by ID or model.
- **Drag and drop** props onto another YMAP to move them. Ctrl-click and Shift-click select several props; Esc cancels the drag.
- **Click a prop** to open its properties. Buttons per prop: *Gizmo*, *Properties* (YMAP values), *Delete*.
- **Rename**, **Save now** and **Close** per YMAP, and **Close all**.
- A status per YMAP shows *Saved*, *Saving shortly …* or *Not saved* with the error.
- The header shows how many YMAPs are open and how many entities you have out of your limit.

**Closing** a YMAP saves it and removes its props from the world. The YMAP stays saved and can be loaded again. If another player has network control of some of its props, the YMAP stays open and nothing is removed.

**Props that could not be spawned** (missing model, or entity limit reached) are marked *not loaded*. They are kept in the saved YMAP, so nothing is lost.

### Projects: load, import and export (J)

**YMAPs tab** – your saved YMAPs:

- **Load:** opens the YMAP alongside the ones already open and makes it active. Double-click also loads.
- **Place relative to the camera (as a copy):** loads a moved and rotated copy in front of the camera under a new name (suffix `_copy`, `_copy2`, …). The original stays unchanged. This also works for YMAPs that are already open, so it is useful for reusable prefabs.
- **Delete:** permanently removes a saved YMAP. Close it first if it is open.
- After loading, any problems are listed under *Notes while loading*.

**Export tab** – formats:

| Format | Result |
|---|---|
| **YMAP (.ymap.xml)** | One XML text per open YMAP, ready for a map resource |
| **Vectora JSON** | One Vectora backup per open YMAP, for keeping or sharing |
| **Backup of all YMAPs** | One text with **all** saved YMAPs, including closed ones |

RedM cannot write files from the menu, so each export is shown as text with a **Copy** button. Paste it into a `.ymap.xml` or `.json` file yourself. The result shows how many objects, plants and plant groups were exported, and any warnings.

**Import tab** – formats:

| Format | Use |
|---|---|
| **YMAP (.ymap.xml)** | Paste the content of a `.ymap.xml` file to create a new YMAP from it |
| **Vectora JSON** | Restore a single YMAP from a Vectora JSON export (older Spooner-style databases are converted automatically) |
| **Backup of all YMAPs** | Restore every YMAP from a full backup; names are taken from the backup |

Options:

- **Name** for the new YMAP (not needed for backups). Existing names are rejected.
- **Spawn now:** open the imported YMAP straight away, in addition to the ones already open.
- **Relative to camera:** together with *Spawn now*, places it in front of the camera.

The import result shows how many objects and plant instances were read, how many were skipped, and any warnings.

### Undo and redo

Almost every editing action can be undone: placing, deleting, moving, rotating, placing on ground, cloning, brush strokes, erasing with the brush, physics, collision, visibility, invincibility, health, YMAP values, moving props between YMAPs, and adding or removing props from a YMAP.

Use the **undo/redo buttons** in the HUD; hovering a button shows which action it will undo or redo. Undo and redo check your permissions and entity limit again. If a step cannot be applied completely, for example because a world object no longer exists, you get a notice listing what failed.

By default the history is unlimited (`Config.History.Depth = 0`). Closing a YMAP removes its steps from the history.

### Entity handles

Press **M** to show text labels for all objects within `Config.EntityHandleDrawDistance` (default 20 m), with their entity handle and, for your props, their database ID. This helps with debugging and with finding a specific object.

### Help, language and UI scale

Press **H** for the help panel. It contains:

- all key bindings for the editor, gizmo, plant brush and menus
- a **language** selector (in the editor, key **2** cycles through languages)
- a **font size** slider that scales the whole interface

Your language, UI scale and favourites are saved on your PC.

---

## YMAP export details

Vectora writes a complete `CMapData` XML:

- **Entities** become `CEntityDef` items, with archetype name, position, rotation (converted to the YMAP quaternion convention), flags and all YMAP values.
- **Plants** (models from `data/plantYFTs.json`) are written as `instancedData → PropInstanceList`. They are grouped by model and YMAP values, and each group gets its own `BatchAABB`, `InstanceLodDist` and population grid bitset.
- **Entity extents** and **streaming extents** are calculated from the real model dimensions and each prop's LOD distance. When the LOD distance is `-1`, `Config.Ymap.ExtentsLodFallback` (150 m) is used.
- `flags` and `contentFlags` are set automatically depending on whether the YMAP has entities, plants or both.
- Models whose name is unknown are written as `hash_XXXXXXXX`, with a warning.
- Exporting fails with a clear message if a model cannot be loaded to read its dimensions.

## YMAP import details

- Reads `CEntityDef` items from `entities` and plant instances from `instancedData/PropInstanceList`.
- Archetype names in `hash_XXXXXXXX` form are resolved back to hashes.
- Instance matrices that are not quite orthonormal are corrected, with a warning.
- Entity `extensions` are not imported; you get a warning for each prop that had them.
- Other entity types and invalid items are skipped and counted.
- The result is checked against the Vectora schema before it is saved.

---

## Data storage

All YMAPs are stored **client-side** in the resource's KVP storage, so they are saved on the player's own PC and not on the server. Use **Export → Backup of all YMAPs** to move your work to another PC or to share it.

- YMAPs are saved after every change.
- Non-static props are also checked every 2 seconds (`Config.Ymaps.CheckIntervalMs`), so props that fell or were pushed are saved at their new position.
- When the resource stops, every open YMAP is saved once more, and with `Config.CleanUpOnStop = true` all spawned props are removed from the world.

---

## Migrating from Spooner

On first start, Vectora looks for databases from the resources listed in `Config.LegacyResources` (default: `spooner`) and imports them once, together with your favourites. Older database formats are converted automatically when they are loaded; a backup of the original data is kept before conversion. Legacy JSON exports can also be imported through **J → Import → Vectora JSON**.

Only objects and propsets are imported; peds, vehicles, attachments, scenarios and similar Spooner data are skipped.

---

## Commands

**Client (chat)**

| Command | Description |
|---|---|
| `/vectora` | Toggle the editor |
| `/vectora_db` | Open *Active YMAPs* |
| `/vectora_savedb` | Open *Projects* (load, import, export) |
| `/vectora_perms` | Print your current permissions to the F8 console and request them again |

**Server console**

| Command | Description |
|---|---|
| `vectora_refresh_perms` | Push updated permissions to all connected players |
| `vectora_whois [serverId]` | Print a player's identifiers, ready-to-paste `add_principal` lines, and whether key permissions are granted. Without an ID it lists all players. |

---

## Configuration

Everything is in `shared/config.lua`. The most important settings:

| Setting | Default | Description |
|---|---|---|
| `Config.LogLevel` | `'info'` | `debug`, `info`, `warn` or `error` |
| `Config.Languages` / `DefaultLanguage` | 6 languages / `'en'` | Available UI languages |
| `Config.Controls`, `Config.GizmoControls` | see file | All key bindings |
| `Config.Camera` | speed 0.10 (0.01–1.00) | Free camera speed, step size and mouse sensitivity |
| `Config.Gizmo` | | Gizmo size, default space, snap steps, colours, grid |
| `Config.Selection` | | Colours of selection boxes, max. boxes drawn (40) |
| `Config.Physics.DefaultObject` | `'static'` | Physics mode for new props |
| `Config.Physics.PreventBreaking` | `true` | Prevent breakable items from shattering |
| `Config.Preview` | enabled | Live preview: transparency, spin speed, debounce |
| `Config.History.Depth` | `0` | Undo depth (0 = unlimited) |
| `Config.Brush` | radius 3 m, density 0.5/m² | Plant brush limits, density steps, colour, erase only plants |
| `Config.Ymaps` | | Autosave check interval, suffix for copies |
| `Config.Ymap.Entity` / `.Plant` | | Default YMAP values for export |
| `Config.Ymap.ExtentsLodFallback` | `150.0` | LOD used for streaming extents when LOD = -1 |
| `Config.MaxEntities` | `10` | Entity limit for players without `vectora.noEntityLimit` |
| `Config.LegacyResources` | `{ 'spooner' }` | Resources to import databases from on first start |
| `Config.CleanUpOnStop` | `true` | Remove spawned props when the resource stops |
| `Config.EntityHandleDrawDistance` | `20.0` | Range of the entity handle labels |

---

## Custom objects

To add your own streamed models (or any model missing from the catalogue), list their names in `data/customObjects.json`:

```json
[
  "my_custom_table",
  "my_custom_sign"
]
```

They appear in the **Custom objects** tab and need the `vectora.spawn.object` permission.

---

## Languages

Translations are in `locales/*.json`: `en`, `de`, `pl`, `fr`, `es`, `pt`. Missing keys fall back to the default language. To add a language, copy `en.json`, translate the `strings`, set `code` and `name`, and add its ID to `Config.Languages`.

---

## Credits

- Fonts: **Big Shoulders** (SIL Open Font License) and **DejaVu Sans Condensed** (DejaVu license). The license texts are in `ui/fonts/`.
