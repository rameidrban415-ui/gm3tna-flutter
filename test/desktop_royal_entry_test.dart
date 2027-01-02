import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/desktop_royal_entry.dart';

void main() {
  testWidgets('Royal entrance displays the real name and does not block buttons',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.rtl,
        child: Center(
          child: SizedBox(
            width: 600, height: 340,
            child: Stack(
              alignment: Alignment.center,
              children: [
                GestureDetector(
                  key: const ValueKey('chat-control'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => taps++,
                  child: const SizedBox.expand(),
                ),
                const Positioned.fill(
                  child: DesktopRoyalEntry(name: 'ثائر'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('ثائر'), findsOneWidget);
    expect(find.text('✦  دخول ملكي  ✦'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('chat-control')));
    expect(taps, 1);
    await tester.pump(const Duration(milliseconds: 700));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('Royal entry scales to small windows and respects reduced motion',
      (tester) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Center(
            child: SizedBox(
              width: 300, height: 155,
              child: DesktopRoyalEntry(
                name: 'اسم طويل جداً للملف المميز بدون اجتياز حدود الإطار',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(DesktopRoyalEntry), findsOneWidget);
  });
}
