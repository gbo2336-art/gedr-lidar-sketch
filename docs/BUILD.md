# Build and install from Windows

## Current state

The local folder contains a real native Swift project, not an Expo Go app. Node is used only to generate/verify project metadata. The EAS owner is configured as `gedrestimators-team`; this name is user-provided and account access has not been checked. No EAS project ID or Apple team ID has been invented. The proposed distinct bundle ID is `com.gedrestimators.lidarsketch`; ownership/availability must be checked before registration.

You answered option 3 (No) when asked about an existing Apple Developer membership. Do not buy a membership merely to compile the app. First run unsigned checks on a Mac or an existing permitted macOS CI account.

## Route A — macOS compilation first

Use a Mac with Xcode and the iOS SDK installed. It may be a borrowed Mac; purchasing one is unnecessary for this step.

```sh
xcodebuild -version
node scripts/verify.cjs
swift test
xcodebuild -project ios/GEDRLiDARSketch.xcodeproj -scheme GEDRLiDARSketch -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath DerivedData CODE_SIGNING_ALLOWED=NO build
xcodebuild -project ios/GEDRLiDARSketch.xcodeproj -scheme GEDRLiDARSketch -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath DerivedDataDevice CODE_SIGNING_ALLOWED=NO build
```

These commands verify compilation and core tests. Unsigned device products cannot be installed on an iPhone. Fix actual compiler errors and repeat relevant checks before signing. SDK/compiler compatibility has not been tested here.

The included `.github/workflows/ios.yml` runs these checks manually on `macos-latest`. Put the project at the root of its own private GitHub repository, then use Actions → Native iOS checks → Run workflow. The workflow has no push or pull-request trigger, signing secrets, upload step, or publishing step. Verify the account's included CI allowance before running; macOS runners can consume billable minutes. No repository or CI run has been created in this session.

## Route B — EAS cloud builds for the native project

[Expo's build documentation](https://docs.expo.dev/build/introduction/) supports native projects. [Expo's native Swift reference](https://github.com/expo/skills/blob/main/plugins/expo/skills/eas-app-stores/references/native-ios.md) documents a native `ios/` project, minimal package/app configuration, shared scheme and empty Podfile adapter without adding React Native. This project follows that layout. It has **not** yet been built through EAS.

Once you choose this route and confirm an included build allowance, run from this app's directory on Windows:

```powershell
npx eas-cli@latest login
npx eas-cli@latest whoami
npx eas-cli@latest init
```

Sign in privately. Select `gedrestimators-team` and create a **new GEDR LiDAR Sketch** project. Never select GEDR Field Photos. `init` should add the new UUID at `expo.extra.eas.projectId` in `app.json`; verify the displayed owner/name first. Do not run `expo prebuild --clean`, which would replace native project structure.

After account allowance is confirmed:

```powershell
npx eas-cli@latest build --platform ios --profile simulator
```

A simulator build tests the native build pipeline without device signing, but it cannot scan or run on your iPhone. Inspect the build logs and keep the build ID/source revision. Select an explicit supported EAS Xcode image if the default SDK does not support the required device/OS combination; check the [current image list](https://docs.expo.dev/build-reference/infrastructure/).

## Actual iPhone installation — user action required

For EAS internal distribution, Apple ad hoc signing requires the appropriate developer program/team, a registered device, distribution certificate and provisioning profile. [Expo internal distribution](https://docs.expo.dev/build/internal-distribution/) explains the flow. Without an existing membership, this route needs a purchase decision; none is authorized or made here.

If you can access a Mac, Apple's free personal development signing may allow direct Xcode testing on your own phone, subject to Apple's restrictions and periodic re-signing. It is not a Windows/EAS distribution substitute. See [Apple account and membership information](https://developer.apple.com/help/account/basics/about-your-developer-account).

Only after the signing route is chosen:

1. Confirm Settings → General → About on the iPhone 12 Pro, including iOS version/build. Enable Developer Mode if the chosen installation method requires it.
2. Authenticate directly with Apple/Expo; never paste passwords, signing certificates or recovery codes into chat.
3. For EAS ad hoc distribution, register the phone using `npx eas-cli@latest device:create`, configure credentials for the new bundle ID, and build with `npx eas-cli@latest build --platform ios --profile device`.
4. Install the resulting signed build on the registered phone. Grant Camera access.
5. Complete [DEVICE-VALIDATION.md](DEVICE-VALIDATION.md). Record the exact build ID, OS version, device model, and observed failures.

There is no App Store submission or automatic release configuration. No ESX capability is present.

## Sources and investigation date

Reviewed December 8, 2026: [Apple multi-room scanning](https://developer.apple.com/documentation/roomplan/scanning-the-rooms-of-a-single-structure), [StructureBuilder](https://developer.apple.com/documentation/roomplan/structurebuilder), [floor/surface polygons](https://developer.apple.com/documentation/roomplan/capturedroom/surface/polygoncorners), and the Expo/Apple sources linked above. External support describes a feasible path, not proof that this particular app compiles.
