import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;

import 'ref_dialog.dart';
import 'room_theme.dart';
import 'voice_client.dart';
import 'rooh_text.dart';
import 'i18n.dart';
import 'desktop_flag.dart';
import 'desktop_window.dart';

/// «تغيير كلمة المرور» لحساب الغرفة — نفس الصورة المرجعية: شريط رمادي بسهم
/// رجوع والعنوان، ثلاث حقول بعناوين فوقها، «اظهار الحروف»، وشريط سفلي
/// بزرين «تغيير» و«الغاء».
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, required this.client});
  final VoiceClient client;

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  // الواجهة تاخذ لون الغرفة (مثل «تعديل ملفي»): الشريط بلون الغرفة،
  // الصفحة فاتحة منه، والحقول بيضة.
  Color get _bar => activeRoomTheme.interfaceColor;
  Color get _page => Color.lerp(Colors.white, _bar, .14)!;
  Color get _button => Color.lerp(_bar, Colors.black, .22)!;

  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _show = false;
  bool _busy = false;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final current = _current.text;
    final next = _next.text;
    String problem = '';
    if (current.isEmpty || next.isEmpty || _confirm.text.isEmpty) {
      problem = 'املأ كل الحقول';
    } else if (next != _confirm.text) {
      problem = 'تأكيد كلمة المرور الجديدة ما يطابق';
    } else if ((widget.client.myRank != 7 && next.length < 8) || next.contains(' ')) {
      problem = 'كلمة المرور الجديدة لازم 8 أحرف على الأقل بدون فراغات';
    }
    if (problem.isNotEmpty) {
      await showRefNotice(context, problem);
      return;
    }
    setState(() => _busy = true);
    final result = await widget.client.changeOwnPassword(current, next);
    if (!mounted) return;
    setState(() => _busy = false);
    await showRefNotice(
      context,
      (result['message'] ?? (result['ok'] == true ? 'تم' : 'تعذر التغيير'))
          .toString(),
    );
    if (result['ok'] == true && mounted) Navigator.of(context).pop();
  }

  Widget _field(String label, TextEditingController controller) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 2),
        child: Text(
          label,
          textAlign: TextAlign.right,
          style: const TextStyle(fontSize: 17, color: Color(0xFF222222)),
        ),
      ),
      Container(
        height: 52,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFC6C6C6), width: 1.6),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.centerRight,
        child: TextField(
          controller: controller,
          obscureText: !_show,
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.left,
          style: const TextStyle(fontSize: 17),
          decoration: InputDecoration(
            hintText: label,
            hintStyle: const TextStyle(
              fontSize: 17,
              color: Color(0xFFC4C4C4),
            ),
            hintTextDirection: TextDirection.rtl,
            // بلا تعبئة الثيم العام: المربع أبيض نظيف.
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            isDense: true,
          ),
        ),
      ),
    ],
  );

  Widget _barButton(String label, VoidCallback? onTap) => SizedBox(
    width: 140,
    height: 48,
    child: FilledButton(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: _button,
        disabledBackgroundColor: _button.withValues(alpha: 0.6),
        foregroundColor: Colors.white,
        padding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      child: Text(label, style: const TextStyle(fontSize: 19)),
    ),
  );

  /* ═══ الحاسبة (Capture18) — v6.59.61 «واجهات تغيير كلمة السر هيج» ═══
   * نافذة بيضة صغيرة: «تغيير كلمة المرور» و× حمرة، ثلاث سطور (العنوان يسار
   * والمربع يمين بشريط رمادي صغير بأوله)، «اظهار الحروف»، وتحت يمين
   * «الغاء» و«تغيير». */
  Widget _deskBox(TextEditingController controller) => Container(
    height: 24,
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: const Color(0xFF7A7A7A)),
    ),
    child: Row(
      textDirection: TextDirection.ltr,
      children: [
        Container(
          width: 6,
          margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 3),
          color: const Color(0xFFDDDDDD),
        ),
        Expanded(
          child: TextField(
            controller: controller,
            obscureText: !_show,
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.left,
            textAlignVertical: TextAlignVertical.center,
            style: const TextStyle(fontSize: 12.5, color: Color(0xFF111111)),
            onSubmitted: (_) => _submit(),
            decoration: const InputDecoration(
              isDense: true,
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _deskButton(String label, VoidCallback? onTap) => MouseRegion(
    cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 76,
        height: 27,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFFFFF), Color(0xFFE3E3E3)],
          ),
          border: Border.all(color: const Color(0xFF9A9A9A)),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: onTap == null
                ? const Color(0xFF9A9A9A)
                : const Color(0xFF111111),
          ),
        ),
      ),
    ),
  );

  Widget _desktopBuild() {
    Widget row(String label, TextEditingController controller) => SizedBox(
      height: 30,
      child: Row(
        textDirection: TextDirection.ltr,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              '$label :',
              maxLines: 1,
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 12, color: Color(0xFF222222)),
            ),
          ),
          Expanded(child: _deskBox(controller)),
        ],
      ),
    );
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: const DesktopWindowTitleBar(title: 'تغيير كلمة المرور'),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Column(
          children: [
            row('كلمة المرور الحالية', _current),
            row('كلمة المرور الجديدة', _next),
            row('تأكيد كلمة المرور', _confirm),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: 108),
                child: InkWell(
                  onTap: () => setState(() => _show = !_show),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    textDirection: TextDirection.ltr,
                    children: [
                      Icon(
                        _show ? Icons.check_box : Icons.check_box_outline_blank,
                        size: 17,
                        color: const Color(0xFF333333),
                      ),
                      const SizedBox(width: 5),
                      const Text(
                        'اظهار الحروف',
                        style: TextStyle(fontSize: 12, color: Color(0xFF222222)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const Spacer(),
            Row(
              textDirection: TextDirection.ltr,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _deskButton('الغاء', () => Navigator.of(context).pop()),
                const SizedBox(width: 12),
                _deskButton(_busy ? '...' : 'تغيير', _busy ? null : _submit),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (roohDesktop) return _desktopBuild();
    return Scaffold(
      backgroundColor: _page,
      // الحاسبة (Capture18): نافذة Lgana صغيرة.
      appBar: roohDesktop
          ? const DesktopWindowTitleBar(title: 'تغيير كلمة المرور')
          : AppBar(
        backgroundColor: _bar,
        foregroundColor: activeRoomTheme.barTextColor,
        elevation: 0,
        centerTitle: true,
        toolbarHeight: 66,
        title: const Text(
          'تغيير كلمة المرور',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
      ),
      body: Directionality(
        textDirection: roohUiDirection,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 20),
          children: [
            _field('كلمة المرور الحالية', _current),
            _field('كلمة المرور الجديدة', _next),
            _field('تأكيد كلمة المرور الجديدة', _confirm),
            const SizedBox(height: 10),
            InkWell(
              onTap: () => setState(() => _show = !_show),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    const SizedBox(width: 6),
                    Text(
                      'اظهار الحروف',
                      style: TextStyle(
                        fontSize: 17,
                        color: Colors.grey.shade900,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Icon(
                      _show
                          ? Icons.check_box_outlined
                          : Icons.check_box_outline_blank,
                      color: const Color(0xFF333333),
                      size: 26,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: roohDesktop
          ? DesktopWindowFooter(
              buttons: [
                (_busy ? '...' : 'تغيير', _busy ? null : _submit),
                ('الغاء', () => Navigator.of(context).pop()),
              ],
            )
          : SafeArea(
        top: false,
        child: Container(
          height: 64,
          decoration: BoxDecoration(
            color: _bar,
            border: Border(
              top: BorderSide(
                color: Color.lerp(_bar, Colors.black, .14)!,
                width: 2,
              ),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Directionality(
            textDirection: roohUiDirection,
            child: Row(
              children: [
                _barButton(_busy ? '...' : 'تغيير', _busy ? null : _submit),
                const SizedBox(width: 10),
                _barButton('الغاء', () => Navigator.of(context).pop()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
