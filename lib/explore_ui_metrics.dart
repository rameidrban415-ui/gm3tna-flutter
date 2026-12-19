/// Shared Flutter dp/sp metrics for country and room listing screens.
/// These are logical pixels and scale with Android display density.
const double exploreListTitleFontSize = 18;
const double exploreCountryRowMinHeight = 52;
// صفوف الغرف متراصة مثل المرجع (≈42) وتكبر لوحدها إذا الاسم يحتاج.
const double exploreRoomRowMinHeight = 42;
const double exploreRoomRowVerticalPadding = 2;
const double exploreRoomDividerThickness = 0.7;
// أيقونة الغرفة بحجم المرجع بالضبط (الظاهر منها ≈26 من 32 — كانت 25 وأصغر).
const double exploreRoomIconSize = 32;
const double exploreRoomNameFontSize = 18.5;
const double exploreFavoriteIconSize = 23;
// «ضبطلي رقم مستخدم وغرفة ارقام نفس لقانا»: قست صورتك وصورة لقانا بنفس
// التلفون (1080px ÷ 2.75، وخط التلفون مكبّر ×1.16): رقم الغرفة بلقانا ارتفاعه
// 33px وعندنا جان 41px وأغمق. هسه 14.6 بلون #434343، وعموده أضيق (مركزه
// 17dp من حافة الشاشة مثل لقانا) وخط أسفله على أسفل النجمة.
const double exploreRoomCountFontSize = 14.6;
const double exploreRoomCountWidth = 26;
const int exploreRoomCountArgb = 0xFF434343;
/// خانة النجمة (المفضلة) — مركزها 47.5dp من الحافة مثل لقانا.
const double exploreFavoriteBoxWidth = 35;
const double exploreBottomNavIconSize = 30;
const double exploreMoreOptionFontSize = 18;
const double exploreMoreOptionHeight = 71;
// سطر «مستخدم / غرفة» (قائمة الدول والشريط تحت): بلقانا الرقم والكلمة نفس
// الحجم ونفس اللون الرمادي (#878787)؛ عندنا الرقم جان أكبر (43px مقابل
// 33px) وأغمق، والكلمة أعرض بـ16%. هسه الاثنين 14.7.
const double exploreStatValueFontSize = 14.7;
const double exploreStatLabelFontSize = 14.7;
const int exploreStatColorArgb = 0xFF878787;
const int exploreStatsBarColorArgb = 0xFF848484;
/// صف الدولة بلقانا 154px ← 56dp.
const double exploreCountryRowHeight = 56;
const int exploreListDividerArgb = 0xFFCCCCCC;

bool isFeaturedRoom(Map<String, dynamic> room) => room['featured'] == true;

bool isFeaturedRoomsCategory(Map<String, dynamic> country) =>
    (country['code'] ?? '').toString().toLowerCase() == 'featured';

/// The dedicated Featured category is featured-only. A country category shows
/// every room belonging to that country, including its featured rooms.
List<Map<String, dynamic>> roomsForExploreCategory(
  Iterable<Map<String, dynamic>> rooms,
  Map<String, dynamic> category,
) {
  if (isFeaturedRoomsCategory(category)) {
    return rooms.where(isFeaturedRoom).toList();
  }
  final countryCode = (category['code'] ?? '').toString().toUpperCase();
  return rooms.where((room) {
    final roomCountry = room['country'];
    return roomCountry == null ||
        roomCountry.toString().toUpperCase() == countryCode;
  }).toList();
}
