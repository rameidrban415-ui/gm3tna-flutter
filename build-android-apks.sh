#!/usr/bin/env bash
# بناء APK على لينكس/ماك. مثال:
#   ROOH_SERVER=ws://YOUR_SERVER_IP:8080/ws ./build-android-apks.sh
set -euo pipefail
cd "$(dirname "$0")"
: "${ROOH_SERVER:?حدد عنوان السيرفر: ROOH_SERVER=ws://IP:8080/ws}"
command -v flutter >/dev/null || { echo "Flutter غير مثبت أو غير مضاف إلى PATH"; exit 1; }
flutter pub get
flutter analyze --no-fatal-infos --no-fatal-warnings
# app-release.apk واحد يشتغل على كل الهواتف (ARM32 + ARM64)
flutter build apk --release --target-platform android-arm,android-arm64 \
  --tree-shake-icons "--dart-define=ROOH_SERVER=${ROOH_SERVER}"
echo "APK: $(pwd)/build/app/outputs/flutter-apk/app-release.apk"
