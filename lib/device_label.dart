/// «نوع الجهاز» بسجل الدخول والخروج وبمعلومات المستخدم (v6.59.65):
/// حاسبة ويندوز / متصفح / اندرويد / ايفون.
String deviceTypeLabel(String platform) => switch (platform.trim().toLowerCase()) {
  'windows' => 'حاسبة ويندوز',
  'web' => 'متصفح',
  'android' => 'اندرويد',
  'ios' => 'ايفون',
  'macos' => 'حاسبة ماك',
  'linux' => 'حاسبة لينكس',
  _ => '-',
};
