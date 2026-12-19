import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/* ═══════════ مربع الدخول للغرفة (مسجل / عضو / زائر) ═══════════
 *
 * المستخدم: «ومن اضغط على غرفة معينة هيج اريد الترتيب بالضبط» (صور مربع
 * الدخول بالمرجع). كل القياسات بالـdp مقاسة بالبكسل من صور المرجع بنفس
 * التلفون (1080px ÷ 2.75)، والخطوط من ارتفاع حرف الألف بنفس الصور.
 *
 * الترتيب:
 *  • شريط وردي #CA6D9C بارتفاع 46.2، بيه 4 خانات متساوية: الأولى (يمين)
 *    فاضية، وبعدها مسجل، عضو، زائر — مستطيلات بارزة بزوايا 4 وظل ناعم.
 *  • تحته قسم رمادي #F0F0F0 بيه ظل الشريط (11dp)، والحقول بيض بإطار
 *    #E6E6E6 بارتفاع 35.6 وبينها 5.1، بعرض الشاشة ناقص 10.2 من كل جهة.
 *  • حقل الاسم: أيقونة الشخص (24) يسار وسهم القائمة الوردي (24.6) يمين.
 *  • مسجل بس: «احجز اسمك» أزرق عريض يسار بفراغ 25.5 تحت آخر حقل.
 *  • زرين رماديين 102.6×38.9 يمين (الغاء ثم دخول الوردي)، وأيقونة الحفظ
 *    (قرص 20.9) يسار تحت، و15.6 فراغ تحت الأزرار.
 *  • المربع بعرض الشاشة بنصها بالضبط، والخلفية تعتم 70%. لمن يطلع
 *    الكيبورد ويغطيه يصعد بس لحد ما يكعد فوك الكيبورد، ولما ينسد يرجع
 *    لنص الشاشة (مثل الصورة 1 و4 — مو لجوة).
 */

const Color kLoginBarrier = Color(0xB3000000);
const Color kLoginHeaderColor = Color(0xFFCA6D9C);
const Color kLoginBodyColor = Color(0xFFF0F0F0);

// ── الشريط والتبويبات ──
const double kLoginHeaderHeight = 46.2;
const double kLoginTabTop = 8.4;
const double kLoginTabHeight = 30.5;
const double kLoginTabSideMargin = 6.2;
const double kLoginTabGap = 4.4;
const double kLoginTabRadius = 4;
const double kLoginTabFontSize = 19.2;
const Color kLoginTabTextColor = Color(0xFF262626);
const List<Color> kLoginTabActiveColors = <Color>[
  Color(0xFFE6C1D3),
  Color(0xFFE0BED0),
];
const List<Color> kLoginTabIdleColors = <Color>[
  Color(0xFFC66A99),
  Color(0xFFC16896),
];
const List<BoxShadow> kLoginTabShadows = <BoxShadow>[
  BoxShadow(color: Color(0x0F000000), blurRadius: 2, offset: Offset(0, 1)),
  BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, 3)),
];

/// ظل الشريط الوردي على أول القسم الرمادي — نفس تدرّج المرجع بالبكسل.
const double kLoginHeaderShadowHeight = 11.1;
const LinearGradient kLoginHeaderShadow = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: <Color>[
    Color(0x23000000),
    Color(0x18000000),
    Color(0x13000000),
    Color(0x0E000000),
    Color(0x09000000),
    Color(0x07000000),
    Color(0x05000000),
    Color(0x03000000),
    Color(0x02000000),
    Color(0x01000000),
    Color(0x00000000),
  ],
  stops: <double>[0, 0.11, 0.21, 0.31, 0.41, 0.51, 0.60, 0.70, 0.80, 0.90, 1],
);

// ── الحقول ──
const double kLoginBodyTop = 13.1;
const double kLoginSideMargin = 10.2;
const double kLoginFieldHeight = 35.6;
const double kLoginFieldGap = 5.1;
const Color kLoginFieldBorderColor = Color(0xFFE6E6E6);
const double kLoginFieldFontSize = 20.4;
const Color kLoginFieldTextColor = Color(0xFF161616);
const Color kLoginHintColor = Color(0xFFD1D1D1);
const Color kLoginCursorColor = Color(0xFF0C7C6E);

/// من الإطار للكتابة بحقول الرمز.
const double kLoginTextInset = 2.6;
const double kLoginUserIconSize = 23.9;
const double kLoginUserIconInset = 6.8;
const double kLoginUserIconGap = 1.8;
const double kLoginChevronSize = 24.6;
const double kLoginChevronRingWidth = 1.3;
const double kLoginChevronInset = 6.5;
const double kLoginChevronGap = 4;
const Color kLoginChevronColor = Color(0xFFC46796);
const Color kLoginChevronRingColor = Color(0xFFDEDEDE);

// ── «احجز اسمك» ──
const double kLoginLinkAreaHeight = 25.5;
const double kLoginLinkFontSize = 19.8;
const double kLoginLinkInset = 1;
const Color kLoginLinkColor = Color(0xFF0000FF);

/// بلا «احجز اسمك» (عضو/زائر): الفراغ بين آخر حقل والأزرار.
const double kLoginNoLinkGap = 8.7;

// ── الأزرار والحفظ ──
const double kLoginButtonWidth = 102.6;
const double kLoginButtonHeight = 38.9;
const double kLoginButtonGap = 10;
const double kLoginButtonRadius = 2;
const double kLoginButtonFontSize = 18.9;
const Color kLoginButtonColor = Color(0xFFE0E0E0);
const Color kLoginCancelTextColor = Color(0xFF393939);
const Color kLoginEnterTextColor = Color(0xFFC96C9B);
const List<BoxShadow> kLoginButtonShadows = <BoxShadow>[
  BoxShadow(color: Color(0x26000000), blurRadius: 1, offset: Offset(0, 1.5)),
  BoxShadow(color: Color(0x0F000000), blurRadius: 4, offset: Offset(0, 2)),
];
const double kLoginBottomPadding = 15.6;
const double kLoginSaveIconSize = 20.9;

/// من حافة الشاشة اليسرى لأيقونة الحفظ.
const double kLoginSaveIconLeft = 16;

/// من أسفل المربع لأسفل أيقونة الحفظ.
const double kLoginSaveIconBottom = 11.1;
const double kLoginSaveIconTouchPad = 5.8;
const Color kLoginSaveIconColor = Color(0xFF424242);

/// مكان المربع العمودي مثل المرجع: بنص المساحة بين شريط الحالة وشريط
/// التنقل؛ وإذا الكيبورد يغطيه يصعد بس لحد ما أسفله يلزق بأعلى الكيبورد.
double roomLoginTop({
  required double screenHeight,
  required double boxHeight,
  required double safeTop,
  required double safeBottom,
  double keyboard = 0,
}) {
  final areaTop = safeTop;
  final areaBottom = math.max(areaTop, screenHeight - safeBottom);
  var top = areaTop + (areaBottom - areaTop - boxHeight) / 2;
  if (keyboard > 0) {
    final keyboardTop = screenHeight - keyboard;
    if (top + boxHeight > keyboardTop) top = keyboardTop - boxHeight;
  }
  return math.max(areaTop, top);
}

class RoomLoginLayoutDelegate extends SingleChildLayoutDelegate {
  const RoomLoginLayoutDelegate({
    required this.safeTop,
    required this.safeBottom,
    required this.keyboard,
  });

  final double safeTop;
  final double safeBottom;

  /// ارتفاع الكيبورد هسه (صفر لمن ينسد ← المربع يرجع لنص الشاشة).
  final double keyboard;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        minWidth: constraints.maxWidth,
        maxWidth: constraints.maxWidth,
        maxHeight: constraints.maxHeight,
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset(
    0,
    roomLoginTop(
      screenHeight: size.height,
      boxHeight: childSize.height,
      safeTop: safeTop,
      safeBottom: safeBottom,
      keyboard: keyboard,
    ),
  );

  @override
  bool shouldRelayout(RoomLoginLayoutDelegate oldDelegate) =>
      oldDelegate.safeTop != safeTop ||
      oldDelegate.safeBottom != safeBottom ||
      oldDelegate.keyboard != keyboard;
}

/// سهم القائمة: دائرة وردية بحلقة رمادية فاتحة وعلامة ⌄ بيضاء (مقاسة من
/// المرجع: الذراعين من (±6.1، −2.8) للرأس (0، 3.45) بسمك 2.3).
class RoomLoginChevronPainter extends CustomPainter {
  const RoomLoginChevronPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final scale = size.shortestSide / kLoginChevronSize;
    canvas.drawCircle(center, radius, Paint()..color = kLoginChevronRingColor);
    canvas.drawCircle(
      center,
      radius - kLoginChevronRingWidth * scale,
      Paint()..color = kLoginChevronColor,
    );
    final path = Path()
      ..moveTo(center.dx - 6.1 * scale, center.dy - 2.8 * scale)
      ..lineTo(center.dx, center.dy + 3.45 * scale)
      ..lineTo(center.dx + 6.1 * scale, center.dy - 2.8 * scale);
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.3 * scale
        ..strokeCap = StrokeCap.butt
        ..strokeJoin = StrokeJoin.miter,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// أيقونة الحفظ نفس قرص المرجع (مرسومة من قناع البكسل): زاوية مقصوصة
/// يمين فوك، فتحة فوك بيها شق، وملصق تحت بيه 3 خطوط.
class RoomLoginFloppyPainter extends CustomPainter {
  const RoomLoginFloppyPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()..color = kLoginSaveIconColor;
    final body = Path()
      ..fillType = PathFillType.evenOdd
      ..moveTo(0, 0)
      ..lineTo(0.270 * w, 0)
      ..lineTo(0.270 * w, 0.391 * h)
      ..lineTo(0.739 * w, 0.391 * h)
      ..lineTo(0.739 * w, 0)
      ..lineTo(0.826 * w, 0)
      ..lineTo(w, 0.183 * h)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close()
      ..addRect(Rect.fromLTRB(0.130 * w, 0.496 * h, 0.878 * w, 0.913 * h));
    canvas.drawPath(body, paint);
    // الشق بالفتحة الفوكانية.
    canvas.drawRect(
      Rect.fromLTRB(0.496 * w, 0.061 * h, 0.617 * w, 0.322 * h),
      paint,
    );
    // خطوط الملصق.
    for (final top in const <double>[0.565, 0.687, 0.809]) {
      canvas.drawRect(
        Rect.fromLTRB(0.200 * w, top * h, 0.791 * w, (top + 0.044) * h),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
