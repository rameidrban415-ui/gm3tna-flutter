import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;
import 'package:flutter/services.dart';

import 'ref_dialog.dart';
import 'rooh_text.dart';
import 'voice_client.dart';

/* ═══════════ الصورة المؤقتة (تدمير ذاتي) بالعام ═══════════
 *
 * المستخدم: «من اختار صورة اكدر اخليها تدمير ذاتي — مؤقتة تنرسل بالعام،
 * من يضغطون عليها تنفتح مثلا ٢٠ ثانية وتتدمر الصورة تنحذف، ومحد يكدر
 * ياخذلها سكرين، وبس مرة وحدة يكدر يفتحها الشخص».
 *
 *  • الإرسال: «...» ← «صورة مؤقتة» ← تختار الصورة والمدة.
 *  • بالعام تطلع فقاعة «صورة مؤقتة — اضغط للفتح». الصورة نفسها ما توصل
 *    ويا العام؛ تنطلب من السيرفر لمن تنضغط، وهو يعطيها مرة وحدة لكل جهاز.
 *  • تنعرض بشاشة سودة كاملة ويا عداد، ولمن يخلص الوقت (أو تنسد) تنمسح
 *    وما ترجع تنفتح. وقت العرض السكرين وتسجيل الشاشة ممنوعين (أندرويد).
 */

/// منع السكرين وتسجيل الشاشة (FLAG_SECURE) — أندرويد بس.
class SecureScreen {
  SecureScreen._();

  static const MethodChannel _channel = MethodChannel('rooh/keepalive');
  static int _holders = 0;

  static Future<void> _apply(bool on) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('secureScreen', {'on': on});
    } catch (_) {}
  }

  static Future<void> acquire() async {
    _holders += 1;
    if (_holders == 1) await _apply(true);
  }

  static Future<void> release() async {
    if (_holders == 0) return;
    _holders -= 1;
    if (_holders == 0) await _apply(false);
  }
}

/// المدد اللي يختار منها المرسل (بالثواني).
const List<int> kEphemeralSecondsChoices = <int>[5, 10, 20, 30, 60];
const int kEphemeralDefaultSeconds = 20;

/// يسأل المرسل كم ثانية تنعرض الصورة. null = لغى.
Future<int?> pickEphemeralSeconds(BuildContext context) {
  return showModalBottomSheet<int>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
    ),
    builder: (ctx) {
      var selected = kEphemeralDefaultSeconds;
      return StatefulBuilder(
        builder: (ctx, setLocal) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  textDirection: TextDirection.rtl,
                  children: [
                    Icon(
                      Icons.local_fire_department_rounded,
                      color: Color(0xFFE5532D),
                      size: 26,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'صورة مؤقتة (تدمير ذاتي)',
                        textDirection: TextDirection.rtl,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF151515),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'كل شخص يفتحها مرة وحدة بس، تنعرض المدة اللي تختارها وبعدين '
                  'تتدمر، والسكرين ممنوع وقت تنعرض.',
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.5,
                    color: Color(0xFF666666),
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  textDirection: TextDirection.rtl,
                  children: [
                    for (final seconds in kEphemeralSecondsChoices)
                      ChoiceChip(
                        label: Text('$seconds ثانية'),
                        selected: selected == seconds,
                        onSelected: (_) => setLocal(() => selected = seconds),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => Navigator.of(ctx).pop(selected),
                  icon: const Icon(Icons.send_rounded),
                  label: const Text('اختيار الصورة'),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// فقاعة الصورة المؤقتة بالعام (مكان الصورة).
class EphemeralChatBubble extends StatefulWidget {
  const EphemeralChatBubble({
    super.key,
    required this.client,
    this.message,
    required this.mine,
    this.messageId = '',
    this.seconds = 0,
    this.expired = false,
    this.pending = false,
  });

  final VoiceClient? client;

  /// رسالة العام. بالخاص null — وقتها [messageId] و[seconds] (v6.58.90).
  final ChatMessage? message;
  final bool mine;

  /// معرّف الصورة بالسيرفر (الخاص: ephemeralId).
  final String messageId;
  final int seconds;

  /// السيرفر كال انفتحت أو انتهت (سجل الخاص بعد إعادة الاتصال).
  final bool expired;

  /// بالخاص: بعدها ما وصلت السيرفر.
  final bool pending;

  String get id => message?.id ?? messageId;

  @override
  State<EphemeralChatBubble> createState() => _EphemeralChatBubbleState();
}

class _EphemeralChatBubbleState extends State<EphemeralChatBubble> {
  bool _opening = false;

  int get _seconds {
    final seconds = widget.message?.ephemeralSeconds ?? widget.seconds;
    return seconds > 0 ? seconds : kEphemeralDefaultSeconds;
  }

  Future<void> _open() async {
    final client = widget.client;
    if (client == null || widget.mine || _opening || widget.id.isEmpty) return;
    final state = client.ephemeralState.value[widget.id];
    if (state != null) return;
    setState(() => _opening = true);
    final reply = await client.openEphemeral(widget.id);
    if (!mounted) return;
    setState(() => _opening = false);
    final error = (reply['error'] ?? '').toString();
    if (error.isNotEmpty) {
      await showRefNotice(
        context,
        (reply['message'] ?? 'تعذر فتح الصورة').toString(),
      );
      return;
    }
    // السيرفر الجديد: الصورة انسحبت بطلب لحاله (bytes)؛ القديم: base64.
    Uint8List bytes;
    final fetched = reply['bytes'];
    if (fetched is Uint8List) {
      bytes = fetched;
    } else {
      try {
        bytes = base64Decode((reply['media'] ?? '').toString());
      } catch (_) {
        bytes = Uint8List(0);
      }
    }
    if (bytes.isEmpty) {
      if (mounted) await showRefNotice(context, 'تعذر فتح الصورة');
      return;
    }
    final seconds = (reply['seconds'] as num?)?.toInt() ?? _seconds;
    if (!mounted) return;
    // منع السكرين يتفعّل قبل ما تنرسم الصورة، ويتشال بعد ما تختفي.
    await SecureScreen.acquire();
    try {
      if (!mounted) return;
      await Navigator.of(context, rootNavigator: true).push<void>(
        PageRouteBuilder<void>(
          opaque: true,
          transitionDuration: const Duration(milliseconds: 120),
          reverseTransitionDuration: const Duration(milliseconds: 120),
          pageBuilder: (_, _, _) =>
              EphemeralImageViewer(bytes: bytes, seconds: seconds),
          transitionsBuilder: (_, animation, _, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
      );
      // ننتظر حركة الإغلاق تخلص قبل ما نرجّع السكرين.
      await Future<void>.delayed(const Duration(milliseconds: 200));
    } finally {
      await SecureScreen.release();
    }
  }

  @override
  Widget build(BuildContext context) {
    final client = widget.client;
    final listenable =
        client?.ephemeralState ?? ValueNotifier<Map<String, String>>(const {});
    return ValueListenableBuilder<Map<String, String>>(
      valueListenable: listenable,
      builder: (context, states, _) {
        final state =
            states[widget.id] ?? (widget.expired ? 'expired' : null);
        final done = state != null;
        final privateChat = widget.message == null;
        final title = widget.mine
            ? 'أرسلت صورة مؤقتة'
            : state == 'expired'
            ? 'انتهت الصورة المؤقتة'
            : done
            ? 'تم فتح الصورة المؤقتة'
            : 'صورة مؤقتة';
        final subtitle = widget.mine
            ? (widget.pending
                  ? 'جاري الإرسال…'
                  : privateChat
                  ? (widget.expired
                        ? 'انفتحت أو انتهت — تدمرت'
                        : 'تنفتح مرة وحدة · $_seconds ثانية')
                  : 'تنفتح مرة وحدة لكل شخص · $_seconds ثانية')
            : done
            ? 'تدمرت — ما تنفتح مرة ثانية'
            : 'اضغط للفتح · $_seconds ثانية · مرة وحدة';
        final active = !widget.mine && !done;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: active ? () => unawaited(_open()) : null,
          child: Container(
            constraints: const BoxConstraints(minWidth: 200, maxWidth: 260),
            padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
            decoration: BoxDecoration(
              color: active ? const Color(0xFFFFF1EC) : const Color(0xFFF2F2F2),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: active
                    ? const Color(0xFFF2B8A6)
                    : const Color(0xFFDDDDDD),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              textDirection: TextDirection.rtl,
              children: [
                SizedBox(
                  width: 34,
                  height: 34,
                  child: _opening
                      ? const Padding(
                          padding: EdgeInsets.all(7),
                          child: CircularProgressIndicator(strokeWidth: 2.4),
                        )
                      : Icon(
                          done
                              ? Icons.visibility_off_rounded
                              : Icons.local_fire_department_rounded,
                          size: 30,
                          color: active
                              ? const Color(0xFFE5532D)
                              : const Color(0xFF9A9A9A),
                        ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        textDirection: TextDirection.rtl,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: active
                              ? const Color(0xFF1C1C1C)
                              : const Color(0xFF7A7A7A),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        textDirection: TextDirection.rtl,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF7A7A7A),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// عرض الصورة المؤقتة: شاشة سودة كاملة، عداد تنازلي، وتنسد لحالها.
/// السكرين ممنوع طول ما هي مفتوحة.
class EphemeralImageViewer extends StatefulWidget {
  const EphemeralImageViewer({
    super.key,
    required this.bytes,
    required this.seconds,
  });

  final Uint8List bytes;
  final int seconds;

  @override
  State<EphemeralImageViewer> createState() => _EphemeralImageViewerState();
}

class _EphemeralImageViewerState extends State<EphemeralImageViewer> {
  late int _left = widget.seconds.clamp(1, 600).toInt();
  Timer? _tick;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_left <= 1) {
        _close();
        return;
      }
      setState(() => _left -= 1);
    });
  }

  void _close() {
    if (_closed) return;
    _closed = true;
    _tick?.cancel();
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progress = _left / widget.seconds.clamp(1, 600);
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: Center(
                child: Image.memory(
                  widget.bytes,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const Text(
                    'تعذر عرض الصورة',
                    style: TextStyle(color: Colors.white70),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 10,
              left: 10,
              child: IconButton(
                onPressed: _close,
                icon: const Icon(Icons.close_rounded, color: Colors.white),
                iconSize: 30,
              ),
            ),
            Positioned(
              top: 12,
              right: 14,
              child: SizedBox(
                width: 46,
                height: 46,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: progress.clamp(0.0, 1.0).toDouble(),
                      strokeWidth: 3.5,
                      color: const Color(0xFFE5532D),
                      backgroundColor: Colors.white24,
                    ),
                    Text(
                      '$_left',
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
