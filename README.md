# HOOPS Whiteboard

A native C++ / Objective-C++ whiteboard for **system-design diagrams**, rendered with
Tech Soft 3D HOOPS Visualize (HPS) 2026.9.0 using the **Metal** driver on macOS. Single user (not collaborative).

## Features

- Blank 2D orthographic whiteboard canvas on startup with a soft vertical off-white-to-gray gradient backdrop and subtle grid.
- Four node types for system design:

  | Shortcut | Place key | Type | Look |
  |----------|-----------|------|------|
  | `⌘B` | `1` | Box (Service / Sub-module) | rounded rectangle, light blue |
  | `⌘C` | `2` | Cylinder (Storage / Database) | cylinder, green |
  | `⌘P` | `3` | Pill (Event / Queue / Bus) | pill with message ticks, orange |
  | — | `4` | Client / External | compact rectangle, gray |

- **Spawn or convert shortcuts:** `⌘B`, `⌘C`, and `⌘P` spawn a new node at the mouse cursor when nothing is selected, or convert the currently selected node to that shape.
- **Rapid branching:** `⌘ + Arrow` (`⌘←`, `⌘↑`, `⌘↓`, `⌘→`) spawns a new connected box in that direction, selects it for immediate typing, and automatically resolves overlaps so nodes stay cleanly separated.
- **Direct inline typing:** With any node selected, start typing directly (no modifier keys) to replace its label. A dark-green outline box cursor tracks the insertion point and disappears when you press `Return` or `Esc`.
- **Exact text auto-sizing:** Labels render in Apple **SF Pro** (`System Font`, 30 px) and nodes automatically grow to fit their live measured text extent via `HPS::KeyPath::ComputeTextExtent`.
- **One-shot tools:** Place modes (`1`–`4`) and Connect mode (`C`) automatically return to Select mode after placing one node or creating one connection.
- **Directional connectors:** Arrows follow nodes live as you drag them.
- **Top-to-bottom example diagram:** Loadable anytime from **HOOPS Whiteboard ▸ Load Example Diagram** (or `E`): Web Client ↓ API Gateway ↓ Auth Service / App Service ↓ User DB / Event Queue ↓ Worker.

## Controls

| Action | Input |
|--------|-------|
| New Box / convert selected to Box | `⌘B` |
| New Cylinder / convert selected to Cylinder | `⌘C` |
| New Pill / convert selected to Pill | `⌘P` |
| Branch connected box in a direction | `⌘←`, `⌘↑`, `⌘↓`, `⌘→` |
| Place a single node | `1`–`4`, then click the canvas (returns to Select automatically) |
| Connect two nodes | `C`, then drag or click source to target (returns to Select automatically) |
| Inline rename selected node | start typing (`Backspace` edits, `Return` finishes, `Esc` unselects) |
| Rename via dialog | double-click node, select and press `Return`, or **Diagram ▸ Rename Selected…** |
| Select / move a node | click / drag it |
| Delete selected node or connector | `Delete` / `Backspace` |
| Unselect / cancel active mode | `Esc` |
| Pan | right- or middle-drag, `Space` + drag, or drag on empty canvas |
| Zoom | scroll wheel, trackpad pinch, `+` / `-` |
| Zoom to fit | `F` |
| Clear diagram | `X` (or **HOOPS Whiteboard ▸ Clear Diagram**) |
| Load example diagram | `E` (or **HOOPS Whiteboard ▸ Load Example Diagram**) |
| Show keyboard shortcuts | `⌘?` (or **Help ▸ Keyboard Shortcuts…**) |

## Menus

- **HOOPS Whiteboard:** Load Example Diagram, Clear Diagram, Quit.
- **Diagram:** Place Box, Place Cylinder, Place Pill, Place Client, Connect Nodes, Rename Selected…, Delete Selected, Zoom to Fit.
- **Help:** New Box (`⌘B`), New Cylinder (`⌘C`), New Pill (`⌘P`), Keyboard Shortcuts… (`⌘?`).

## Build (macOS, Apple Silicon)

Requirements: Xcode Command Line Tools, CMake >= 3.20, and the HOOPS Visualize 2026.9.0 SDK.

```sh
export SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk   # if your default SDK is missing/mismatched
cmake -S . -B build -DHOOPS_ROOT=/path/to/HOOPS_Visualize_2026.9.0
cmake --build build
open "build/HOOPS_Whiteboard.app"
```

`HOOPS_ROOT` defaults to the `HOOPS_ROOT` environment variable, or
`/Users/heppe/HOOPS/HOOPS_Visualize_2026.9.0`.
The license header `hoops_license.h` is read from the SDK's `include/` directory and is
not part of this repository. The app links the SDK's dylibs in place via `@rpath`, so keep
the SDK where it was at configure time (or re-run CMake).

## Layout

- `src/main.mm` – Cocoa app, window, menus, and Shortcuts dialog; initializes `HPS::World` with the license and `/System/Library/Fonts`.
- `src/WhiteboardView.h/.mm` – `NSView` hosting the HPS Metal canvas (`HPS::Window::Driver::Metal`), live text-extent measurement, mouse/keyboard handling, pan/zoom, and inline typing.
- `src/Diagram.h/.cpp` – Diagram model (nodes, connectors, hit-testing, overlap resolution, top-to-bottom starter example) and HPS rendering.
