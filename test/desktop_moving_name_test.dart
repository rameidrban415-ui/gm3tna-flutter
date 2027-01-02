import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/moving_name.dart';

void main() {
  Widget host({bool reduceMotion = false, List<Color> colors = const [
    Color(0xFFFF004D), Color(0xFF00D5FF), Color(0xFFFFCC00),
  ]}) => MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: Directionality(
      textDirection: TextDirection.rtl,
      child: Center(
        child: SizedBox(
          width: 220,
          child: DesktopMovingNameText(
            name: 'جمعتنا',
            colors: colors,
            style: const TextStyle(fontSize: 14, color: Color(0xFF000000)),
          ),
        ),
      ),
    ),
  );

  const fill = ValueKey('desktop-moving-name-fill');

  testWidgets('Windows name paints moving gradient without splitting Arabic', (tester) async {
    await tester.pumpWidget(host());
    final finder = find.byKey(fill);
    expect(finder, findsOneWidget);
    final before = tester.widget<Text>(finder);
    expect(before.data, 'جمعتنا');
    expect(before.style!.foreground!.shader, isNotNull);
    await tester.pump(const Duration(milliseconds: 200));
    final after = tester.widget<Text>(finder);
    expect(after.data, before.data);
    expect(identical(before.style!.foreground!.shader, after.style!.foreground!.shader), isFalse);
    expect(find.byType(ShaderMask), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('reduced motion keeps a static readable palette', (tester) async {
    await tester.pumpWidget(host(reduceMotion: true));
    final before = tester.widget<Text>(find.byKey(fill)).style!.foreground!.shader;
    await tester.pump(const Duration(milliseconds: 300));
    final after = tester.widget<Text>(find.byKey(fill)).style!.foreground!.shader;
    expect(identical(before, after), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing palette does not invent profile animation', (tester) async {
    await tester.pumpWidget(host(colors: const [Color(0xFFFF0000)]));
    expect(find.byKey(fill), findsNothing);
    expect(find.text('جمعتنا'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
