# General contracting update — December 9, 2026

This is the updated source handoff for Gary's friend. Keep GEDR LiDAR Sketch separate from GEDR Field Photos. No subscriptions, paid AI, backend, or automatic uploads were added. No purchases or cloud build runs were made for this update.

## Build status: native checks still required

Windows project generation/verification and `git diff --check` pass. The app now has nine Swift source files and eleven XCTest cases (five baseline cases plus six contractor cases). The new tests are written but NOT RUN. The earlier successful CI run applies only to the December 8 baseline, not this update.

The Windows desktop automation runtime failed to start with a missing-path error. GitHub Desktop sign-in did not provide credentials to command-line Git. Consequently the updated source was not pushed and native CI was not dispatched from this session. Gary can push the prepared local commit with GitHub Desktop; the source ZIP contains the same update without requiring GitHub access.

On your Mac, in the project root:

```sh
node scripts/verify.cjs
swift test
xcodebuild -project ios/GEDRLiDARSketch.xcodeproj -scheme GEDRLiDARSketch -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath DerivedData CODE_SIGNING_ALLOWED=NO build
xcodebuild -project ios/GEDRLiDARSketch.xcodeproj -scheme GEDRLiDARSketch -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath DerivedDataDevice CODE_SIGNING_ALLOWED=NO build
```

Fix any compile/runtime errors, then select your existing Apple signing team in Xcode. Confirm bundle identifier availability, the iPhone's actual OS/build and a compatible Xcode. Arrange your preferred authorized device install route; no account passwords need to be shared. The reported phone is an iPhone 12 Pro running iOS 27.0.1, not yet independently confirmed.

## What's new and where to find it

1. Project → Add Manual Room: dimensions and level create an independent manual room. It never attempts a RoomPlan merge.
2. Room → Contractor Workspace: fixture/appliance inventory; supported new scans populate this from `CapturedRoom.objects`. Doors/windows/passages remain wall openings. Storage is labeled a cabinet candidate. Detection is approximate and may miss or misclassify items; brands, models, cabinet types and fabrication details require manual entry.
3. Workspace → Edit footprint corners: coordinate entry and draggable handles, Apply corners, midpoint insertion and corner removal. Requires one simple floor loop with matched wall edges. Splits refuse to cross openings; corner removal requires clear adjacent walls. Opening widths/offsets scale; fixtures do not move automatically. Save commits the result; Cancel discards it. This is not a CAD constraint solver or room-splitting tool.
4. Workspace → current plan 3D: schematic updated walls, colored opening markers and fixture boxes. Original USDZ remains unchanged. Openings are not actual mesh holes and fixture vertical placement is schematic at floor level.
5. Workspace → field verification: named manual sign-off/date and tape/laser notes. Geometry edits clear verification. It is not a certified accuracy claim.
6. Workspace → materials: waste %, sheet area, paint coverage/coats, selected-wall insulation and custom-height cuts. Empty wall selection gives zero selected-wall quantities. Cuts clip to wall height and deduct overlapping openings once. Drywall includes net walls plus projected ceiling; paint is walls only. Insulation assumes the user chooses the applicable walls. These are area allowances, not layouts or purchase lists.
7. Workspace → records: scope, condition, damage, manual moisture readings, measurements and photos, with optional coordinate markers. F labels identify fixtures and N labels identify records within each room. Import images using Apple's Photos picker; take new photos with Camera first. Images are resized to at most 1600 pixels and re-encoded to JPEG. No dedicated audio recorder, direct camera screen, photo annotation tools or automatic moisture sensing.
8. Workspace → estimates: quantities, units, material/labor rates and USD subtotal. Adding takeoffs copies a snapshot: later geometry edits do not update estimate lines. Delete duplicates and choose relevant rows before pricing. Tax, overhead/profit and price databases are not included.
9. Project details → company text heading and scope; reports now include allowances, inventory, field records/photos and estimates. No logo image or customer-signature capture yet.
10. Share Full Project Backup → JSON file containing project, photos and original raw captures/USDZ/world map files. Restore from project list adds a new project with '(restored)' and a fresh project UUID. It does not replace the original. Unknown versions, unsafe names, missing native capture files and malformed data are rejected. Encoded limit 200 MB, capture files 150 MB. Large photo collections may be slow because the current store is atomic JSON on the main actor; test representative workloads before deployment.

## Acceptance tests on a physical iPhone

Complete the original [DEVICE-VALIDATION.md](DEVICE-VALIDATION.md), plus:

- Upgrade a baseline project: rooms, openings and original models survive with missing optional contractor fields. Scans already marked edited may need manual inventory entry; this update does not retroactively re-extract every old raw capture.
- Capture kitchen and bathroom fixtures: compare cabinets/storage, appliances, sinks and openings against the actual room; review confidence, bounding dimensions and missing detections. Correct/add/delete inventory, save, relaunch, and verify persistence.
- Create a 12 × 10 × 8 ft room; add a 3 × 7 ft door on a 12 ft wall. With 10% waste: floor = 132 sq ft, net walls allowance = 364.1 sq ft, 32 sq ft drywall = 16 sheets, paint at 350 sq ft/gal and two coats = 3 gallons. Select only that wall with a 3 ft cut: cut area = 27 sq ft. Empty selection must give zero. Do not confuse allowance figures with base measurements.
- Insert two corners, create a concave footprint, drag and enter exact coordinates, apply and save. Reject self-crossing footprints. Verify wall heights/openings and quantities after inserting/removing corners. Confirm Cancel discards edits and verification clears after geometry changes.
- Test opening creation/deletion, photos from different formats/orientations, canceled imports, large images, marker coordinates, field reading dates/units and negative/invalid prices. No silent save failure.
- Compare 2D, current schematic 3D and original USDZ. Confirm all distinctions are clear to an estimator. Test long fixture labels and repeated room labels.
- Generate reports with long/multiline scope, many fixtures, notes/photos and estimate lines. Inspect EVERY PDF page for clipping and cross-check values against the app. Open CSV in Excel with formula-like names and Unicode. Photos belong in PDF/backup, not in CSV.
- Export backup to Files; restore twice, confirming two new projects and no overwrite. Verify all rooms, inventory, photos, notes, rates, model references and raw-room merge availability. Reject malformed/unsupported/missing-file backups. Confirm a failed restore leaves the original untouched.
- Use airplane mode for the app flows above. Existing native scanning, editing, calculations and local saves should work without a backend. Photos stored only in iCloud may require downloading first; iOS dictation availability is controlled by device settings.

Record Xcode, iOS build, revision, device and results. Do not rely on quantities for a job until actual scan accuracy and these workflows have passed.
