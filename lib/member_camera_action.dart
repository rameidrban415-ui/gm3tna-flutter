/// يحدد إذا كان من المناسب إظهار فعل مشاهدة كاميرا هذا العضو.
bool canOfferCameraWatch({
  required bool cameraOn,
  required bool isSelf,
  required String deviceId,
}) => cameraOn && !isSelf && deviceId.trim().isNotEmpty;
