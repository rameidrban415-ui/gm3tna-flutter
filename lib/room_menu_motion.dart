import 'package:material_ui/material_ui.dart';

/// Short, smooth transitions for in-room menus so actions respond immediately.
const AnimationStyle roomMenuAnimationStyle = AnimationStyle(
  curve: Curves.easeOutCubic,
  duration: Duration(milliseconds: 95),
  reverseCurve: Curves.easeInCubic,
  reverseDuration: Duration(milliseconds: 75),
);
