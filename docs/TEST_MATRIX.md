# Test Matrix

Status values: **PASS (automated)**, **PASS (local build/smoke)**, **NOT RUN (physical)**, **BLOCKED (environment)**.

## Automated verification performed in this workspace

| Check | Command | Status |
| --- | --- | --- |
| Server typecheck | `cd server && npm run typecheck` | PASS (automated) |
| Server unit/integration tests (18 tests) | `cd server && npm test` | PASS (automated) |
| Swift logic tests (4 tests) | `cd apps/apple && xcodebuild -project Tandem.xcodeproj -scheme TandemTests -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test` | PASS (automated) |
| iOS Debug simulator build | `xcodebuild -project Tandem.xcodeproj -scheme TandemiOS -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 18 Pro,OS=27.2' CODE_SIGNING_ALLOWED=NO build` | PASS (local build/smoke) |
| iOS Release device build | same, `-configuration Release -destination 'generic/platform=iOS'` | PASS (local build/smoke) |
| iOS device signing/build and install | `xcodebuild ... -destination 'platform=iOS,id=00008150-001C24993A41401C' -allowProvisioningUpdates` + `devicectl install` | PASS (physical install; launch blocked by locked phone) |
| iOS App Store archive/export | `xcodebuild archive` + `-exportArchive` (`app-store-connect`) | PASS (distribution-signed IPA exported) |
| macOS Debug build | `xcodebuild -project Tandem.xcodeproj -scheme TandemMac -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build` | PASS (local build/smoke) |
| macOS Release build | same, `-configuration Release -destination 'generic/platform=macOS'` | PASS (local build/smoke) |
| Docker API/Redis/LiveKit health | `curl http://127.0.0.1:8080/api/health` | PASS (local smoke) |
| Create room / join room / viewer token / roster | curl + server tests + Mac viewer LiveKit connection | PASS (local smoke) |
| iOS simulator UI: Home, create/join, room viewer state, share introduction | simulator screenshots | PASS (visual smoke) |
| MockUI: host room creation and source-permission gate | macOS app + server logs | PASS (visual smoke) |
| Actual screen capture, system audio, two-way voice, ReplayKit broadcast, TestFlight install | physical devices required | NOT RUN (physical) |
| TestFlight upload/review | App Store Connect app record + authenticated upload required | NOT RUN (blocked) |

Physical tests below must be executed with real devices before claiming MVP acceptance. Do not mark them passed from a simulator.

## Test 1 — Mac → iPhone

Preconditions: Mac and iPhone on different networks (Mac Wi‑Fi, iPhone cellular); deployed HTTPS/WSS backend; macOS Screen Recording and iOS permissions available.

Steps:
1. Create a room on the Mac and choose **Transmitir**.
2. Grant Screen Recording, pick a Safari/Chrome window, play a compatible video with audio.
3. Join from the iPhone with the invite code.
4. Verify video, compatible system audio, latency, chat, volume/mute, participant count.
5. Disable Wi‑Fi/re-enable/change network; observe reconnect.
6. Stop sharing; verify the viewer returns to waiting, capture stops, microphone is released.
7. End the room on the Mac; verify both clients return to Home and the room is destroyed.

Expected: live video and compatible audio; quick reconnect; no lingering capture/mic; clear errors if a source closes. Status: **NOT RUN (physical)**.

## Test 2 — iPhone → Mac

Preconditions: iPhone on cellular, Mac on another network, iOS 27+ or a device supporting the broadcast extension.

Steps:
1. Create a room on iPhone as host.
2. iOS 27+: use the system picker; older iOS: start the ReplayKit broadcast from the prompt.
3. Switch to Safari, play compatible content.
4. Join from the Mac.
5. Verify video/audio, backgrounding behavior, stopping the broadcast, and room end.
6. Swipe/close/reopen apps; verify clear states and cleanup.

Expected: screen share continues as OS policy allows; audio only when available; stopping from Control Center/UI is reflected; errors are explicit. Status: **NOT RUN (physical)**.

## Test 3 — iPhone → iPhone

Steps:
1. Create a room on iPhone A.
2. Join from iPhone B.
3. Share screen/content; rotate orientation; use chat.
4. Stop/restart sharing; leave/end; verify cleanup.

Expected: same behavior as Mac viewer; no stale sessions; proper room full/ended errors. Status: **NOT RUN (physical)**.

## Test 4 — Failure and recovery

| Scenario | Expected | Status |
| --- | --- | --- |
| Disable Wi‑Fi, then re-enable | Reconnecting overlay, automatic recovery | NOT RUN (physical) |
| Switch Wi‑Fi → cellular | Reconnect without app crash | NOT RUN (physical) |
| Lock the phone / background the app | OS policy applies; clear state, no silent capture | NOT RUN (physical) |
| System interrupts capture picker | Cancellation notice, microphone released | NOT RUN (physical) |
| Close the shared browser window | Source capture stops/rebuilds or clear error | NOT RUN (physical) |
| Close the app | Room ends or expires; no orphan on device | NOT RUN (physical) |
| LiveKit/API restart | Viewer reconnects or clear room-ended/error state | NOT RUN (physical) |
| Token expires after very long session | Full reconnect requires new session; explicit error | NOT RUN (physical) |
| Host ends room | Viewer sees room-ended overlay; return Home | NOT RUN (physical) |
| Host kicks viewer | Viewer removed; session revoked; host roster updates | NOT RUN (physical) |
| Two-device cap | Third join returns “sala completa” | PASS (server test), viewer UI NOT RUN |
| Invalid/expired invite code | Generic not-found/code error, rate limiting | PASS (server test), UI smoke |
| Two-way voice | Host and viewer can enable mic independently; system audio continues; mic off unmutes/publishes correctly | NOT RUN (physical) |
| DRM content | Black frame or no audio; no bypass | NOT RUN (physical) |
| No microphone permission with system audio on | Video continues; explicit audio limitation notice | NOT RUN (physical) |

## Release readiness checklist

- [x] Server tests, typecheck, Docker health.
- [x] Swift logic tests.
- [x] macOS/iOS Debug and Release builds.
- [x] UI smoke on iOS simulator and macOS app.
- [ ] Physical Mac → iPhone capture/audio.
- [ ] Physical iPhone → Mac/iPhone capture/audio.
- [ ] Two-way microphone voice between Mac and iPhone, including echo/headphone behavior.
- [ ] ReplayKit broadcast extension on a physical pre-iOS 27 device.
- [ ] TestFlight iOS/macOS upload and installation.
- [ ] Final app icon and privacy/review materials.
- [ ] Production deployment on a public host with real DNS/TLS.
