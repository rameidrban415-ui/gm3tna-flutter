import 'package:material_ui/material_ui.dart';

/// حركة فتح الصفحات مثل فيديو المرجع (أندرويد بالعربي):
/// الصفحة الجديدة تدخل منزلقة من اليسار، والصفحة اللي وراها تزحف شوية
/// لليمين (~20%)، وبالرجوع العكس — ~300ms تبطئ بالآخر.
class RefSlidePageTransitionsBuilder extends PageTransitionsBuilder {
  const RefSlidePageTransitionsBuilder();

  /// «اريد كل الواجهات تسرعة» (v6.58.91): نفس الانزلاق بس أسرع (قبل ٣٢٠).
  @override
  Duration get transitionDuration => const Duration(milliseconds: 220);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return RefSlidePageTransition(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      child: child,
    );
  }
}

class RefSlidePageTransition extends StatelessWidget {
  const RefSlidePageTransition({
    super.key,
    required this.animation,
    required this.secondaryAnimation,
    required this.child,
  });

  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final Widget child;

  /// كم تزحف الصفحة اللي وراها.
  static const double parallax = 0.2;

  @override
  Widget build(BuildContext context) {
    // بالعربي تدخل من اليسار؛ بالإنكليزي من اليمين (نفس الأندرويد).
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final enterFrom = rtl ? -1.0 : 1.0;
    final primary = Tween<Offset>(
      begin: Offset(enterFrom, 0),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: animation,
        curve: Curves.fastOutSlowIn,
        reverseCurve: Curves.fastOutSlowIn.flipped,
      ),
    );
    final secondary = Tween<Offset>(
      begin: Offset.zero,
      end: Offset(-enterFrom * parallax, 0),
    ).animate(
      CurvedAnimation(
        parent: secondaryAnimation,
        curve: Curves.fastOutSlowIn,
        reverseCurve: Curves.fastOutSlowIn.flipped,
      ),
    );
    return SlideTransition(
      position: secondary,
      transformHitTests: false,
      child: SlideTransition(position: primary, child: child),
    );
  }
}

/// صفحة تنفتح وتتسكر بلا أي حركة (مثل قائمة الخاص بالمرجع — تتبدل فوراً).
class RefInstantPageRoute<T> extends PageRouteBuilder<T> {
  RefInstantPageRoute({required WidgetBuilder builder, super.settings})
    : super(
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (context, animation, secondaryAnimation) =>
            builder(context),
      );
}
