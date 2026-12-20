const String registeredProfileRoyal = 'royal';
const String registeredProfileProtected = 'protected';
const int registeredBackgroundCount = 100;
const int registeredProfileImageMaxBytes = 2 * 1024 * 1024;
const List<String> registeredSocialStatuses = <String>[
  'غير محدد',
  'أعزب',
  'مرتبط',
  'متزوج',
  'مطلق',
  'أرمل',
];

String normalizeRegisteredProfileDisplayText(Object? value) {
  final text = value?.toString().trim() ?? '';
  if (text.isEmpty ||
      const {'undefined', 'null', 'nan'}.contains(text.toLowerCase())) {
    return '';
  }
  return text;
}

String normalizeRegisteredProfileImagePath(Object? value) {
  final image = value?.toString().trim() ?? '';
  return RegExp(
    r'^/registered-profile-images/[a-f0-9]{32}\\.(?:jpg|gif|png|webp)$',
  ).hasMatch(image)
      ? image
      : '';
}
String registeredProfileImageUrl(Object? value, String serverBase) {
  final path = normalizeRegisteredProfileImagePath(value);
  final base = Uri.tryParse(serverBase.trim());
  if (path.isEmpty ||
      base == null ||
      !const {'http', 'https'}.contains(base.scheme) ||
      base.host.isEmpty) {
    return '';
  }
  return base.resolve(path).toString();
}

String normalizeRegisteredProfileGender(
  Object? value, {
  bool registered = true,
}) {
  if (!registered) return '';
  final gender = value?.toString().trim() ?? '';
  return const {'ذكر', 'أنثى', 'غير محدد'}.contains(gender)
      ? gender
      : 'غير محدد';
}

String normalizeRegisteredBirthday(Object? value, {bool registered = true}) {
  if (!registered) return '';
  final birthday = value?.toString().trim() ?? '';
  if (birthday.isEmpty) return '';
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(birthday);
  if (match == null) return '';
  final year = int.tryParse(match.group(1)!) ?? 0;
  final month = int.tryParse(match.group(2)!) ?? 0;
  final day = int.tryParse(match.group(3)!) ?? 0;
  final now = DateTime.now();
  if (year < 1900 || year > now.year) return '';
  final parsed = DateTime.utc(year, month, day);
  if (parsed.year != year ||
      parsed.month != month ||
      parsed.day != day ||
      parsed.isAfter(DateTime.utc(now.year, now.month, now.day))) {
    return '';
  }
  return birthday;
}

String formatRegisteredBirthday(Object? value) {
  final birthday = normalizeRegisteredBirthday(value);
  if (birthday.isEmpty) return '';
  final parts = birthday.split('-');
  return '${parts[2]}/${parts[1]}/${parts[0]}';
}

int? registeredProfileAge(Object? value, {DateTime? today}) {
  final birthday = normalizeRegisteredBirthday(value);
  if (birthday.isEmpty) return null;
  final parts = birthday.split('-').map(int.parse).toList();
  final now = today ?? DateTime.now();
  var age = now.year - parts[0];
  if (now.month < parts[1] || (now.month == parts[1] && now.day < parts[2])) {
    age--;
  }
  return age >= 0 ? age : null;
}

String normalizeRegisteredSocialStatus(
  Object? value, {
  bool registered = true,
}) {
  if (!registered) return '';
  final status = value?.toString().trim() ?? '';
  return registeredSocialStatuses.contains(status) ? status : 'غير محدد';
}

String normalizeRegisteredProfileType(Object? value, {bool registered = true}) {
  if (!registered) return '';
  final type = value?.toString().trim().toLowerCase() ?? '';
  if (type == 'premium') return type;
  return type == registeredProfileRoyal
      ? registeredProfileRoyal
      : registeredProfileProtected;
}

int normalizeRegisteredBackground(Object? value) {
  final number = value is num ? value.toInt() : int.tryParse('$value') ?? 0;
  return number >= 1 && number <= registeredBackgroundCount ? number : 0;
}

String? registeredProfileBadgeAsset(String type) => switch (type) {
  'premium' => 'assets/profile_icons/registered_royal.png',
  registeredProfileRoyal => 'assets/profile_icons/registered_royal.png',
  registeredProfileProtected => 'assets/profile_icons/registered_protected.png',
  _ => null,
};

String? registeredBackgroundAssetPath(Object? value) {
  final number = normalizeRegisteredBackground(value);
  if (number == 0) return null;
  return 'assets/royal_backgrounds/r$number.png';
}

bool showRegisteredAvatarInMemberList(String type) => hasRoyalCard(type);

bool hasRoyalCard(String? type) => type == registeredProfileRoyal || type == 'premium';
)
          .hasMatch(image)
      ? image
      : '';
}

String registeredProfileImageUrl(Object? value, String serverBase) {
  final path = normalizeRegisteredProfileImagePath(value);
  final base = Uri.tryParse(serverBase.trim());
  if (path.isEmpty ||
      base == null ||
      !const {'http', 'https'}.contains(base.scheme) ||
      base.host.isEmpty) {
    return '';
  }
  return base.resolve(path).toString();
}

String normalizeRegisteredProfileGender(
  Object? value, {
  bool registered = true,
}) {
  if (!registered) return '';
  final gender = value?.toString().trim() ?? '';
  return const {'ذكر', 'أنثى', 'غير محدد'}.contains(gender)
      ? gender
      : 'غير محدد';
}

String normalizeRegisteredBirthday(Object? value, {bool registered = true}) {
  if (!registered) return '';
  final birthday = value?.toString().trim() ?? '';
  if (birthday.isEmpty) return '';
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(birthday);
  if (match == null) return '';
  final year = int.tryParse(match.group(1)!) ?? 0;
  final month = int.tryParse(match.group(2)!) ?? 0;
  final day = int.tryParse(match.group(3)!) ?? 0;
  final now = DateTime.now();
  if (year < 1900 || year > now.year) return '';
  final parsed = DateTime.utc(year, month, day);
  if (parsed.year != year ||
      parsed.month != month ||
      parsed.day != day ||
      parsed.isAfter(DateTime.utc(now.year, now.month, now.day))) {
    return '';
  }
  return birthday;
}

String formatRegisteredBirthday(Object? value) {
  final birthday = normalizeRegisteredBirthday(value);
  if (birthday.isEmpty) return '';
  final parts = birthday.split('-');
  return '${parts[2]}/${parts[1]}/${parts[0]}';
}

int? registeredProfileAge(Object? value, {DateTime? today}) {
  final birthday = normalizeRegisteredBirthday(value);
  if (birthday.isEmpty) return null;
  final parts = birthday.split('-').map(int.parse).toList();
  final now = today ?? DateTime.now();
  var age = now.year - parts[0];
  if (now.month < parts[1] || (now.month == parts[1] && now.day < parts[2])) {
    age--;
  }
  return age >= 0 ? age : null;
}

String normalizeRegisteredSocialStatus(
  Object? value, {
  bool registered = true,
}) {
  if (!registered) return '';
  final status = value?.toString().trim() ?? '';
  return registeredSocialStatuses.contains(status) ? status : 'غير محدد';
}

String normalizeRegisteredProfileType(Object? value, {bool registered = true}) {
  if (!registered) return '';
  final type = value?.toString().trim().toLowerCase() ?? '';
  if (type == 'premium') return type;
  return type == registeredProfileRoyal
      ? registeredProfileRoyal
      : registeredProfileProtected;
}

int normalizeRegisteredBackground(Object? value) {
  final number = value is num ? value.toInt() : int.tryParse('$value') ?? 0;
  return number >= 1 && number <= registeredBackgroundCount ? number : 0;
}

String? registeredProfileBadgeAsset(String type) => switch (type) {
  'premium' => 'assets/profile_icons/registered_royal.png',
  registeredProfileRoyal => 'assets/profile_icons/registered_royal.png',
  registeredProfileProtected => 'assets/profile_icons/registered_protected.png',
  _ => null,
};

String? registeredBackgroundAssetPath(Object? value) {
  final number = normalizeRegisteredBackground(value);
  if (number == 0) return null;
  return 'assets/royal_backgrounds/r$number.png';
}

bool showRegisteredAvatarInMemberList(String type) => hasRoyalCard(type);

bool hasRoyalCard(String? type) => type == registeredProfileRoyal || type == 'premium';
