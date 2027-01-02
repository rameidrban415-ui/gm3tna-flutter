# Independent room colors (Windows / Android)

- Android continues to use the existing `settings.roomColors` map.
- Windows reads only `settings.windowsRoomColors` (frame, bar, uiText, chat, chatText, composer, composerText).
- Existing rooms automatically receive the branded Windows defaults. Android colors are not migrated or changed.
- The existing authenticated room-settings permission gates both maps. Partial updates preserve fields and the other platform.
- Personal message colors, profile/rank colors, and audio are not overwritten by this change.

## Test candidate only
Run from the repository, pointing at a verified copy of the current server source:
```sh
python3 server-patches/patch-room-colors.py /path/to/server.copy.js /path/to/server.colors.candidate.js
node --check /path/to/server.colors.candidate.js
node server-patches/test-room-colors.js /path/to/server.colors.candidate.js
flutter test test/room_platform_colors_test.dart
```
The patch utility refuses an existing output path and never modifies the input. It checks exact anchors; if the active server has diverged, review manually rather than bypassing the checks. This is not a deployment script.

Run the full existing regressions on an isolated server with a separate data directory, then install signed Android and Windows test builds. In two rooms, change each platform in the control panel from both clients, reconnect both clients and restart the test server; verify persisted colors, permission denial, default message text, personal colors, and frame/composer contrast. Verify the previous royal-entry and audio changes as well. Back up the live server code and state and keep a rollback copy before any approved deployment. Deploy compatible server before the updated clients; do not replace live code from an old source copy.
