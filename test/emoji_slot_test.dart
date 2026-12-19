import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rooh_voice/emoji_slot.dart';
import 'package:rooh_voice/room_theme.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<void> pumpSlot(
    WidgetTester tester, {
    required bool open,
    bool retiring = false,
  }) {
    return tester.pumpWidget(
      MediaQuery.fromView(
        view: tester.view,
        child: Directionality(
        textDirection: TextDirection.rtl,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: RoomEmojiSlot(
            key: const ValueKey<String>('slot'),
            open: open,
            retiring: retiring,
            onRetired: () {},
            reserveKeyboard: true,
            panel: (height) => SizedBox(
              key: const ValueKey<String>('panel'),
              height: height,
            ),
          ),
        ),
      ),
      ),
    );
  }

  double slotHeight(WidgetTester tester) =>
      tester.getSize(find.byKey(const ValueKey<String>('slot'))).height;

  testWidgets(
    'switching between keyboard and smileys keeps the same space (no jump)',
    (tester) async {
      addTearDown(tester.view.reset);
      final dpr = tester.view.devicePixelRatio;
      tester.view.viewPadding = FakeViewPadding(bottom: 48 * dpr);
      tester.view.padding = FakeViewPadding(bottom: 48 * dpr);

      // لا كيبورد ولا سمايلات: بس شريط أزرار النظام.
      await pumpSlot(tester, open: false);
      expect(slotHeight(tester), closeTo(48, 0.01));

      // الكيبورد طلع واستقر على 300.
      tester.view.viewInsets = FakeViewPadding(bottom: 300 * dpr);
      tester.view.padding = FakeViewPadding.zero;
      await tester.pump(const Duration(milliseconds: 300));
      expect(slotHeight(tester), closeTo(300, 0.01));

      // ضغطة السمايل: اللوحة تاخذ مكان الكيبورد فوراً، والكيبورد ينزل
      // فوكها — المكان يبقى 300 طول الحركة.
      await pumpSlot(tester, open: true);
      for (final inset in <double>[300, 220, 120, 40, 0]) {
        tester.view.viewInsets = FakeViewPadding(bottom: inset * dpr);
        await tester.pump();
        expect(slotHeight(tester), closeTo(300, 0.01), reason: 'inset $inset');
      }
      tester.view.padding = FakeViewPadding(bottom: 48 * dpr);
      await tester.pump();
      expect(slotHeight(tester), closeTo(300, 0.01));
      final panel = tester.getSize(find.byKey(const ValueKey<String>('panel')));
      expect(panel.height, closeTo(300 - 48, 0.01));

      // رجوع للكيبورد: نفس المكان لحد ما يكمل طلوعه.
      await pumpSlot(tester, open: false, retiring: true);
      tester.view.padding = FakeViewPadding.zero;
      for (final inset in <double>[0, 90, 200, 299]) {
        tester.view.viewInsets = FakeViewPadding(bottom: inset * dpr);
        await tester.pump();
        expect(slotHeight(tester), closeTo(300, 0.01), reason: 'inset $inset');
      }

      // ننظف المؤقتات (حفظ الارتفاع وتجهيز صور السمايلات).
      await tester.pump(const Duration(seconds: 3));
    },
  );

  /* داخل البرنامج الحقيقي الإطار (RoomSystemFrame) يرسم مكان أزرار النظام
   * بنفسه. المربع ما لازم يحجزه مرة ثانية — قبل جان يطلع «شريط أبيض تحت
   * اكتب رسالة» بارتفاع أزرار النظام. وشريط الكتابة يبقى بنفس المكان بكل
   * الحالات (بلا كيبورد، كيبورد، سمايلات، والتبديل بينهم). */
  testWidgets(
    'inside the system frame the nav bar is reserved once (no white strip)',
    (tester) async {
      addTearDown(tester.view.reset);
      final dpr = tester.view.devicePixelRatio;
      tester.view.viewPadding = FakeViewPadding(bottom: 48 * dpr);
      tester.view.padding = FakeViewPadding(bottom: 48 * dpr);
      final screen = tester.view.physicalSize.height / dpr;
      final screenWidth = tester.view.physicalSize.width / dpr;

      Future<void> pumpFramed({required bool open, bool retiring = false}) {
        return tester.pumpWidget(
          MediaQuery.fromView(
            view: tester.view,
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: RoomSystemFrame(
                theme: const RoomTheme(),
                child: Column(
                  children: [
                    const Expanded(child: SizedBox.expand()),
                    const SizedBox(
                      key: ValueKey<String>('composer'),
                      width: double.infinity,
                      height: 50,
                    ),
                    RoomEmojiSlot(
                      key: const ValueKey<String>('slot'),
                      open: open,
                      retiring: retiring,
                      onRetired: () {},
                      reserveKeyboard: true,
                      bottomColor: const Color(0xFF223344),
                      panel: (height) => SizedBox(
                        key: const ValueKey<String>('panel'),
                        height: height,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }

      double composerBottom() => tester
          .getBottomLeft(find.byKey(const ValueKey<String>('composer')))
          .dy;

      // بلا كيبورد: المربع صفر، والإطار يرسم شريط الأزرار (48) تحت.
      await pumpFramed(open: false);
      expect(slotHeight(tester), closeTo(0, 0.01));
      expect(composerBottom(), closeTo(screen - 48, 0.01));

      // الكيبورد طلع واستقر على 300 (الإطار يبطّل يرسم الشريط).
      tester.view.viewInsets = FakeViewPadding(bottom: 300 * dpr);
      tester.view.padding = FakeViewPadding.zero;
      await tester.pump(const Duration(milliseconds: 300));
      expect(composerBottom(), closeTo(screen - 300, 0.01));
      // المكان المحجوز ملوّن بعرض الشاشة كامل (قبل جان عرضه صفر فما يبين
      // لونه ويطلع أبيض).
      final slotSize = tester.getSize(find.byKey(const ValueKey<String>('slot')));
      expect(slotSize.width, closeTo(screenWidth, 0.01));
      expect(slotSize.height, closeTo(300, 0.01));

      // الكيبورد ينزل: شريط الكتابة ينزل وياه ويوقف فوك شريط الأزرار بالضبط.
      tester.view.viewInsets = FakeViewPadding(bottom: 200 * dpr);
      await tester.pump();
      expect(composerBottom(), closeTo(screen - 200, 0.01));
      tester.view.viewInsets = FakeViewPadding(bottom: 20 * dpr);
      await tester.pump();
      expect(composerBottom(), closeTo(screen - 48, 0.01));
      tester.view.viewInsets = FakeViewPadding.zero;
      tester.view.padding = FakeViewPadding(bottom: 48 * dpr);
      await tester.pump();
      expect(composerBottom(), closeTo(screen - 48, 0.01));
      expect(slotHeight(tester), closeTo(0, 0.01));

      // يرجع الكيبورد (300).
      tester.view.viewInsets = FakeViewPadding(bottom: 300 * dpr);
      tester.view.padding = FakeViewPadding.zero;
      await tester.pump();
      expect(composerBottom(), closeTo(screen - 300, 0.01));

      // سمايلات والكيبورد ينزل: شريط الكتابة ثابت طول الحركة.
      await pumpFramed(open: true);
      for (final inset in <double>[300, 220, 120, 40, 0]) {
        tester.view.viewInsets = FakeViewPadding(bottom: inset * dpr);
        if (inset == 0) {
          tester.view.padding = FakeViewPadding(bottom: 48 * dpr);
        }
        await tester.pump();
        expect(
          composerBottom(),
          closeTo(screen - 300, 0.01),
          reason: 'inset $inset',
        );
      }
      final panel = tester.getSize(find.byKey(const ValueKey<String>('panel')));
      expect(panel.height, closeTo(300 - 48, 0.01));

      // رجوع للكيبورد: نفس المكان.
      await pumpFramed(open: false, retiring: true);
      tester.view.padding = FakeViewPadding.zero;
      for (final inset in <double>[0, 90, 200, 299]) {
        tester.view.viewInsets = FakeViewPadding(bottom: inset * dpr);
        await tester.pump();
        expect(
          composerBottom(),
          closeTo(screen - 300, 0.01),
          reason: 'inset $inset',
        );
      }

      await tester.pump(const Duration(seconds: 3));
    },
  );
}
