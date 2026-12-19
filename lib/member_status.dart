/// حالات العضو — نفس قائمة التطبيق المرجعي: متاح، بالخارج، مشغول، هاتف،
/// طعام، نائم، سيارة. القيمة المخزنة نص عربي (يتحقق منه السيرفر).
class MemberStatusOption {
  const MemberStatusOption(this.value, this.label, this.icon);

  /// القيمة المرسلة للسيرفر ('' = متاح).
  final String value;
  final String label;

  /// اسم ملف الأيقونة داخل assets/reference_icons (بلا امتداد)؛ null = بلا أيقونة.
  final String? icon;
}

const List<MemberStatusOption> kMemberStatusOptions = <MemberStatusOption>[
  MemberStatusOption('', 'متاح', null),
  MemberStatusOption('بالخارج', 'بالخارج', 's1'),
  MemberStatusOption('مشغول', 'مشغول', 's2'),
  MemberStatusOption('اتصال', 'اتصال', 's3'),
  MemberStatusOption('طعام', 'طعام', 's4'),
  MemberStatusOption('نائم', 'نائم', 's5'),
  MemberStatusOption('بالسيارة', 'بالسيارة', 's6'),
];

/// قيم قديمة كانت تُحفظ بالنسخ السابقة.
const Map<String, String> _legacyStatus = <String, String>{
  'خارج': 'بالخارج',
  'هاتف': 'اتصال',
  'سيارة': 'بالسيارة',
};

String normalizeMemberStatus(String status) {
  final value = status.trim();
  return _legacyStatus[value] ?? value;
}

/// مسار أيقونة الحالة، أو null لو متاح/غير معروفة.
String? memberStatusIconAsset(String status) {
  final value = normalizeMemberStatus(status);
  for (final option in kMemberStatusOptions) {
    if (option.value == value && option.icon != null) {
      return 'assets/reference_icons/${option.icon}.png';
    }
  }
  return null;
}
