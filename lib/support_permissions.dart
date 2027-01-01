const List<({String key, String label})> supportPermissionOptions = [
  (key: 'viewRooms', label: 'عرض الغرف'),
  (key: 'manageRooms', label: 'إنشاء وتعديل الغرف'),
  (key: 'manageAccounts', label: 'إدارة الحسابات'),
  (key: 'serverBan', label: 'حظر السيرفر (منح الصلاحية لثائر فقط)'),
  (key: 'viewLogs', label: 'عرض السجلات'),
  (key: 'viewServerBans', label: 'عرض قائمة محظوري السيرفر'),
  (key: 'moderation', label: 'إدارة الأعضاء والأسماء الوهمية'),
  (key: 'globalStops', label: 'الإيقاف العام بكامل البرنامج أو الخاص والكاميرا'),
  (key: 'manageProfiles', label: 'إدارة الملفات المسجلة'),
  (key: 'viewReports', label: 'عرض البلاغات'),
  (key: 'manageReports', label: 'إدارة وحذف البلاغات'),
  (key: 'manageRoots', label: 'إدارة الروت'),
  (key: 'manageSlots', label: 'إدارة طلبات الأسماء'),
  (key: 'siteSettings', label: 'إعدادات الموقع والشبكة'),
  (key: 'announcements', label: 'إعلانات السيرفر'),
  (key: 'manageSupportTeam', label: 'عرض فريق الدعم'),
  (key: 'addSupport', label: 'إضافة وتعديل حسابات الدعم الفني'),
  (key: 'clearLogs', label: 'مسح السجلات'),
];

Map<String, bool> normalizeSupportPermissions(
  Object? raw, {
  required bool defaultValue,
}) {
  final source = raw is Map ? raw : const <String, dynamic>{};
  return {
    for (final option in supportPermissionOptions)
      option.key: source.containsKey(option.key)
          ? source[option.key] == true
          : defaultValue,
  };
}
