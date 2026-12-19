import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;

import 'desktop_window.dart'
    show DesktopMovableWindow, DesktopWindowFrame, DesktopWindowTitleBar;
import 'ref_dialog.dart';
import 'room_theme.dart';
import 'rooh_text.dart';
import 'i18n.dart';

/// رقم النسخة اللي يطلع بصفحة «عن البرنامج».
const String kAppVersionLabel = '6.59.85';

/// صفحة «عن البرنامج» بنفس ترتيب المرجع: شريط بلون البرنامج وسهم رجوع،
/// الشعار بدائرة، اسم البرنامج والنسخة والحقوق بالنص، وتحتها ثلاث أزرار
/// رمادية بكلام أزرق.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const _ink = Color(0xFF555555);

  @override
  Widget build(BuildContext context) {
    RoomTheme.watch(context);
    final bar = activeRoomTheme.interfaceColor;
    return Directionality(
      textDirection: roohUiDirection,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F4F4),
        appBar: AppBar(
          backgroundColor: bar,
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: true,
          automaticallyImplyLeading: false,
          title: const Text(
            'عن البرنامج',
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          // السهم يسار مثل المرجع (الصفحة RTL فنحطه بـ actions).
          actions: [
            IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: Image.asset(
                'assets/settings_icons/back.png',
                width: 30,
                height: 30,
              ),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Center(
              child: Container(
                width: 100,
                height: 100,
                padding: const EdgeInsets.all(8),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [Colors.white, Color(0xFFD8D8D8)],
                    stops: [0.62, 1],
                  ),
                  boxShadow: [
                    BoxShadow(color: Color(0x33000000), blurRadius: 6),
                  ],
                ),
                // شعار بسيط خاص بملتقانا الصوتي (فقاعة بلون البرنامج وبيها مايك).
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: bar,
                  ),
                  child: const Icon(
                    Icons.mic_rounded,
                    color: Colors.white,
                    size: 46,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'ملتقانا الصوتي - غرف صوت وكاميرا\n'
              'Version : $kAppVersionLabel\n'
              'All rights reserved 2026.',
              textAlign: TextAlign.center,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontSize: 17,
                height: 1.35,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 40),
            _button(
              context,
              'تقييم التطبيق',
              'شكراً لك! قيّم البرنامج من متجر التطبيقات اللي نزّلته منه.',
            ),
            _button(
              context,
              'شروط الاستخدام',
              'باستخدامك للبرنامج توافق على احترام باقي المستخدمين، وعدم نشر '
                  'محتوى مسيء أو مخالف، والالتزام بقرارات مشرفي الغرف والدعم الفني.',
            ),
            _button(
              context,
              'الإشعارات القانونية',
              'جميع الحقوق محفوظة لملتقانا 2026. المحتوى اللي ينشره '
                  'المستخدمون يتحمّلون مسؤوليته.',
            ),
          ],
        ),
      ),
    );
  }

  Widget _button(BuildContext context, String label, String body) => Center(
    child: Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Material(
        color: const Color(0xFFE6E6E6),
        elevation: 2,
        shadowColor: Colors.black38,
        child: InkWell(
          onTap: () => showRefNotice(context, body),
          child: SizedBox(
            width: 144,
            height: 39,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF2B39C9),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/* ═══ «معلومات» بالحاسبة — مثل نافذة About مال لقانا (v6.59.63) ═══
 * نافذة صغيرة بيضة: الشعار بدائرة يسار، يمينه اسم البرنامج والنسخة
 * والدعم، تحت خط وبيه حقوق النشر يسار وزر OK يمين. */
Future<void> showDesktopAbout(BuildContext context) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierColor: const Color(0x14000000),
    barrierLabel: 'معلومات',
    pageBuilder: (ctx, _, _) => const _DesktopAboutWindow(),
  );
}

class _DesktopAboutWindow extends StatelessWidget {
  const _DesktopAboutWindow();

  static const _ink = Color(0xFF111111);

  @override
  Widget build(BuildContext context) {
    return Center(
      child: DesktopMovableWindow(
        child: Material(
          type: MaterialType.transparency,
          child: DesktopWindowFrame(
            width: 440,
            height: 210,
            child: Column(
              children: [
                const DesktopWindowTitleBar(title: 'معلومات'),
                Expanded(
                  child: ColoredBox(
                    color: Colors.white,
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 14, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  Container(
                                    width: 96,
                                    height: 96,
                                    padding: const EdgeInsets.all(6),
                                    decoration: const BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: RadialGradient(
                                        colors: [
                                          Colors.white,
                                          Color(0xFFD0D0D0),
                                        ],
                                        stops: [0.6, 1],
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Color(0x33000000),
                                          blurRadius: 4,
                                        ),
                                      ],
                                    ),
                                    child: ClipOval(
                                      child: Image.asset(
                                        'assets/reference_icons/logo256.png',
                                        fit: BoxFit.contain,
                                        filterQuality: FilterQuality.medium,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  const Expanded(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          'ملتقانا الصوتي - غرف صوت وكاميرا',
                                          textAlign: TextAlign.center,
                                          textDirection: TextDirection.rtl,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: _ink,
                                          ),
                                        ),
                                        SizedBox(height: 8),
                                        Text(
                                          'Version : $kAppVersionLabel',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: _ink,
                                          ),
                                        ),
                                        SizedBox(height: 8),
                                        Text(
                                          'Mltqana',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: _ink,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Divider(height: 14, color: Color(0xFFBDBDBD)),
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    '© Copyright 2026, Mltqana',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: _ink,
                                    ),
                                  ),
                                ),
                                MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: GestureDetector(
                                    onTap: () => Navigator.of(context).pop(),
                                    child: Container(
                                      width: 80,
                                      height: 26,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        gradient: const LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            Color(0xFFFFFFFF),
                                            Color(0xFFE6E6E6),
                                          ],
                                        ),
                                        border: Border.all(
                                          color: const Color(0xFF9C9C9C),
                                        ),
                                        borderRadius: BorderRadius.circular(3),
                                      ),
                                      child: const Text(
                                        'OK',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: _ink,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
