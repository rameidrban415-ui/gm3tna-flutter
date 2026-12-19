import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rooh_voice/bottom_pinned_scroll.dart';

void main() {
  Widget list(BottomPinnedScrollController controller, double height) =>
      Directionality(
        textDirection: TextDirection.rtl,
        child: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            height: height,
            child: ListView.builder(
              controller: controller,
              itemCount: 100,
              itemExtent: 40,
              itemBuilder: (_, i) => Text('$i'),
            ),
          ),
        ),
      );

  testWidgets('reopened thread starts at its saved reading offset', (tester) async {
    final controller = BottomPinnedScrollController(
      pinned: () => false,
      initialScrollOffset: 800,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(list(controller, 400));
    expect(controller.offset, 800);
    await tester.pumpWidget(list(controller, 320));
    expect(controller.offset, 800);
  });

  testWidgets('last message stays put while the keyboard shrinks the chat', (
    tester,
  ) async {
    var pinned = true;
    final controller = BottomPinnedScrollController(pinned: () => pinned);
    addTearDown(controller.dispose);
    await tester.pumpWidget(list(controller, 600));
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();

    // الكيبورد يطلع إطار بإطار: القائمة تصغر وتبقى بآخرها بنفس الإطار.
    for (final height in <double>[560, 480, 390, 300]) {
      await tester.pumpWidget(list(controller, height));
      expect(
        controller.position.pixels,
        closeTo(controller.position.maxScrollExtent, 0.01),
        reason: 'height $height',
      );
    }
    // والكيبورد ينزل: نفس الشي.
    for (final height in <double>[380, 520, 600]) {
      await tester.pumpWidget(list(controller, height));
      expect(
        controller.position.pixels,
        closeTo(controller.position.maxScrollExtent, 0.01),
        reason: 'height $height',
      );
    }

    // المستخدم صاعد يقرا: ما نحرّكه.
    pinned = false;
    controller.jumpTo(1000);
    await tester.pump();
    await tester.pumpWidget(list(controller, 400));
    expect(controller.position.pixels, closeTo(1000, 0.01));
  });

  /* «النص بي مشكلة شون اليركص؟ … يصعد او ينزل»: رسالة جديدة (أو رسالة
   * تبدّلت/صورة كملت) وانت بالآخر — القائمة تبقى بآخرها بنفس الإطار، بلا
   * ما تنرسم بالمكان القديم وبعدين تتحرك. */
  testWidgets('new messages keep the chat at its end in the same frame', (
    tester,
  ) async {
    var pinned = true;
    final controller = BottomPinnedScrollController(pinned: () => pinned);
    addTearDown(controller.dispose);
    Widget chat(int count) => Directionality(
      textDirection: TextDirection.rtl,
      child: Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          height: 400,
          child: ListView.builder(
            controller: controller,
            itemCount: count,
            itemExtent: 40,
            itemBuilder: (_, i) => Text('$i'),
          ),
        ),
      ),
    );

    await tester.pumpWidget(chat(30));
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();

    for (final count in <int>[31, 32, 35, 34]) {
      await tester.pumpWidget(chat(count));
      expect(
        controller.position.maxScrollExtent,
        closeTo(count * 40 - 400, 0.01),
      );
      expect(
        controller.position.pixels,
        closeTo(controller.position.maxScrollExtent, 0.01),
        reason: 'count $count',
      );
    }

    // صاعد يقرا رسائل قديمة: الجديد ما يحرّكه.
    pinned = false;
    controller.jumpTo(200);
    await tester.pump();
    await tester.pumpWidget(chat(40));
    expect(controller.position.pixels, closeTo(200, 0.01));
  });
}
