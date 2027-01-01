import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooh_voice/gm3tna_brand.dart';
import 'package:rooh_voice/room_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('brand names and default turquoise interface', () {
    expect(gm3tnaProductName, 'Gm3aTna');
    expect(gm3tnaHomeTitle, 'Gm3tna.Chat');
    expect(defaultProgramColor, gm3tnaTeal);
    expect(1.05 / (gm3tnaTeal.computeLuminance() + 0.05), greaterThanOrEqualTo(4.5));
  });
  test('new logo is bundled', () async {
    final logo = await rootBundle.load(gm3tnaLogoAsset);
    expect(logo.lengthInBytes, greaterThan(0));
  });
}
