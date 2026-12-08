# GEDR LiDAR Sketch

Separate native iOS source project for GEDR property measurement. **Native compilation and core tests passed; signing and physical-device validation remain pending.** GEDR Field Photos was not opened or changed.

## Implemented source

- SwiftUI navy, white and silver interface; homeowner projects and addresses.
- Apple RoomPlan captures with one shared ARSession across successive rooms. Finish Room preserves AR tracking; Scan Next Room reuses the session. StructureBuilder produces a CapturedStructure and original USDZ model.
- Tracking readiness gate, interruption detection, fresh-frame checks, recovery using an ARWorldMap from a completed room, and a 30-second recovery timeout. The interrupted room is discarded. Recovery is allowed only within the open scan. A new scanning screen creates a separate coordinate group.
- Atomic local storage after each completed room and explicit edits. Raw CapturedRoom JSON is retained. Saved groups can be merged after an interrupted merge or app relaunch. No merging across independent groups.
- Dimensioned 2D plans separated by level and scan group; editable room names, levels, width/depth extents, height, and captured opening dimensions/position. Extent edits scale a room about its minimum X/Y corner; they are not a general CAD constraint solver or an individual-wall drag editor.
- Original 3D capture via USDZ/Quick Look. Edits affect the 2D model and quantities, not the original RoomPlan/USDZ capture.
- Imperial floor, projected ceiling, gross/net wall, baseboard and 2-/4-foot flood-cut quantities. Overlapping opening deductions use geometric unions. Captured openings and their dimensions appear in reports.
- Paginated native PDF reports, CSV exports, and the iOS share sheet. Sharing requires the user's action; no automatic emailing or upload.

## Current validation status

**Passed on Windows:** deterministic Xcode project generation; JSON parsing; 30 Xcode object IDs and references; all 7 source files; shared scheme; bundle identity consistency; camera permission; 1024px opaque RGB app icon.

**Passed on GitHub macOS CI, December 8, 2026:** `swift test`, unsigned Debug simulator build and unsigned Release iPhone build. [Native iOS checks #1](https://github.com/gbo2336-art/gedr-lidar-sketch/actions/runs/48185351357) succeeded for revision `3ba61fe10bc3f72a1e8539e4f6ca4e659932709e`, with 58 seconds total workflow duration. The runner used Xcode 26.6 and iOS SDK 26.5. The five XCTest cases exercise the same Swift quantity core used by the app.

**Not yet performed:** native UI runtime/rendering checks, EAS project creation or build, signing, installation, physical scanning, PDF visual inspection, or performance testing. The CI run used the account's included compute allowance; no purchase or Apple enrollment was made. No Expo credentials were accessed. The compile-only workflow does not retain an installable app artifact.

The reported iOS version is 27.0.1; this has not been independently verified. The app targets iOS 17+. Confirm the phone's version/build and choose a compatible installed Xcode/SDK for device testing. A simulator cannot validate LiDAR scanning.

## Open the project

On a Mac, open `ios/GEDRLiDARSketch.xcodeproj`, select scheme **GEDRLiDARSketch**, and use the build instructions in [docs/BUILD.md](docs/BUILD.md). Native sources and a shared scheme are already checked into this folder. No Expo prebuild is needed.

Windows tooling (Node only, no dependencies):

```powershell
npm run verify
# Only after adding/removing Swift files:
npm run generate
```

Native core tests on a machine with Swift:

```sh
swift test
```

## Measurement limits

Values are estimates until checked in the field. Floor area comes from captured floor polygons; missing polygons generate a warning and display zero, not a guessed rectangular area. Ceiling area is the horizontal projection of the floor, not a measured sloped/stepped ceiling. Walls use width × bounding height; curved walls are approximated and warned about. Doors, windows and openings must be associated with their parent wall for deductions; unassigned openings trigger a warning.

Baseboard subtracts unioned widths of openings reaching within 0.05 m (approximately 2 inches) of the floor. Flood cuts subtract only the portions of openings intersecting the cut band, with heights clipped to the wall. Quantities count each room's wall face, including both faces of shared partition walls. No waste, trim returns, demolition extras, material thickness, or pricing is added. Room resizing may change adjacency and must be reviewed.

No ESX exporter or validated Xactimate integration is included. No claim of automatic doorway detection is made: the operator finishes each room and starts the next while tracking remains active. No cloud sync, background scanning, jobsite photo feature, or cross-launch continuation of an AR coordinate session is implemented.

See [docs/DEVICE-VALIDATION.md](docs/DEVICE-VALIDATION.md) before relying on any quantities and [docs/BUILD.md](docs/BUILD.md) for the next user actions.
