import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;

import 'ref_dialog.dart';
import 'registered_profile.dart';
import 'room_theme.dart';
import 'voice_client.dart';
import 'rooh_text.dart';

/// ═══════════ شاشة «Preview» لصورة الملف — مثل المرجع ═══════════
/// الصورة كبيرة بزوايا مدوّرة فوك خلفية مغبّشة منها، علم التبليغ،
/// التاريخ، «اضافة تعليق» (للأسماء المسجلة فقط)، و«التعليقات».
class PhotoPreviewPage extends StatefulWidget {
  const PhotoPreviewPage({
    super.key,
    required this.client,
    required this.imagePath,
    this.ownerDeviceId = '',
  });

  final VoiceClient client;
  final String imagePath;
  final String ownerDeviceId;

  @override
  State<PhotoPreviewPage> createState() => _PhotoPreviewPageState();
}

class _PhotoPreviewPageState extends State<PhotoPreviewPage> {
  final _comment = TextEditingController();
  final _commentFocus = FocusNode();
  List<Map<String, dynamic>> _comments = const [];
  int _at = 0;
  bool _loading = true;
  bool _sending = false;
  Timer? _refresh;

  /// التعليق للأسماء المسجلة فقط (ملف عادي أو ملكي).
  bool get _canComment {
    final client = widget.client;
    for (final m in client.members) {
      if (m.id == client.selfId || m.deviceId == client.selfDeviceId) {
        return m.registered;
      }
    }
    return false;
  }

  Future<void> _deleteComment(Map<String, dynamic> c) async {
    final ok = await showRefDialog<bool>(
      context,
      message: 'هل تريد حذف هذا التعليق ؟',
      actions: const [
        RefDialogAction<bool>('نعم', true),
        RefDialogAction<bool>('لا', false),
      ],
    );
    if (ok != true || !mounted) return;
    final r = await widget.client.deletePhotoComment(
      widget.imagePath,
      at: (c['at'] as num?)?.toInt() ?? 0,
      by: (c['by'] ?? '').toString(),
    );
    if (!mounted) return;
    _apply(r);
  }

  @override
  void initState() {
    super.initState();
    _commentFocus.addListener(() {
      if (mounted) setState(() {});
    });
    unawaited(_load());
    // تعليقات الآخرين تنزل وانت فاتح الصورة.
    _refresh = Timer.periodic(const Duration(seconds: 8), (_) {
      if (mounted && !_sending) unawaited(_load());
    });
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _comment.dispose();
    _commentFocus.dispose();
    super.dispose();
  }

  void _apply(Map<String, dynamic> r) {
    final raw = r['comments'];
    setState(() {
      _loading = false;
      _sending = false;
      _at = (r['at'] as num?)?.toInt() ?? _at;
      if (raw is List) {
        _comments = raw
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    });
    final error = (r['error'] ?? '').toString();
    if (error.isNotEmpty && mounted) showRefToast(context, error);
  }

  Future<void> _load() async {
    final r = await widget.client.photoMeta(widget.imagePath);
    if (mounted) _apply(r);
  }

  Future<void> _send() async {
    final text = _comment.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    final r = await widget.client.photoMeta(widget.imagePath, comment: text);
    if (!mounted) return;
    if ((r['error'] ?? '').toString().isEmpty) {
      _comment.clear();
      _commentFocus.unfocus();
    }
    _apply(r);
  }

  /// نافذة التبليغ مثل المرجع: «تبليغ» وأزرار نعم / لا / الغاء.
  Future<bool> _reportDialog(String question) =>
      showRefReportDialog(context, question);

  Future<void> _reportComment(Map<String, dynamic> c) async {
    final ok = await _reportDialog('هل تريد التبليغ عن هذا التعليق ؟');
    if (!ok || !mounted) return;
    final by = (c['by'] ?? '').toString();
    if (by.isNotEmpty) {
      widget.client.reportMember(
        by,
        'تبليغ عن تعليق: ${(c['text'] ?? '').toString()}',
      );
    }
    showRefToast(context, 'تم التبليغ');
  }

  Future<void> _report() async {
    final ok = await _reportDialog('هل تريد التبليغ عن هذه الصورة ؟');
    if (!ok || !mounted) return;
    if (widget.ownerDeviceId.isNotEmpty) {
      widget.client.reportMember(widget.ownerDeviceId, 'تبليغ عن صورة بالملف');
    }
    showRefToast(context, 'تم التبليغ');
  }

  static String _stamp(int ms) {
    if (ms <= 0) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int v) => v.toString().padLeft(2, '0');
    final hour12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final ampm = d.hour < 12 ? 'AM' : 'PM';
    // يوم/شهر/سنة مثل المرجع («16/11/2026 11:50:18 AM»).
    return '${two(d.day)}/${two(d.month)}/${d.year} '
        '$hour12:${two(d.minute)}:${two(d.second)} $ampm';
  }

  Widget _bar(BuildContext context) {
    final theme = activeRoomTheme;
    final text = theme.barTextColor;
    return Material(
      color: theme.interfaceColor,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 50,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              children: [
                InkWell(
                  onTap: () => Navigator.of(context).maybePop(),
                  child: SizedBox(
                    width: 54,
                    height: 46,
                    child: Center(
                      child: Image.asset(
                        'assets/reference_icons/back.png',
                        width: 32,
                        height: 32,
                      ),
                    ),
                  ),
                ),
                Container(
                  width: 1,
                  height: 30,
                  color: text.withValues(alpha: .35),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      'Preview',
                      style: TextStyle(
                        color: text,
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                Container(
                  width: 1,
                  height: 30,
                  color: text.withValues(alpha: .35),
                ),
                const SizedBox(width: 54),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(IconData icon, String label) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 26, 14, 10),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        children: [
          Icon(icon, size: 24, color: const Color(0xFF444444)),
          const SizedBox(width: 8),
          Text(
            label,
            style: const TextStyle(
              fontSize: 22,
              color: Color(0xFF444444),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    final url = registeredProfileImageUrl(
      widget.imagePath,
      widget.client.httpBase,
    );
    final width = MediaQuery.sizeOf(context).width;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(50),
        child: _bar(context),
      ),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          SizedBox(
            height: width + 72,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (url.isNotEmpty)
                  ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                    child: Image.network(
                      url,
                      webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          const ColoredBox(color: Color(0xFF555555)),
                    ),
                  ),
                // ظل غامق خفيف فوك الخلفية المغبشة مثل المرجع.
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x66000000), Color(0x11000000)],
                    ),
                  ),
                ),
                Positioned(
                  left: 10,
                  right: 10,
                  top: 36,
                  height: width - 20,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: InteractiveViewer(
                      child: url.isEmpty
                          ? const ColoredBox(color: Color(0xFF888888))
                          : Image.network(
                              url,
                              webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                              // الصورة كاملة بلا قص (الطويلة أو العريضة تبين
                              // كلها فوك الخلفية المغبشة).
                              fit: BoxFit.contain,
                              width: double.infinity,
                              height: double.infinity,
                              errorBuilder: (_, _, _) => const Center(
                                child: Icon(
                                  Icons.broken_image_outlined,
                                  color: Colors.white,
                                  size: 48,
                                ),
                              ),
                            ),
                    ),
                  ),
                ),
                Positioned(
                  right: 20,
                  bottom: 20,
                  child: GestureDetector(
                    onTap: () => unawaited(_report()),
                    child: Image.asset(
                      'assets/reference_icons/flag.png',
                      width: 24,
                      height: 24,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            decoration: const BoxDecoration(
              color: Color(0xFFF7F7F7),
              boxShadow: [
                BoxShadow(
                  color: Color(0x22000000),
                  blurRadius: 8,
                  offset: Offset(0, -2),
                ),
              ],
            ),
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 30),
            alignment: Alignment.centerLeft,
            child: Text(
              _loading ? '…' : _stamp(_at),
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Color(0xFF222222),
              ),
            ),
          ),
          _sectionTitle(Icons.chat_bubble_rounded, 'اضافة تعليق'),
          if (_canComment)
            // مثل المرجع: مربع «أضف تعليق» بإطار أخضر مزرق؛ من تضغط عليه
            // الإطار يصير برتقالي ويطلع زر «اضافة» الأخضر تحته بعرض المربع.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _comment,
                    focusNode: _commentFocus,
                    maxLength: 300,
                    minLines: 1,
                    maxLines: 3,
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF333333),
                    ),
                    decoration: InputDecoration(
                      hintText: 'أضف تعليق',
                      hintStyle: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF555555),
                      ),
                      counterText: '',
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 13,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                        borderSide: const BorderSide(
                          color: Color(0xFF4A8A8A),
                          width: 1.6,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                        borderSide: const BorderSide(
                          color: Color(0xFFE09A12),
                          width: 1.8,
                        ),
                      ),
                    ),
                  ),
                  if (_commentFocus.hasFocus || _comment.text.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Material(
                      color: const Color(0xFF4CAF50),
                      borderRadius: BorderRadius.circular(5),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(5),
                        onTap: _sending ? null : () => unawaited(_send()),
                        child: SizedBox(
                          height: 46,
                          child: Center(
                            child: Text(
                              _sending ? '…' : 'اضافة',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: Text(
                  'متاح للاسماء المسجلة فقط',
                  style: TextStyle(
                    fontSize: 18,
                    color: Color(0xFF777777),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          _sectionTitle(Icons.forum_rounded, 'التعليقات'),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 30),
            child: _comments.isEmpty
                ? Container(
                    height: 62,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: const Color(0xFFDADADA)),
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.white, Color(0xFFEDEDED)],
                      ),
                    ),
                    child: Text(
                      _loading ? '…' : 'No comments',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF333333),
                      ),
                    ),
                  )
                : Column(
                    children: [
                      for (final c in _comments.reversed)
                        // بطاقة التعليق مثل المرجع: الاسم فوك يسار وية أيقونة
                        // الشخص، النص بالنص عريض، التاريخ جوّه يسار والعلم يمين.
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: const Color(0xFFDADADA)),
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Colors.white,
                                Colors.white,
                                Color(0xFFE4E4E4),
                              ],
                            ),
                          ),
                          child: Directionality(
                            textDirection: TextDirection.ltr,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.person,
                                      size: 21,
                                      color: Color(0xFF444444),
                                    ),
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(
                                        (c['name'] ?? '').toString(),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 16,
                                          color: Color(0xFF444444),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  child: Text(
                                    (c['text'] ?? '').toString(),
                                    textAlign: TextAlign.center,
                                    textDirection: TextDirection.rtl,
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF333333),
                                    ),
                                  ),
                                ),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        _stamp((c['at'] as num?)?.toInt() ?? 0),
                                        textDirection: TextDirection.ltr,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF444444),
                                        ),
                                      ),
                                    ),
                                    // مثل المرجع: سلة الحذف يمين لتعليقي
                                    // (أو إذا الصورة صورتي)، وعلم التبليغ
                                    // لتعليقات غيري.
                                    if (c['canDelete'] == true)
                                      GestureDetector(
                                        onTap: () =>
                                            unawaited(_deleteComment(c)),
                                        child: const Icon(
                                          Icons.delete,
                                          size: 24,
                                          color: Color(0xFF444444),
                                        ),
                                      )
                                    else
                                      GestureDetector(
                                        onTap: () =>
                                            unawaited(_reportComment(c)),
                                        child: Image.asset(
                                          'assets/reference_icons/flag.png',
                                          width: 22,
                                          height: 22,
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
