import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/room_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'preview cancellation restores latest saved room and leaving resets it',
    () {
      final appearance = RoomAppearance(forDesktop: false);
      addTearDown(appearance.dispose);
      const first = RoomTheme(barColor: Color(0xFF2699B2));
      const second = RoomTheme(barColor: Color(0xFF398568));
      const draft = RoomTheme(barColor: Color(0xFFDD8246));
      appearance.updateRoom({
        'roomColors': first.toSettingsMap(),
      }, joined: true);
      appearance.preview(draft);
      appearance.updateRoom({
        'roomColors': second.toSettingsMap(),
      }, joined: true);
      expect(appearance.value, draft.copyWith(isRoomActive: true));
      appearance.endPreview();
      expect(appearance.value, second.copyWith(isRoomActive: true));
      appearance.updateRoom({}, joined: false);
      expect(appearance.value, const RoomTheme());
    },
  );

  test('Windows appearance updates independently and resets after leaving', () {
    final appearance = RoomAppearance(forDesktop: true);
    addTearDown(appearance.dispose);
    appearance.updateRoom({
      'roomColors': {'bar': 0xFFCC2211},
      'windowsRoomColors': {'bar': 0xFF224466, 'frame': 0xFF332244},
    }, joined: true);
    expect(appearance.value.barColor, const Color(0xFF224466));
    expect(appearance.value.frameColor, const Color(0xFF332244));
    appearance.updateRoom({
      'roomColors': {'bar': 0xFF00AA33},
      'windowsRoomColors': {'bar': 0xFF224466, 'frame': 0xFF332244},
    }, joined: true);
    expect(appearance.value.barColor, const Color(0xFF224466));
    appearance.updateRoom({}, joined: false);
    expect(appearance.value, const RoomTheme());
  });

  test('unchanged audio/client notifications do not rebuild the palette', () {
    final appearance = RoomAppearance(forDesktop: false);
    addTearDown(appearance.dispose);
    var count = 0;
    appearance.addListener(() => count++);
    final settings = {
      'roomColors': const RoomTheme(barColor: Colors.blue).toSettingsMap(),
    };
    appearance.updateRoom(settings, joined: true);
    appearance.updateRoom(settings, joined: true);
    expect(count, 1);
  });

  testWidgets(
    'system frame consumes safe padding once and preserves keyboard inset',
    (tester) async {
      late MediaQueryData inside;
      Future<void> render(double keyboard) async {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.rtl,
            child: MediaQuery(
              data: MediaQueryData(
                padding: EdgeInsets.fromLTRB(0, 24, 0, keyboard == 0 ? 30 : 0),
                viewPadding: const EdgeInsets.fromLTRB(0, 24, 0, 30),
                viewInsets: EdgeInsets.only(bottom: keyboard),
              ),
              child: RoomSystemFrame(
                theme: const RoomTheme(barColor: Colors.blue),
                child: Builder(
                  builder: (context) {
                    inside = MediaQuery.of(context);
                    return const SizedBox.expand(key: Key('content'));
                  },
                ),
              ),
            ),
          ),
        );
      }

      await render(0);
      expect(inside.padding.top, 0);
      expect(inside.padding.bottom, 0);
      expect(tester.getTopLeft(find.byKey(const Key('content'))).dy, 24);
      expect(
        tester.getSize(find.byKey(const Key('content'))).height,
        600 - 24 - 30,
      );
      await render(250);
      expect(inside.viewInsets.bottom, 250);
      expect(tester.getSize(find.byKey(const Key('content'))).height, 600 - 24);
    },
  );
}
