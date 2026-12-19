import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rooh_voice/member_status.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('status options match the reference menu order', () {
    expect(kMemberStatusOptions.map((o) => o.label).toList(), [
      'متاح',
      'بالخارج',
      'مشغول',
      'اتصال',
      'طعام',
      'نائم',
      'بالسيارة',
    ]);
    expect(memberStatusIconAsset(''), isNull);
    expect(memberStatusIconAsset('بالخارج'), 'assets/reference_icons/s1.png');
    expect(memberStatusIconAsset('مشغول'), 'assets/reference_icons/s2.png');
    expect(memberStatusIconAsset('اتصال'), 'assets/reference_icons/s3.png');
    expect(memberStatusIconAsset('طعام'), 'assets/reference_icons/s4.png');
    expect(memberStatusIconAsset('نائم'), 'assets/reference_icons/s5.png');
    expect(memberStatusIconAsset('بالسيارة'), 'assets/reference_icons/s6.png');
  });

  test('legacy saved statuses map to the new ones', () {
    expect(normalizeMemberStatus('خارج'), 'بالخارج');
    expect(normalizeMemberStatus('هاتف'), 'اتصال');
    expect(normalizeMemberStatus('سيارة'), 'بالسيارة');
    expect(memberStatusIconAsset('بالسيارة'), 'assets/reference_icons/s6.png');
  });

  test('s1 through s6 are valid PNG assets in the app bundle', () async {
    for (final status in [
      'بالخارج',
      'مشغول',
      'اتصال',
      'طعام',
      'نائم',
      'بالسيارة',
    ]) {
      final asset = memberStatusIconAsset(status)!;
      final data = await rootBundle.load(asset);
      final signature = data.buffer.asUint8List().take(8).toList();
      expect(signature, [137, 80, 78, 71, 13, 10, 26, 10], reason: asset);
    }
  });
}
