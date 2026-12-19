import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;
import 'country_icons.dart';
import 'rooh_text.dart';

const List<String> _legacyAvatarChoices = [
  '🦁',
  '🐯',
  '🦊',
  '🐼',
  '🐨',
  '🐵',
  '🦉',
  '🦅',
  '🐺',
  '🐸',
  '🦄',
  '🐲',
  '🎤',
  '🎧',
  '🎸',
  '🌟',
  '🔥',
  '⚡',
  '💎',
  '👑',
  '🌸',
  '🍀',
  '🌙',
  '🎯',
];

final List<String> kAvatarChoices = List<String>.unmodifiable([
  ...List<String>.generate(55, (index) => 'avatar:$index'),
  ..._legacyAvatarChoices,
]);

String? avatarAssetPath(String value) {
  final match = RegExp(r'^avatar:(\d{1,2})$').firstMatch(value.trim());
  if (match == null) return null;
  final index = int.tryParse(match.group(1)!);
  if (index == null || index < 0 || index > 54) return null;
  return 'assets/room_icons/avatar_$index.png';
}

Widget avatarVisual(
  String value, {
  double size = 24,
  TextStyle? textStyle,
  BoxFit fit = BoxFit.contain,
}) {
  final uri = Uri.tryParse(value.trim());
  if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Image.network(value,
        webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
        width: size, height: size, fit: BoxFit.cover,
        // «ثكل بالعام»: صورة الملف تنفك بحجم صغير (مو حجمها الكامل) لكل
        // رسالة وسطر أعضاء. حجم واحد ثابت = تنفك مرة وحدة للكل.
        cacheWidth: 160,
        errorBuilder: (_, _, _) => Image.asset('assets/room_icons/member_default.png',
          width: size, height: size, fit: BoxFit.contain)),
    );
  }
  final path = avatarAssetPath(value);
  if (path != null) {
    return Image.asset(
      path,
      width: size,
      height: size,
      fit: fit,
      errorBuilder: (_, _, _) =>
          Text(value, style: textStyle ?? TextStyle(fontSize: size * 0.8)),
    );
  }
  return Text(
    value,
    maxLines: 1,
    style: textStyle ?? TextStyle(fontSize: size * 0.8),
  );
}

/* أيقونات الدول المدوّرة صارت بـcountry_icons.dart: الأصلية (room_icons)
 * وكل دول العالم (assets/flags) بنفس الشكل. الدولة المضافة تاخذ أيقونتها
 * من رمزها أو من إيموجي علمها (v6.58.90). */

Widget countryFlagVisual(String code, String fallback, {double size = 28}) {
  if (code == 'featured') {
    return Image.asset(
      'assets/room_icons/featured_room.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
  }
  final path = countryIconAssetFor(code, fallback);
  if (path != null) {
    return Image.asset(
      path,
      width: size,
      height: size,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => Text(
        fallback,
        textDirection: TextDirection.ltr,
        style: TextStyle(fontSize: size),
      ),
    );
  }
  return Text(
    fallback,
    textDirection: TextDirection.ltr,
    style: TextStyle(fontSize: size),
  );
}
