import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:rooh_voice/chat_design.dart';

/* v6.58.90 — سمايلات «كلاسيك» المتحركة: كل مجموعة تبويب خاص، الرموز تكمل
 * بعد سمايلات البرنامج (193…380)، اللوحة صورة ثابتة والرسالة المتحركة. */
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('all classic smileys are available from the Flutter asset bundle', () async {
    for (var code = roomSmileyFirst; code <= roomSmileyLast; code++) {
      final data = await rootBundle.load(roomSmileyAsset(code));
      expect(data.lengthInBytes, greaterThan(0), reason: '$code');
    }
  });
  test('the five classic groups follow the built-in smileys without gaps', () {
    expect(roomSmileyGroups.length, 5);
    expect(roomSmileyGroups.first.first, roomEmojiCount + 1);
    for (var i = 1; i < roomSmileyGroups.length; i++) {
      expect(roomSmileyGroups[i].first, roomSmileyGroups[i - 1].last + 1);
    }
    expect(roomSmileyGroups.last.last, roomEmojiLastCode);
    final total = roomSmileyGroups.fold<int>(0, (sum, g) => sum + g.count);
    expect(total, 188);
    // أيقونات التبويبات بعد تبويبات البرنامج الخمسة.
    expect(roomSmileyGroups.map((g) => g.tab), [6, 7, 8, 9, 10]);
  });

  test('every classic smiley has its animated file and a still image', () {
    for (var code = roomSmileyFirst; code <= roomSmileyLast; code++) {
      expect(File(roomSmileyAsset(code)).existsSync(), isTrue, reason: '$code');
      expect(
        File(roomSmileyThumbAsset(code)).existsSync(),
        isTrue,
        reason: '$code',
      );
      expect(roomEmojiPickerAsset(code), roomSmileyThumbAsset(code));
    }
    for (var tab = 6; tab <= 10; tab++) {
      expect(File('assets/reference_icons/emog$tab.png').existsSync(), isTrue);
      expect(File('assets/reference_icons/emog${tab}x.png').existsSync(), isTrue);
    }
    // سمايلات البرنامج تبقى نفسها.
    expect(roomEmojiPickerAsset(12), roomEmojiAsset(12));
  });

  test('known animated classic GIF assets contain multiple frames', () {
    // These source assets were checked as multi-frame GIFs, not merely
    // files with a .gif extension. Verify the animation data survives packaging.
    for (final code in [193, 194, 195, 196, 197, 198, 199, 200]) {
      final bytes = File(roomSmileyAsset(code)).readAsBytesSync();
      final decoded = img.decodeImage(bytes);
      expect(decoded, isNotNull, reason: 'smiley $code must decode');
      expect(
        decoded!.numFrames,
        greaterThan(1),
        reason: 'smiley $code must remain animated',
      );
    }
  });

  test('classic codes are whole tokens like the old ones', () {
    expect(isRoomEmojiCode(193), isTrue);
    expect(isRoomEmojiCode(380), isTrue);
    expect(isRoomEmojiCode(381), isFalse);
    final ranges = roomEmojiCodeRanges('هلا :12. و:250. و:999.');
    expect(ranges.length, 2);
    expect(ranges[1].start, 'هلا :12. و'.length);
  });

  test('a message shows the animated classic smiley at its group size', () {
    final spans = roomEmojiInlineSpans('هلا :320.', emojiSize: 30);
    final widget = spans.whereType<WidgetSpan>().single.child as Padding;
    final image = widget.child! as Image;
    final provider = image.image as AssetImage;
    expect(provider.assetName, roomSmileyAsset(320));
    expect(image.width, 30 * roomSmileyGroupOf(320)!.scale);
    // سطر المعاينة الصغير يبقى بحجمه.
    final small = roomEmojiInlineSpans(':320.', emojiSize: 16);
    final smallImage =
        (small.whereType<WidgetSpan>().single.child as Padding).child! as Image;
    expect(smallImage.width, 16);
  });
}
