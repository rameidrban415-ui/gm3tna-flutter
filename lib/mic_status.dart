String micStatusText({
  required String mode,
  required int activeMicCount,
  required String holderId,
  required String holderName,
  required String selfDeviceId,
  required int secondsLeft,
  List<String> activeNames = const [],
  List<String> queueNames = const [],
}) {
  final active = activeNames
      .map((name) => name.trim())
      .where((name) => name.isNotEmpty)
      .toList();
  final queue = queueNames
      .map((name) => name.trim())
      .where((name) => name.isNotEmpty)
      .toList();
  final queueText = queue.isEmpty ? '' : ' · الدور: ${queue.first}';
  if (activeMicCount <= 0) {
    return queue.isEmpty ? '' : '⏳ انتظار: ${queue.first}';
  }
  if (activeMicCount > 1) {
    return '🎙️ المايك مشترك$queueText';
  }

  final name = holderId == selfDeviceId
      ? 'أنت'
      : (holderName.trim().isNotEmpty
            ? holderName.trim()
            : active.isNotEmpty
            ? active.first
            : 'عضو');
  if (mode == 'timed') {
    return '🎙️ $name · ${formatMicDuration(secondsLeft)}$queueText';
  }
  if (mode == 'open') return '🎙️ $name · وقت مفتوح$queueText';
  return '🎙️ $name$queueText';
}

String formatMicDuration(int seconds) {
  final safeSeconds = seconds < 0 ? 0 : seconds;
  final minutes = (safeSeconds ~/ 60).toString().padLeft(2, '0');
  final remaining = (safeSeconds % 60).toString().padLeft(2, '0');
  return '$minutes:$remaining';
}

const String kMicFreeTitle = 'Mic Free';

class MicStatusDisplay {
  const MicStatusDisplay({required this.title, required this.subtitle});

  final String title;
  final String subtitle;
}

/// عنوان بطاقة المايك وسطرها الثاني؛ لا يخلط بين كتم السماع وحالة الصعود.
MicStatusDisplay micStatusDisplay({
  required String mode,
  required int activeMicCount,
  required String holderId,
  required String holderName,
  required String selfDeviceId,
  required int secondsLeft,
  List<String> activeNames = const [],
  List<String> queueNames = const [],
  bool unlimited = false,
}) {
  final active = activeNames
      .map((name) => name.trim())
      .where((name) => name.isNotEmpty)
      .toList();
  final queue = queueNames
      .map((name) => name.trim())
      .where((name) => name.isNotEmpty)
      .toList();
  // وقت مفتوح: ماكو عدّاد — قبل كان يطلع «00:00».
  if (unlimited) mode = 'open';

  if (activeMicCount > 1) {
    return MicStatusDisplay(
      title: 'المايك مشترك',
      subtitle: mode == 'timed' ? formatMicDuration(secondsLeft) : 'وقت مفتوح',
    );
  }
  if (activeMicCount == 1) {
    final holder = holderName.trim();
    final name = holderId == selfDeviceId
        ? (active.isNotEmpty ? active.first : holder)
        : (holder.isNotEmpty
              ? holder
              : (active.isNotEmpty ? active.first : ''));
    return MicStatusDisplay(
      title: name.isEmpty ? 'عضو' : name,
      subtitle: mode == 'timed' ? formatMicDuration(secondsLeft) : 'وقت مفتوح',
    );
  }
  if (mode == 'timed' && queue.isNotEmpty) {
    return MicStatusDisplay(title: 'بانتظار المايك', subtitle: queue.first);
  }
  // مثل المرجع: «Mic Free» بدون عدّاد عندما لا يوجد متحدث.
  return const MicStatusDisplay(title: kMicFreeTitle, subtitle: '');
}

bool hasTimedMicPermission({
  required String selfDeviceId,
  required String holderId,
  required Iterable<String> sharedIds,
}) =>
    selfDeviceId.isNotEmpty &&
    (selfDeviceId == holderId || sharedIds.contains(selfDeviceId));

bool shouldAutoStartTimedMic({
  required String selfDeviceId,
  required String holderId,
  required Iterable<String> sharedIds,
  required bool wasAllowed,
  required bool micOn,
  required bool stopped,
}) =>
    !wasAllowed &&
    !micOn &&
    !stopped &&
    hasTimedMicPermission(
      selfDeviceId: selfDeviceId,
      holderId: holderId,
      sharedIds: sharedIds,
    );

bool shouldForceOffTimedMic({
  required String selfDeviceId,
  required String holderId,
  required Iterable<String> sharedIds,
  required bool micOn,
}) =>
    micOn &&
    !hasTimedMicPermission(
      selfDeviceId: selfDeviceId,
      holderId: holderId,
      sharedIds: sharedIds,
    );

bool memberHasActiveMic({
  required String mode,
  required String deviceId,
  required bool muted,
  required bool stopped,
  required String holderId,
  required Iterable<String> sharedIds,
}) {
  if (deviceId.isEmpty || muted || stopped) return false;
  if (mode == 'open') return true;
  if (mode != 'timed') return false;
  return deviceId == holderId || sharedIds.contains(deviceId);
}

/// Shared production predicate for general and private chat.
bool memberIsCurrentlyOnMic({
  required String mode,
  required String deviceId,
  required bool muted,
  required bool stopped,
  required bool speaking,
  required String holderId,
  required Iterable<String> sharedIds,
}) {
  // A mic badge means the microphone is open, not that speech is detected.
  if (mode == 'open') return deviceId.isNotEmpty && !muted && !stopped;
  return memberHasActiveMic(
    mode: mode,
    deviceId: deviceId,
    muted: muted,
    stopped: stopped,
    holderId: holderId,
    sharedIds: sharedIds,
  );
}
