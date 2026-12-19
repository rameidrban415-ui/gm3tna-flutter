const terminalJoinErrorCodes = <String>{
  'name_reserved',
  'name_taken',
  'full',
  'bad_login',
  'bad_registered',
  'registered_name_required',
  'bad_permission',
  'account_locked',
  'account_expired',
  'login_locked',
  'owner_locked',
  'panel_only',
  'room_expired',
  'room_not_started',
  'room_closed',
  'gate_rejected',
  'no-room',
  'server_banned',
  'room_banned',
  'program_lockdown',
  'web_members_only',
  'bad_device',
  'clone_blocked',
  'emulator_blocked',
  // 6.59.85: نافذة/تبويب ثاني بنفس الجهاز وهو داخل غرفة ثانية.
  'multi_room',
};

bool isTerminalJoinErrorCode(String code) =>
    terminalJoinErrorCodes.contains(code.trim().toLowerCase());

bool isBanJoinErrorCode(String code) => const <String>{
  'server_banned',
  'room_banned',
}.contains(code.trim().toLowerCase());

bool isRegisteredCredentialJoinError(String code) => const <String>{
  'bad_registered',
  'registered_name_required',
  'bad_permission',
}.contains(code.trim().toLowerCase());
