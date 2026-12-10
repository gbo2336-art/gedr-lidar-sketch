> December 9 contractor update: the historical CI pass below covers only the December 8 baseline. Updated native builds, eleven Swift tests, UI rendering and device tests remain pending. Start with [CONTRACTOR-HANDOFF.md](CONTRACTOR-HANDOFF.md).

# Physical iPhone validation — release gate

Physical-device status: NOT RUN. Core Swift tests and unsigned simulator/device compilation passed in [GitHub run #1](https://github.com/gbo2336-art/gedr-lidar-sketch/actions/runs/48185351357) on December 8, 2026. Do not treat simulated plans or a successful build as a scan validation.

Record app revision/build, iPhone model, iOS version/build, SDK/Xcode, battery level, environment and tester. Save test results beside the build record; do not commit homeowner data to source control.

## Native build and permissions

- Run Swift tests and unsigned simulator/device builds; record exact outputs.
- Install the signed app on iPhone 12 Pro. Deny Camera: show a clear recovery message and do not crash. Grant permission in Settings and reopen capture.
- Launch on unsupported hardware/simulator: show unsupported scanning state; do not generate fake rooms.
- Check text sizing, keyboard dismissal, portrait safe areas, VoiceOver control names and white/navy/silver contrast.

## Connected rooms

1. Use two adjoining rooms with a doorway and known tape/laser dimensions. Start a new homeowner project.
2. Capture all room-one walls/corners/openings. Finish Room; confirm room saved.
3. Keep the app open, walk through the doorway and Scan Next Room. Finish that room, then Finish & Connect Rooms.
4. Verify shared doorway location and orientation in 2D and original 3D. There must be no unexplained rotation, overlap or gap. Record measured drift; investigate any mismatch before estimating.
5. Repeat with three rooms, a hallway, different orientations and an L-shaped room. Check levels separately if using stairs. Independently confirm level assignment.

The user explicitly changes rooms. Doorway crossing is not automatically detected. Starting a fresh scan creates an independent group and must never overlay it as aligned with the first.

## Failure recovery and persistence

- Cover the camera or point at a blank wall until tracking degrades. Finish Room must be disabled while tracking is unreliable. Persistent loss discards the unfinished room.
- Return to a prior room, select Recover Tracking, and confirm recovery before starting another capture. Compare alignment against the pre-interruption plan.
- Move to an unfamiliar area during recovery: after 30 seconds it must stay blocked, preserve completed rooms and offer retry/close.
- Background/foreground, lock/unlock, incoming-call interruption and failed tracking in the first room. If no recovery map exists, close and start a separate group.
- Force-quit after a completed room. Relaunch: homeowner/project and saved rooms must survive. Connect Saved Rooms should merge only that group's raw captures.
- Test failed merge/export; original rooms must survive and allow retry from the project.
- Test storage write failures with a development fault injection. Failed saves must be visible, must not report success, and should allow retry while pending data remains in memory.
- Check closing during processing. No late callback may add an unexpected room after closing.

Autosave occurs at completed room boundaries. An unfinished room and unsaved editor changes may be lost. World maps are retained locally, but cross-launch relocalization is deliberately not implemented.

## Quantities and editing

- Compare dimensions against tape/laser measurements for rectangles, concave footprints, angled walls, doorways, windows, low sills, overlapping detections and low-confidence surfaces.
- Set a tolerance with the estimator before acceptance; this project does not claim a certified measurement accuracy. Record maximum dimension error and total area error per room.
- Verify baseboard deductions use openings at floor level; windows above floor must not reduce baseboard.
- Verify 2-foot and 4-foot flood-cut bands intersect openings correctly and cap at wall height.
- Verify missing floor polygons produce a warning rather than a guessed area. Ceiling quantities must remain labeled projected.
- Change room extents and height. Confirm plan dimensions, opening scaling and quantities update; review shared walls after resizing.
- Edit a captured opening's width, height, sill and offset; confirm deductions update. Invalid/negative inputs must not save.
- Save, close and reopen the project. Edits must persist, while original USDZ remains unchanged and is labeled accordingly.

## Reports and sharing

- Generate PDF/CSV for one room and a property with at least 20 rooms, long homeowner/address/room names and many openings.
- Inspect every PDF page for clipped text, labels, page breaks, quantities, room/group/level attribution and assumptions.
- Open CSV in Excel, verify units and quoted Unicode/comma/newline text. Formula-like homeowner names must be treated as text.
- Share through Files and a chosen mail application. Canceling sharing must not send anything. Confirm no automatic cloud uploads.
- Reconcile a room's on-screen values against PDF and CSV. Test edited and unedited plans separately.

## Approval record

No device results exist yet. Complete and record every relevant check, fix defects, then rerun the affected checks before using exported quantities on a real estimate.
