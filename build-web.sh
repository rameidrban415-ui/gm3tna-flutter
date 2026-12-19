#!/usr/bin/env bash
# نسخة الويب الكاملة (نفس التطبيق بكل الأيقونات) — تنفتح من https://IP/web/
# تنبني بـ app/build/web — ارفعها من مدير السيرفر ← «نسخة الويب».
# بدون ROOH_SERVER: تتصل بنفس السيرفر اللي فتحها. ولا ملف من خارج السيرفر.
set -euo pipefail
cd "$(dirname "$0")"
command -v flutter >/dev/null || { echo "Flutter غير مثبت أو غير مضاف إلى PATH"; exit 1; }
flutter pub get
flutter build web --release --base-href /web/ --no-web-resources-cdn --tree-shake-icons
echo "تم: نسخة الويب بـ $(pwd)/build/web"
echo "ارفعها من مدير السيرفر («نسخة الويب») وافتح: https://IP_السيرفر/web/"
