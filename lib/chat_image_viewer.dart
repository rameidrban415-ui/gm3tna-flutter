import 'package:material_ui/material_ui.dart' hide Text, InputDecoration;
import 'package:flutter/services.dart';
import 'rooh_text.dart';

/// فتح صورة العام أو الخاص بشاشة كاملة.
///
/// المستخدم: «الصور يلي تنزل ب العام او بالخاص من انقر عليها تفتح ومن اريد
/// اسدها اكو X اضغط عليه وينسد». التكبير بالأصابع شغّال، والسدّ من زر X
/// (أو زر الرجوع بالموبايل) — النقر على الصورة ما يسدها حتى ما تنسد بالغلط
/// وانت تكبّر أو تحرّك.
Future<void> openChatImageViewer(BuildContext context, Uint8List bytes) {
  if (bytes.isEmpty) return Future<void>.value();
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.black,
      transitionDuration: const Duration(milliseconds: 180),
      reverseTransitionDuration: const Duration(milliseconds: 140),
      pageBuilder: (_, _, _) => ChatImageViewer(bytes: bytes),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );
}

class ChatImageViewer extends StatelessWidget {
  const ChatImageViewer({super.key, required this.bytes});

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Material(
        color: Colors.black,
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 5,
                child: Center(
                  child: Image.memory(
                    bytes,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => const Text(
                      'تعذر عرض الصورة',
                      style: TextStyle(color: Colors.white70, fontSize: 15),
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Align(
                alignment: AlignmentDirectional.topEnd,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Material(
                    color: Colors.white.withValues(alpha: 0.16),
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => Navigator.of(context).maybePop(),
                      child: const SizedBox(
                        width: 44,
                        height: 44,
                        child: Icon(
                          Icons.close_rounded,
                          color: Colors.white,
                          size: 28,
                          semanticLabel: 'إغلاق',
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
