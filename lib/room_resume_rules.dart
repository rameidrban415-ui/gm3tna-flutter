bool shouldResumeSavedRoom({
  required bool wasInRoom,
  required String roomId,
  required String displayName,
}) {
  return wasInRoom &&
      roomId.trim().isNotEmpty &&
      displayName.trim().length >= 2;
}
