# GM3TNA — Phase 2 implementation notes

## Scope
- Flutter source retained from the Phase 1 working copy.
- Server working copy: `GM3TNA-SERVER-WORK/FINAL/SERVER`.
- No production server, live database, GitHub main branch, or signing key was changed.

## Implemented in this phase
1. `support_auth.js`: removed the source-controlled fallback support password. If `ROOH_SUPPORT_CODE` is not configured, shared-code support authentication is disabled.
2. `server.js`: the shared support code now accepts only the `support` login alias. The `owner` alias is rejected and must use its own independent account/authentication path.
3. Added `global_owner_policy.js` as a rank-independent delegation policy. Thaer alone can create a global Owner; Owner actions are capability-gated; support-account creation requires explicit capability and cannot delegate capabilities the creator does not possess.
4. Added Node tests for support-code behavior and global Owner delegation rules.

## Verification
- `node --check server.js`: passed.
- `node --check global_owner_policy.js`: passed.
- `node --test test/*.test.js`: 5 tests passed, 0 failed.

## Still outstanding — not represented as completed
- Wire global Owner records into persistent account storage, login sessions, panel APIs, UI, and audit logs.
- Implement per-support permission assignment and enforce it on every relevant HTTP and WebSocket action.
- Complete the camera, microphone, reserved-name, registered profile upload, and royal profile regressions.
- Complete audit events for owner/support actions and user sessions.
- Implement separate Web/Android ban policy end-to-end.
- Run Flutter analyze/tests and build/install APK on a real Android device.

## Operational note
The server operator must configure `ROOH_SUPPORT_CODE` securely before using shared-code support login. Do not paste the secret into chat or commit it to source control.
