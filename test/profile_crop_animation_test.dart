import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:rooh_voice/profile_crop.dart';

void main() {
  test('profile crop keeps every GIF frame and its animation timing', () {
    final first = img.Image(width: 24, height: 24);
    first.setPixelRgba(3, 3, 255, 0, 0, 255);
    final second = img.Image(width: 24, height: 24);
    second.setPixelRgba(18, 18, 0, 0, 255, 255);

    final encoder = img.GifEncoder(repeat: 0);
    encoder.addFrame(first, duration: 8);
    encoder.addFrame(second, duration: 14);
    final source = encoder.finish();
    expect(source, isNotNull);

    final decoded = img.decodeImage(Uint8List.fromList(source!));
    expect(decoded, isNotNull);
    expect(decoded!.hasAnimation, isTrue);

    final cropped = renderProfilePhotoCropBytes(
      decoded,
      24,
      24,
      1,
      Offset.zero,
      forceGif: true,
    );
    expect(String.fromCharCodes(cropped.take(6)), 'GIF89a');

    final result = img.decodeImage(cropped);
    expect(result, isNotNull);
    expect(result!.numFrames, 2);
    expect(result.loopCount, 0);
    expect(result.width, 24);
    expect(result.height, 24);
    expect(result.frames[0].frameDuration, greaterThan(0));
    expect(result.frames[1].frameDuration, greaterThan(0));
  });
}
