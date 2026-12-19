import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rooh_voice/glow_color_picker.dart';
import 'package:rooh_voice/main.dart'
    show
        memberGlowShadows,
        memberListNameWeight,
        memberNameColor,
        rankColorFor;
import 'package:rooh_voice/voice_client.dart';

void main() {
  test('parses the support name colour sent by the server', () {
    expect(parseSupportNameColor('#FF1744'), 0xFFFF1744);
    expect(parseSupportNameColor('#ff1744'), 0xFFFF1744);
    expect(parseSupportNameColor(''), isNull);
    expect(parseSupportNameColor('red'), isNull);
    expect(parseSupportNameColor(null), isNull);
  });

  test('colour picker writes #RRGGBB for the server', () {
    expect(GlowColorPicker.hex(const Color(0xFFFF1744)), '#FF1744');
    expect(GlowColorPicker.hex(const Color(0xFF00E5FF)), '#00E5FF');
  });

  test('only support members use the chosen colour', () {
    final support = Member.fromJson({
      'id': 's', 'name': 'دعم', 'role': 8, 'support': true,
      'nameColor': '#FF1744',
    });
    final regular = Member.fromJson({
      'id': 'm', 'name': 'عضو', 'role': 2, 'nameColor': '#FF1744',
    });
    final defaultSupport = Member.fromJson({
      'id': 'd', 'name': 'دعم', 'role': 8, 'support': true,
    });
    expect(memberNameColor(support), const Color(0xFFFF1744));
    expect(memberNameColor(regular), rankColorFor(2));
    expect(memberNameColor(defaultSupport), rankColorFor(8));
  });

  test('support controls the glow colour and strength, not only the colour', () {
    // القوة 5 بلا لون ضل = نفس الشكل القديم بالضبط.
    final classic = nameGlowShadows(const Color(0xFFFF1744));
    expect(classic, hasLength(2));
    expect(classic.first.blurRadius, 6);
    expect(classic.last.blurRadius, 14);
    expect(classic.first.color.toARGB32() & 0xFFFFFF, 0xFF1744);

    // لون ضل مختلف عن لون الاسم.
    final blueGlow = nameGlowShadows(
      const Color(0xFFFF1744),
      glow: const Color(0xFF2979FF),
      strength: 8,
    );
    expect(blueGlow.first.color.toARGB32() & 0xFFFFFF, 0x2979FF);
    expect(blueGlow.first.blurRadius, greaterThan(6));

    // القوة 0 = بلا ضل.
    expect(nameGlowShadows(const Color(0xFFFF1744), strength: 0), isEmpty);

    final member = Member.fromJson({
      'id': 's', 'name': 'دعم', 'role': 8, 'support': true,
      'nameColor': '#FF1744', 'nameGlow': '#2979FF', 'nameGlowStrength': 3,
    });
    final shadows = memberGlowShadows(member);
    expect(shadows.first.color.toARGB32() & 0xFFFFFF, 0x2979FF);
    expect(shadows.first.blurRadius, closeTo(3.6, 0.001));
  });

  test('member list: ranked names bold, visitors regular (like the reference)', () {
    Member m(int role, {bool support = false}) => Member.fromJson({
      'id': 'x$role', 'name': 'اسم', 'role': role, 'support': support,
    });
    expect(memberListNameWeight(m(0)), FontWeight.w400);
    expect(memberListNameWeight(m(1)), FontWeight.w700);
    expect(memberListNameWeight(m(6)), FontWeight.w700);
    expect(memberListNameWeight(m(0, support: true)), FontWeight.w700);
  });
}
