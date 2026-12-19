import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rooh_voice/room_login_style.dart';

/* مربع الدخول للغرفة مثل صور المرجع (تلفون 392.7×872.7dp، شريط الحالة
 * 33.8 وشريط التنقل 48). القياسات بالـdp من صور 720×1600 (÷ 1.8333). */
void main() {
  const screenH = 872.7;
  const safeTop = 33.8;
  const safeBottom = 48.0;
  const registeredH = 256.3;
  const memberH = 198.8;
  const guestH = 158.1;
  // أعلى الكيبورد بالصور: 928px ← 506.2dp.
  const keyboard = screenH - 506.2;

  double top(double boxH, {double kb = 0}) => roomLoginTop(
    screenHeight: screenH,
    boxHeight: boxH,
    safeTop: safeTop,
    safeBottom: safeBottom,
    keyboard: kb,
  );

  test('بلا كيبورد: المربع بنص الشاشة (الصورة 1 و4)', () {
    // مركز المربع بالصور 787px ← 429.3dp، لكل التبويبات.
    for (final h in const <double>[registeredH, memberH, guestH]) {
      expect(top(h) + h / 2, closeTo(429.3, 1.5));
    }
  });

  test('الكيبورد يغطيه: أسفله يلزك بأعلى الكيبورد بلا فراغ (الصور 2 و3 و5)', () {
    expect(top(registeredH, kb: keyboard) + registeredH, closeTo(506.2, 0.01));
    expect(top(memberH, kb: keyboard) + memberH, closeTo(506.2, 0.01));
    // زائر: بالنص كان راح يتغطى شوية بس، فيصعد بقدر الشي اللي يتغطى.
    expect(top(guestH, kb: keyboard) + guestH, closeTo(506.2, 0.01));
  });

  test('الكيبورد ما يوصله: يبقى بمكانه بالنص', () {
    const smallKeyboard = 200.0;
    expect(top(guestH, kb: smallKeyboard), closeTo(top(guestH), 0.001));
  });

  test('الكيبورد ينسد: يرجع للنص (مو لجوة)', () {
    final lifted = top(registeredH, kb: keyboard);
    final closed = top(registeredH);
    expect(closed, greaterThan(lifted));
    expect(closed + registeredH, lessThan(screenH - safeBottom));
  });

  test('ما يطلع فوك شريط الحالة حتى لو الكيبورد كبير', () {
    expect(top(registeredH, kb: 700), safeTop);
  });

  testWidgets('المندوب يحط المربع بعرض الشاشة وبالمكان المحسوب', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.rtl,
        child: CustomSingleChildLayout(
          delegate: RoomLoginLayoutDelegate(
            safeTop: safeTop,
            safeBottom: safeBottom,
            keyboard: 0,
          ),
          child: SizedBox(key: ValueKey('box'), height: memberH),
        ),
      ),
    );
    final rect = tester.getRect(find.byKey(const ValueKey('box')));
    expect(rect.width, closeTo(1080 / 2.75, 0.01));
    expect(
      rect.top,
      closeTo(
        roomLoginTop(
          screenHeight: 2400 / 2.75,
          boxHeight: memberH,
          safeTop: safeTop,
          safeBottom: safeBottom,
        ),
        0.01,
      ),
    );
  });
}
