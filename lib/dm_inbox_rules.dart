bool shouldShowDmInboxEntry({
  required String deviceId,
  required String selfDeviceId,
  required Set<String> deleted,
  required int unread,
}) {
  if (deviceId.isEmpty || deviceId == selfDeviceId) return false;
  return !deleted.contains(deviceId) || unread > 0;
}
