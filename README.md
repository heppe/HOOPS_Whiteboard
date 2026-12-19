# HOOPS Whiteboard

A small C++ / Objective-C++ whiteboard for **system-design diagrams**, rendered with
Tech Soft 3D HOOPS Visualize (HPS) 2026.9.0 on macOS. Single user (not collaborative).

## Features

- 2D orthographic whiteboard canvas with a subtle grid.
- Four node types for system design:

  | Key | Type | Look |
  |-----|------|------|
  | `1` | Service / Sub-module | rounded rectangle, blue |
  | `2` | Storage / Database | cylinder, green |
  | `3` | Event / Queue / Bus | pill with message ticks, orange |
  | `4` | Client / External | compact rectangle, gray |

- Directional connectors with arrowheads that follow nodes as they are dragged.
- Opens with a starter diagram: Web Client → API Gateway → Auth Service / App Service → User DB, App Service → Event Queue → Worker.
- All actions are also in the **Diagram** menu.

## Controls

| Action | Input |
|--------|-------|
| Place a node | `1`–`4`, then click the canvas (repeat; `Esc` to finish) |
| Select node / connector | click it |
| Move a node | drag it |
| Connect two nodes | `C`, then drag from source to target, or click source then target |
| Rename a node | double-click it, or select and press `R` / `Return` |
| Delete selected node (and its connectors) or connector | `Delete` / `Backspace` |
| Pan | right- or middle-drag, Space + drag, or drag on empty canvas |
| Zoom | scroll wheel, trackpad pinch, `+` / `-` |
| Zoom to fit | `F` |
| Clear diagram | `X` (or Diagram ▸ Clear Diagram) |
| Reload example | `E` |
| Back to select mode | `V` or `Esc` |

## Build (macOS, Apple Silicon)

Requirements: Xcode Command Line Tools, CMake >= 3.20, and the HOOPS Visualize 2026.9.0 SDK.

```sh
export SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk   # only if your default SDK is broken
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

- `src/main.mm` – Cocoa app, window and menus; creates the `HPS::World` with the license.
- `src/WhiteboardView.h/.mm` – NSView hosting the HPS canvas (Metal driver); mouse/keyboard handling, pan/zoom.
- `src/Diagram.h/.cpp` – diagram model (nodes, connectors, hit-testing) and its HPS rendering.
