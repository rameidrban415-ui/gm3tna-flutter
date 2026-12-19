import 'package:material_ui/material_ui.dart';

import 'i18n.dart' show UntranslatedTextSpan;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// «استخدام تصميم النص القديم» من الإعدادات.
/// true  = النص العام القديم: سطور بفواصل على خلفية بلون واحد.
/// false = التصميم الجديد: فقاعات بيضاء فوق خلفية الروم المزخرفة.
final ValueNotifier<bool> chatOldTextDesign = ValueNotifier<bool>(true);

/// «الرسائل الخاصة» من الإعدادات — تنرسل للسيرفر وهو يطبّقها:
/// 0 = رفض الكل (محد يكدر يراسلني، بس آني أكدر أراسل غيري)،
/// 1 = بس الأعضاء والمسجلين، 2 = قبول الكل.
final ValueNotifier<int> dmAcceptMode = ValueNotifier<int>(2);

const welcomeEnabledKey = 'ui.joinWelcome.enabled';
const welcomeTextKey = 'ui.joinWelcome.text';
const defaultJoinWelcome = 'منور هلا وسهلا الغالي';
bool joinWelcomeEnabled = false;
String joinWelcomeText = defaultJoinWelcome;

Future<void> loadChatDesignPreference() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    joinWelcomeEnabled = prefs.getBool(welcomeEnabledKey) ?? false;
    joinWelcomeText = prefs.getString(welcomeTextKey) ?? defaultJoinWelcome;
    chatOldTextDesign.value = prefs.getBool('ui.oldText') ?? true;
    dmAcceptMode.value = (prefs.getInt('ui.dmAcceptMode') ?? 2).clamp(0, 2);
  } catch (_) {}
}

/// رقم خلفية الروم (bgs0..bgs17) الأقرب للون شريط الغرفة.
int roomBackgroundIndexFor(Color barColor) {
  final hsv = HSVColor.fromColor(barColor);
  final hue = hsv.hue;
  if (hsv.saturation < 0.22) return 1; // رمادي
  if (hue < 15 || hue >= 345) return 2; // أحمر
  if (hue < 40) return hsv.value < 0.62 ? 17 : 3; // بني / برتقالي
  if (hue < 58) return 4; // أصفر
  if (hue < 75) return 6; // أصفر مخضر
  if (hue < 100) return 7;
  if (hue < 135) return 8; // أخضر
  if (hue < 150) return 9;
  if (hue < 178) return 10; // أخضر مزرق
  if (hue < 200) return 11; // سماوي
  if (hue < 225) return 12; // أزرق
  if (hue < 255) return 13; // نيلي
  if (hue < 287) return 14; // بنفسجي
  if (hue < 318) return 15; // أرجواني
  return 16; // وردي
}

String roomBackgroundAssetFor(Color barColor) =>
    'assets/reference_icons/bgs${roomBackgroundIndexFor(barColor)}.png';

/// أيقونات الوجوه داخل الغرفة: الصورة eN.png تُدرج كحرف الإيموجي المقابل.
const int roomEmojiCount = 192;
const int roomEmojiPerCategory = 48;

String roomEmojiAsset(int number) => 'assets/emoji/e$number.png';

const List<String> roomEmojiCharacters = <String>[
  // 1–48 وجوه
  '🙂', '😃', '😁', '😄', '😂', '😆', '🤣', '🤭',
  '😉', '😚', '😵', '😱', '😲', '😜', '😝', '🤑',
  '😭', '🙁', '🥲', '😕', '🤓', '😎', '🤔', '🤐',
  '🤥', '🤫', '🤗', '😊', '😍', '😘', '😤', '🤯',
  '😡', '😇', '😰', '🤮', '🤧', '🤕', '🤒', '😪',
  '😴', '😐', '🤤', '🤩', '🤠', '😈', '🧐', '🤪',
  // 49–96 حيوانات وأيدي وأكل
  '😺', '😸', '😹', '🐱', '🙀', '😼', '😽', '😻',
  '😾', '😿', '🙊', '🙉', '🙈', '🦉', '🐶', '🐧',
  '🐥', '🐢', '🐸', '🕷️', '🦊', '🦋', '👌', '👋',
  '🖐️', '🤲', '👏', '💪', '👊', '✋', '✌️', '🤝',
  '🙌', '✊', '🍰', '🍟', '🥪', '🥛', '🧀', '🍕',
  '🍔', '🌶️', '💵', '🎻', '⏳', '🎱', '🎭', '🤡',
  // 97–144 قلوب ومناسبات
  '❤️', '💔', '💕', '💞', '💝', '💖', '💘', '💓',
  '💗', '💋', '💌', '💟', '💑', '🌷', '🥀', '🌹',
  '💐', '🧡', '💎', '💍', '🎁', '🎂', '🎄', '🎆',
  '🎇', '🎈', '🎉', '🍷', '💅', '🍹', '🍩', '🍦',
  '🍻', '👼', '🕯️', '🍬', '👜', '👒', '👗', '💄',
  '💃', '👸', '💁', '💇', '👶', '🤦', '👫', '🙍',
  // 145–192 أشياء
  '🎲', '🎼', '🚬', '🚭', '💣', '💥', '🔪', '🗡️',
  '🕋', '🕌', '🥊', '🔫', '👻', '👺', '😷', '🤬',
  '💤', '💨', '💩', '💡', '💰', '💲', '🗝️', '🔔',
  '🛎️', '🎖️', '🥇', '🥈', '🥉', '🏆', '💫', '🚀',
  '👮', '🔦', '🕵️', '🤢', '👓', '🥁', '🔥', '👞',
  '🔨', '🚦', '⚡', '☄️', '🍳', '☕', '🍿', '⚽',
];

/* ═══ سمايلات «كلاسيك» المتحركة (v6.58.90) ═══
 * المستخدم دز ملف بكل السمايلات المتحركة وصور ترتيبها: «كل حقل ايقونات
 * مالتة … ترتيب نفس سمايلات موجودة حالية ب برنامج». فكل مجموعة صارت تبويب
 * خاص باللوحة بعد تبويبات البرنامج (نفس الشريط ونفس الشبكة)، اللوحة تعرض
 * صورة ثابتة، الضغط يكتب رمز «:رقم.» مثل الباقي، والرسالة تعرض السمايل
 * المتحرك. الرموز تكمل بعد سمايلات البرنامج: 193…380. */
class RoomSmileyGroup {
  const RoomSmileyGroup({
    required this.first,
    required this.last,
    required this.tab,
    required this.columns,
    required this.scale,
  });

  /// أول وآخر رمز بالمجموعة.
  final int first;
  final int last;

  /// رقم أيقونة التبويب (emogN.png ملوّنة و emogNx.png رمادية).
  final int tab;

  /// أعمدة الشبكة باللوحة (الكبار ٦ مثل المرجع).
  final int columns;

  /// حجم السمايل بالرسالة نسبة لحجم السمايل العادي (الملصقات أكبر).
  final double scale;

  int get count => last - first + 1;
  bool contains(int code) => code >= first && code <= last;
  List<int> get codes => List<int>.generate(count, (i) => first + i);
}

/// بنفس ترتيب ملف المستخدم: الوردة (MSN)، QQ، البرتقالية، الملصقات، الكبار.
const List<RoomSmileyGroup> roomSmileyGroups = <RoomSmileyGroup>[
  RoomSmileyGroup(first: 193, last: 227, tab: 6, columns: 8, scale: 1.0),
  RoomSmileyGroup(first: 228, last: 272, tab: 7, columns: 8, scale: 1.1),
  RoomSmileyGroup(first: 273, last: 308, tab: 8, columns: 8, scale: 1.5),
  RoomSmileyGroup(first: 309, last: 348, tab: 9, columns: 8, scale: 2.0),
  RoomSmileyGroup(first: 349, last: 380, tab: 10, columns: 6, scale: 1.6),
];

const int roomSmileyFirst = 193;
const int roomSmileyLast = 380;

/// آخر رمز سمايل معروف (سمايلات البرنامج 1…192 + كلاسيك 193…380).
const int roomEmojiLastCode = roomSmileyLast;

/// نوع ملف كل سمايل متحرك بالترتيب من 193: g=gif، w=webp، p=png.
const String _roomSmileyKinds =
    'ggggggggwwwggggwwggwggwgwwgggggggggwwwwwwwwwwwwwwwwwwwwwwwww'
    'wwwwwwwwwwwwwwwwwwwwggggggggggggggggggggggggggggggggwggggggp'
    'ppppggwgppggpgpggwggggggppppgwggggggwwwwwwwwwwwwwwwwwwwwwwww'
    'wwwwwwwg';

bool isRoomEmojiCode(int code) => code >= 1 && code <= roomEmojiLastCode;

RoomSmileyGroup? roomSmileyGroupOf(int code) {
  if (code < roomSmileyFirst || code > roomSmileyLast) return null;
  for (final group in roomSmileyGroups) {
    if (group.contains(code)) return group;
  }
  return null;
}

/// الملف المتحرك (يظهر بالرسالة).
String roomSmileyAsset(int code) {
  final index = (code - roomSmileyFirst).clamp(0, _roomSmileyKinds.length - 1);
  final kind = _roomSmileyKinds[index];
  final ext = kind == 'w'
      ? 'webp'
      : kind == 'p'
      ? 'png'
      : 'gif';
  return 'assets/smileys/y/s$code.$ext';
}

/// الصورة الثابتة (تظهر باللوحة).
String roomSmileyThumbAsset(int code) => 'assets/smileys/thumb/s$code.png';

/// صورة السمايل باللوحة (ثابتة) لأي رمز.
String roomEmojiPickerAsset(int code) =>
    code > roomEmojiCount ? roomSmileyThumbAsset(code) : roomEmojiAsset(code);

/// آخر الوجوه المستخدمة (تبويب الساعة) — أرقام الصور، الأحدث أولاً.
final List<int> roomRecentEmoji = <int>[];

void rememberRoomEmoji(int number) {
  roomRecentEmoji.remove(number);
  roomRecentEmoji.insert(0, number);
  if (roomRecentEmoji.length > 32) roomRecentEmoji.removeLast();
}

/* ── عرض الوجوه داخل الرسائل بنفس رسمة لوحة الوجوه ── */

final Map<String, int> _roomEmojiLookup = () {
  final lookup = <String, int>{};
  for (var i = 0; i < roomEmojiCharacters.length; i++) {
    final character = roomEmojiCharacters[i];
    lookup[character] = i + 1;
    // نفس الحرف بدون محدِّد الشكل (بعض الكيبوردات ترسله بدونه).
    final bare = character.replaceAll('️', '');
    if (bare.isNotEmpty) lookup.putIfAbsent(bare, () => i + 1);
  }
  return lookup;
}();

/* ═══ السمايلات كرموز «:رقم.» (مثل المرجع) ═══
 * السمايل ينكتب بالنص كرمز :1. :2. … :380. وينعرض صورته. الرمز وحدة وحدة:
 * إذا انمسح منه أي حرف ينمسح كله، والمؤشر ما يوكف بنصه. */
String roomEmojiCode(int number) => ':$number.';

final RegExp _roomEmojiCodePattern = RegExp(r':(\d{1,3})\.');

int? _roomEmojiCodeNumber(Match match) {
  final number = int.tryParse(match.group(1) ?? '');
  if (number == null || !isRoomEmojiCode(number)) return null;
  return number;
}

/// مواقع رموز السمايلات الصحيحة بالنص.
List<TextRange> roomEmojiCodeRanges(String text) => <TextRange>[
  for (final match in _roomEmojiCodePattern.allMatches(text))
    if (_roomEmojiCodeNumber(match) != null)
      TextRange(start: match.start, end: match.end),
];

/// يخلي رمز السمايل وحدة وحدة بحقل الكتابة: مسح أي حرف منه يمسحه كله،
/// والمؤشر ينط برا الرمز إذا وكف بنصه.
class RoomEmojiCodeFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final oldText = oldValue.text;
    final newText = newValue.text;
    if (newText.length < oldText.length) {
      var prefix = 0;
      final maxPrefix = newText.length;
      while (prefix < maxPrefix &&
          oldText.codeUnitAt(prefix) == newText.codeUnitAt(prefix)) {
        prefix++;
      }
      // الحذف بالعادة يكون جوّه المؤشر القديم — نخلي الجزء المحذوف ينتهي
      // عند المؤشر حتى ما نغلط إذا الحروف متكررة.
      final caret = oldValue.selection.isValid
          ? oldValue.selection.end.clamp(0, oldText.length)
          : oldText.length;
      final removedLen = oldText.length - newText.length;
      var start = prefix;
      if (newText == oldText.replaceRange(
            (caret - removedLen).clamp(0, oldText.length),
            caret,
            '',
          ) &&
          caret - removedLen >= 0) {
        start = caret - removedLen;
      }
      var suffix = 0;
      while (suffix < newText.length - start &&
          suffix < oldText.length - start &&
          oldText.codeUnitAt(oldText.length - 1 - suffix) ==
              newText.codeUnitAt(newText.length - 1 - suffix)) {
        suffix++;
      }
      var removeStart = start;
      var removeEnd = oldText.length - suffix;
      final inserted = newText.substring(start, newText.length - suffix);
      var changed = false;
      for (final range in roomEmojiCodeRanges(oldText)) {
        if (range.start < removeEnd && range.end > removeStart) {
          if (range.start < removeStart) {
            removeStart = range.start;
            changed = true;
          }
          if (range.end > removeEnd) {
            removeEnd = range.end;
            changed = true;
          }
        }
      }
      if (changed) {
        final text = oldText.replaceRange(removeStart, removeEnd, inserted);
        return TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(
            offset: removeStart + inserted.length,
          ),
        );
      }
      return newValue;
    }
    final selection = newValue.selection;
    if (selection.isValid && selection.isCollapsed) {
      for (final range in roomEmojiCodeRanges(newText)) {
        if (selection.baseOffset > range.start &&
            selection.baseOffset < range.end) {
          return newValue.copyWith(
            selection: TextSelection.collapsed(offset: range.end),
          );
        }
      }
    }
    return newValue;
  }
}

final RegExp _roomEmojiPattern = () {
  final keys = _roomEmojiLookup.keys.toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  return RegExp(
    [r':\d{1,3}\.', ...keys.map(RegExp.escape)].join('|'),
    unicode: true,
  );
}();

/// يقسّم النص: الحروف العادية نص، والوجوه المعروفة صورها من assets/emoji.
List<InlineSpan> roomEmojiInlineSpans(
  String text, {
  required double emojiSize,
  TextStyle? style,
  // «السمايلات غير مفعلة» بالغرفة (v6.59.61): السمايل يطلع بالعام اختصاره
  // بس (مثلاً «:10.») بدل الصورة.
  bool asText = false,
}) {
  if (text.isEmpty) return const <InlineSpan>[];
  final spans = <InlineSpan>[];
  var cursor = 0;
  for (final match in _roomEmojiPattern.allMatches(text)) {
    final raw = match.group(0) ?? '';
    int? number;
    if (raw.startsWith(':')) {
      final value = int.tryParse(raw.substring(1, raw.length - 1));
      if (value != null && isRoomEmojiCode(value)) {
        number = value;
      }
    } else {
      number = _roomEmojiLookup[raw];
    }
    if (number == null) continue;
    if (match.start > cursor) {
      spans.add(UntranslatedTextSpan(text: text.substring(cursor, match.start), style: style));
    }
    if (asText) {
      spans.add(UntranslatedTextSpan(text: ':$number.', style: style));
      cursor = match.end;
      continue;
    }
    // سمايلات كلاسيك: الملف المتحرك، وبحجم مجموعته (بسطر المعاينة الصغير
    // نفس حجم السمايل العادي حتى ما يكبر السطر).
    final group = roomSmileyGroupOf(number);
    final size = group == null || emojiSize < 24
        ? emojiSize
        : emojiSize * group.scale;
    spans.add(
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 1),
          child: Image.asset(
            group == null ? roomEmojiAsset(number) : roomSmileyAsset(number),
            width: size,
            height: size,
            fit: group == null ? null : BoxFit.contain,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
          ),
        ),
      ),
    );
    cursor = match.end;
  }
  if (cursor < text.length) {
    // كلام الناس ما يتترجم (يبقى مثل ما كتبوه حتى بالإنكليزي).
    spans.add(UntranslatedTextSpan(text: text.substring(cursor), style: style));
  }
  return spans;
}
