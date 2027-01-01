import 'package:material_ui/material_ui.dart';

const gm3tnaProductName = 'Gm3aTna';
const gm3tnaHomeTitle = 'Gm3tna.Chat';
const gm3tnaLogoAsset = 'assets/gm3tna_logo.png';
const gm3tnaTeal = Color(0xFF3A8182);
const gm3tnaDarkTeal = Color(0xFF245E60);
const gm3tnaSoftTeal = Color(0xFFDCEFEB);
const gm3tnaMutedTeal = Color(0xFF8FBFBB);

class Gm3tnaLogo extends StatefulWidget {
  const Gm3tnaLogo({super.key, required this.size, this.animated = false});
  final double size;
  final bool animated;
  @override
  State<Gm3tnaLogo> createState() => _Gm3tnaLogoState();
}

class _Gm3tnaLogoState extends State<Gm3tnaLogo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 1500),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }
  @override
  void didUpdateWidget(covariant Gm3tnaLogo oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }
  void _sync() {
    if (widget.animated && !(MediaQuery.maybeOf(context)?.disableAnimations ?? false)) {
      if (!_motion.isAnimating) _motion.repeat(reverse: true);
    } else {
      _motion.stop();
      _motion.value = 1;
    }
  }
  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: widget.size,
    child: AnimatedBuilder(
      animation: _motion,
      child: ClipOval(child: Image.asset(
        gm3tnaLogoAsset, fit: BoxFit.cover, filterQuality: FilterQuality.high,
        semanticLabel: gm3tnaProductName,
      )),
      builder: (context, child) {
        final progress = Curves.easeInOut.transform(_motion.value);
        return Transform.scale(
          scale: 0.94 + 0.06 * progress,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(
                color: const Color(0xFFE3BE6B).withValues(alpha: 0.10 + 0.13 * progress),
                blurRadius: 6 + 8 * progress,
              )],
            ),
            child: child,
          ),
        );
      },
    ),
  );
}
