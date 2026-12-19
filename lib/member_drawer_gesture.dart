double memberDrawerLeftForDrag({
  required double startingLeft,
  required double deltaX,
  required double drawerWidth,
}) {
  if (!drawerWidth.isFinite || drawerWidth <= 0) return 0;
  return (startingLeft + deltaX).clamp(-drawerWidth, 0.0).toDouble();
}

bool shouldKeepMemberDrawerOpen({
  required double currentLeft,
  required double drawerWidth,
  required double velocityX,
  double flingThreshold = 220,
}) {
  if (!drawerWidth.isFinite || drawerWidth <= 0) return false;
  if (velocityX >= flingThreshold) return true;
  if (velocityX <= -flingThreshold) return false;
  return currentLeft > -drawerWidth / 2;
}
