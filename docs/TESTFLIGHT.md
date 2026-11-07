# TestFlight Distribution

Tandem is prepared for TestFlight and an App Store-signed IPA was exported in this workspace, but the build has **not** been uploaded, reviewed, or published. Completing the upload requires an App Store Connect app record and your authenticated Apple account. The local/TESTFLIGHT build also needs a publicly reachable HTTPS/WSS backend before testers can create rooms.

Current signing status for this workspace:

- Team: `SQ6Q7KU8F5` (Caleb Brown, Individual).
- iOS app: `com.calebbrown.tandem`.
- Broadcast extension: `com.calebbrown.tandem.broadcast`.
- App Group: `group.com.calebbrown.tandem` (registered automatically by Xcode automatic signing).
- A development build was installed successfully on the connected iPhone (iOS 27.2). Launch requires the phone to be unlocked.
- An App Store archive and a distribution-signed IPA were produced successfully with Xcode's cloud-managed Apple Distribution certificate:
  - `dist/Tandem-0.1.0-iOS.ipa`
  - SHA-256 in `dist/Tandem-0.1.0-iOS.ipa.sha256`.

## 1. Apple Developer prerequisites

- Active Apple Developer Program membership.
- Team ID `SQ6Q7KU8F5` (already set in `project.yml`).
- App Group `group.com.calebbrown.tandem`. Xcode automatic signing registered it for this team; if another team/account is used, create it manually and assign it to both App IDs.
- App IDs:

| Target | Bundle ID | Capabilities |
| --- | --- | --- |
| iOS app | `com.calebbrown.tandem` | App Groups |
| iOS broadcast extension | `com.calebbrown.tandem.broadcast` | App Groups |
| macOS app | `com.tandem.mac` | App Sandbox, network client + server, audio input, hardened runtime |

If you use different identifiers, update:

- `apps/apple/project.yml`
- `apps/apple/iOS/Info.plist`/`Info-Debug.plist` (`RTCAppGroupIdentifier`, `RTCScreenSharingExtension`, URL scheme)
- `apps/apple/iOS/BroadcastExtension/Info.plist`/`Info-Debug.plist`
- both `.entitlements` files
- `Server`/app settings documentation if you also change the client/backend contract.

The extension bundle ID must be the iOS app bundle ID + `.broadcast`, and both iOS targets must share the same app group unless you override the RTC keys consistently.

## 2. Signing in Xcode

1. Open `apps/apple/Tandem.xcodeproj`.
2. Project → target `TandemiOS` → Signing & Capabilities → select Team, enable Automatically manage signing.
3. Repeat for `TandemBroadcast` and `TandemMac`.
4. Confirm App Groups is present on `TandemiOS` and `TandemBroadcast` with `group.com.calebbrown.tandem`.
5. Confirm the broadcast extension is embedded in the iOS app (Build Phases → Embed App Extensions; XcodeGen already emits it).
6. Connect physical devices and verify a Debug run before archiving.

## 3. App Store Connect records

Create two app records:

- iOS app: platform iOS, bundle ID `com.calebbrown.tandem`.
- macOS app: platform macOS, bundle ID `com.tandem.mac`.

Create the iOS record with bundle ID `com.calebbrown.tandem` before uploading. Use a consistent SKU and Spanish as the primary language. Fill in the required name/description/category/privacy fields. For review notes, explain:

- Tandem is a private, invite-code-only watch-party screen-sharing app.
- Screen and audio capture start only after explicit user action and system permission.
- Optional voice microphones are user-controlled; no microphone is activated silently.
- No accounts, no recording, no analytics/tracking.
- DRM-protected content may not be captured; the app does not circumvent protections.
- The broadcast upload extension is used on iOS versions before 27; iOS 27+ uses the system ScreenCaptureKit picker.

## 4. Versioning

`project.yml` sets:

```yaml
MARKETING_VERSION: "0.1.0"
CURRENT_PROJECT_VERSION: "1"
```

Both are injected into the app and extension Info.plists. Increment `CURRENT_PROJECT_VERSION` for every upload; keep the app and extension versions in sync. Use matching marketing versions for iOS and macOS releases.

## 5. Archive and upload: iOS

Recommended: Xcode → Product → Destination → Any iOS Device (arm64) → Product → Archive → Organizer → Distribute App → App Store Connect → Upload.

CLI equivalent:

```bash
cd apps/apple
xcodebuild -project Tandem.xcodeproj \
  -scheme TandemiOS \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath build/Tandem-iOS.xcarchive \
  -allowProvisioningUpdates \
  archive

xcodebuild -exportArchive \
  -archivePath build/Tandem-iOS.xcarchive \
  -exportPath build/Tandem-iOS-export \
  -exportOptionsPlist ExportOptions.plist \
  -allowProvisioningUpdates
```

Create `ExportOptions.plist` locally (do not commit team secrets):

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>teamID</key><string>SQ6Q7KU8F5</string>
  <key>signingStyle</key><string>automatic</string>
  <key>uploadSymbols</key><true/>
</dict>
</plist>
```

If your Xcode/export tooling names the method differently (`app-store` in older versions), use the value accepted by your Xcode. Upload via Organizer or Transporter. App Store Connect processing can take several minutes; check for missing-extension, app-group, or privacy-manifest errors in the upload email.

The exported IPA in `dist/` is already distribution-signed with `beta-reports-active`. Drag it into Transporter after creating the App Store Connect record, or upload from Xcode Organizer.

## 6. Archive and upload: macOS

1. Destination: My Mac (or Any Mac) → Product → Archive.
2. Organizer → Distribute App → App Store Connect → Upload.
3. The macOS app record must already exist and the bundle ID must match.
4. Confirm hardened runtime and the sandbox entitlements are present. Confirm network client, network server, and audio input entitlements are allowed for your distribution profile.
5. Screen Recording remains a user TCC permission. TestFlight builds still show the macOS permission prompt; users must grant it and may need to restart the app.

No separate notarization step is required for App Store/TestFlight distribution; Xcode handles distribution signing. Direct (non-App Store) distribution would require Developer ID signing and notarization instead.

## 7. TestFlight configuration

1. Wait for build processing; resolve any warnings/errors.
2. Answer export compliance. The project sets `ITSAppUsesNonExemptEncryption = NO`; verify this with your legal/compliance owner. WebRTC's standard encryption is generally exempt, but the final answer is your responsibility.
3. Complete Test Information: contact, review notes, demo instructions.
4. Add internal testers (team) first. Install from TestFlight on a physical iPhone and Mac.
5. TestFlight builds are Release builds and only allow HTTPS/WSS outside local networking. The Release Info.plist now defaults to `https://tandem.browncorps.com`; the API must be reachable there and LiveKit must return `wss://tandem.browncorps.com/livekit`. A LAN `http://192.168.x.x` URL will not work in TestFlight. See `docs/DEPLOYMENT.md` for the Apache/Cloudflare setup.
6. Run the manual matrix in `docs/TEST_MATRIX.md`. Do not mark physical tests as passed if they were not actually run.
6. Add external testers only after internal validation; external builds may require Beta App Review.
7. For a public or external build, review screen-capture/microphone privacy disclosures and the invite-code-only access model.

## 8. Critical TestFlight checks

- The broadcast extension is embedded and signed with the same team and app group.
- App and extension `CFBundleVersion` match.
- The app can reach a production HTTPS API and WSS LiveKit URL. The Release build does not allow arbitrary HTTP.
- `NSMicrophoneUsageDescription`, `NSScreenCaptureUsageDescription`, and local-network usage text are present.
- Privacy manifest is included (`PrivacyInfo.xcprivacy`).
- No Debug-only ATS exception is shipped: Release uses `Info.plist`, not `Info-Debug.plist`.
- App icon is present. The checked-in icon is a generated placeholder; replace it with final brand artwork before external distribution.
- Mac: Screen Recording works after granting TCC permission; the app is sandboxed.
- iOS: ScreenCaptureKit picker on iOS 27+; ReplayKit broadcast fallback works on 17–26.
- Room end/kick and Leave cleanly release microphone, screen capture, and LiveKit tracks.

## 9. Signing troubleshooting

- **“No profiles for … were found”**: create the App ID and App Group in the Developer portal, then let Xcode automatic signing refresh.
- **Extension invalid**: verify its bundle ID is `<app>.broadcast`, it is embedded, and both Info plists agree on `RTCAppGroupIdentifier`. Regenerate the project with XcodeGen if targets were added by hand.
- **App Group entitlement mismatch**: ensure both iOS targets include the same group and the provisioning profiles include it.
- **Upload rejected for privacy manifest**: ensure `PrivacyInfo.xcprivacy` is copied into the app bundle; re-archive after adding it.
- **macOS archive works but install fails**: check team, entitlements, hardened runtime, and that the Mac is registered for development (or use TestFlight distribution).
- **TestFlight screen capture is black**: that can be DRM/content protection, not a signing issue. See `docs/TROUBLESHOOTING.md`.
