import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/mic_status_card.dart';
import 'package:rooh_voice/room_ui_metrics.dart';

void main() {
  test('mic card grows with longer speaker names but respects max width', () {
    const shortTitle = 'سيف';
    const longTitle = 'اسم مستخدم عربي طويل جداً للصعود على المايك';
    final shortWidth = micStatusCardWidth(
      availableWidth: 260,
      title: shortTitle,
      subtitle: '01:05',
    );
    final longWidth = micStatusCardWidth(
      availableWidth: 260,
      title: longTitle,
      subtitle: 'وقت مفتوح',
    );
    final cappedWidth = micStatusCardWidth(
      availableWidth: 148,
      title: longTitle,
      subtitle: 'وقت مفتوح',
    );

    expect(shortWidth, roomMicStatusCardMinWidth);
    expect(longWidth, greaterThan(shortWidth));
    expect(longWidth, lessThanOrEqualTo(260));
    expect(cappedWidth, 148);
  });

  testWidgets('long mic text stays inside the available card bounds', (
    tester,
  ) async {
    const title = 'Christopher Alexander Montgomery';
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 180,
              height: 60,
              child: Row(
                children: [
                  MicStatusCard(
                    maxWidth: 148,
                    title: title,
                    subtitle: 'المايك مشترك · وقت مفتوح',
                    leading: Icon(Icons.volume_up),
                    tooltip: 'كتم سماع الغرفة',
                    onToggleAudio: _noop,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    expect(tester.getSize(find.byType(MicStatusCard)).width, 148);
    expect(find.text(title), findsOneWidget);
    final titleText = tester.widget<Text>(find.text(title));
    expect(titleText.overflow, TextOverflow.visible);
    expect(find.byType(FittedBox), findsOneWidget);
    expect(
      tester.getSize(find.byType(FittedBox)).width,
      lessThanOrEqualTo(148),
    );
    expect(tester.takeException(), isNull);
  });
}

void _noop() {}
