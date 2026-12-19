@echo off
setlocal
chcp 65001 >nul
cd /d "%~dp0"

rem نسخة الويب الكاملة (نفس التطبيق بكل الأيقونات) — تنفتح من:
rem   https://IP_السيرفر/web/   (المايك بالمتصفح يحتاج https)
rem تنبني بـ app\build\web — ارفعها من المدير ← «نسخة الويب».
rem بدون ROOH_SERVER: نسخة الويب تتصل بنفس السيرفر اللي فتحها.
rem كل ملفات المحرك (CanvasKit والخطوط) من السيرفر نفسه — ولا شي خارجي.

where flutter >nul 2>nul
if errorlevel 1 (
  echo Flutter غير مثبت أو غير مضاف إلى PATH.
  pause
  exit /b 1
)

call flutter pub get
if errorlevel 1 goto :failed

call flutter build web --release --base-href /web/ --no-web-resources-cdn --tree-shake-icons
if errorlevel 1 goto :failed

echo.
echo تم: نسخة الويب صارت بـ app\build\web
echo ارفعها من مدير السيرفر ^(«نسخة الويب»^) وافتح https://IP/web/
pause
exit /b 0

:failed
echo.
echo فشل بناء نسخة الويب.
pause
exit /b 1
