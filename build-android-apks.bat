@echo off
setlocal
if not defined ROOH_SERVER set "ROOH_SERVER=wss://api.roohvoice.xyz/ws"
chcp 65001 >nul
cd /d "%~dp0"

where flutter >nul 2>nul
if errorlevel 1 (
  echo Flutter غير مثبت أو غير مضاف إلى PATH.
  pause
  exit /b 1
)

call flutter pub get
if errorlevel 1 goto :failed

if exist "build\app\outputs\flutter-apk\app-x86_64-release.apk" del /q "build\app\outputs\flutter-apk\app-x86_64-release.apk"

call flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64 --tree-shake-icons --build-number=120113 "--dart-define=ROOH_SERVER=%ROOH_SERVER%"
if errorlevel 1 goto :failed

call flutter build apk --release --target-platform android-arm,android-arm64 --tree-shake-icons --build-number=130113 "--dart-define=ROOH_SERVER=%ROOH_SERVER%"
if errorlevel 1 goto :failed

echo.
echo ملفات APK موجودة في:
echo %CD%\build\app\outputs\flutter-apk\
echo app-release.apk يعمل على ARM32 وARM64 بحجم أكبر قليلاً.
echo اختر app-arm64-v8a-release.apk أو app-armeabi-v7a-release.apk لحجم تنزيل أصغر.
pause
exit /b 0

:failed
echo فشل البناء. راجع رسالة Flutter أعلاه.
pause
exit /b 1
