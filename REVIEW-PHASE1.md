# GM3TNA Flutter — Phase 1 review

## Working-copy scope
- Source baseline: `GM3TNA.zip` → `FINAL/FLUTTER`
- Working copy: `GM3TNA-FLUTTER-WORK`
- Server review copy: `GM3TNA-SERVER-WORK/FINAL/SERVER`
- No live server, production branch, signing key, or deployment configuration was changed.

## Confirmed findings
1. The Flutter source contains a camera switch action in `lib/camera.dart` and a UI control in `lib/camera_view.dart`. The controller serializes switch requests and treats the returned boolean as the resulting front/back state. A real-device test is still required to confirm plugin/device behavior.
2. The server currently uses `owner` as the room-owner rank (`RANK.owner = 6`), while `support = 8`, `root = 7`, and `app = 9`. This does not yet implement the requested separate global Owner role between Thaer and support.
3. The registered profile image flow uploads media over HTTP, then sends the upload ID over the room socket. The server consumes the upload once, validates registered identity, validates image bytes, stores a new server-issued image path, and broadcasts the roster. The remaining failure needs a reproducible device/server trace; no unsupported diagnosis is assumed.
4. The server package's `npm test` currently discovers zero Node tests. Flutter has 44 test files, but the current container has no Flutter or Dart executable, so those tests could not be run here.
5. The server's role and room-permission implementation is intertwined with login, room account creation, panel sessions, bans, audit logs, and rank refresh. The requested global Owner role requires a coordinated server-side migration and corresponding Flutter UI changes; changing a rank constant alone would be unsafe.

## Build verification workflow added
`.github/workflows/flutter-apk-check.yml` runs on demand or relevant source changes. It resolves Flutter packages, runs `flutter analyze`, runs `flutter test`, builds a debug APK, and uploads the APK as a workflow artifact. This workflow has not yet been executed against a GitHub repository.

## Not yet completed
- Global Owner role and strict delegation limits.
- Support permission editor and enforcement parity between panel and room socket handlers.
- Camera switching and Android microphone/device regression verification.
- Name reservation / room identity regression verification.
- Registered profile image and gallery upload regression verification.
- Royal profile 20-second image/GIF, 3D background selection, entry animation, and camera capture/send flow.
- Complete audit coverage for Owner/support/user sessions and room duration.
- Separate Web and Android server-ban policy.
- Signed release APK.

## Safety of this review
All work is isolated in this working copy. No production service has been restarted and no production data has been edited.
