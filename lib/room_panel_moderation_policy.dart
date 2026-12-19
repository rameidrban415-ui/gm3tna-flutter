bool canPanelModerateRoomMember({required int rank, required String deviceId}) {
  return deviceId.trim().isNotEmpty && rank >= 0 && rank < 6;
}
