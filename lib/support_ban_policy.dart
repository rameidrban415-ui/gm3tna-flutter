/// واجهة العميل مجرد تحسين استخدام؛ الخادم يعيد التحقق من الرتبة والصلاحية.
bool canOfferServerBanAction({
  required int actorRank,
  required String actorDeviceId,
  required String targetDeviceId,
}) {
  final actor = actorDeviceId.trim();
  final target = targetDeviceId.trim();
  return actorRank >= 8 && target.isNotEmpty && target != actor;
}
