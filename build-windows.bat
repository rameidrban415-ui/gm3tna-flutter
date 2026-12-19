@echo off
setlocal
chcp 65001 >nul
cd /d "%~dp0"

where flutter >nul 2>nul
if errorlevel 1 (
  echo Flutter غير مثبت أو غير مضاف إلى PATH.
  pause
  exit /b 1
)

echo المتطلبات: Flutter 3.47 أو أحدث، CMake 3.23 أو أحدث، وVisual Studio Desktop development with C++.
call flutter --version
where cmake >nul 2>nul
if not errorlevel 1 cmake --version

if not exist "windows\CMakeLists.txt" (
  call flutter create --platforms=windows .
  if errorlevel 1 goto :failed
)

call flutter pub get
if errorlevel 1 goto :failed

if defined ROOH_SERVER (
  call flutter build windows --release "--dart-define=ROOH_SERVER=%ROOH_SERVER%"
) else (
  call flutter build windows --release
)
if errorlevel 1 goto :failed

echo.
echo تم البناء. انسخ مجلد Release كاملاً، ولا ترسل EXE وحده:
echo %CD%\build\windows\x64\runner\Release\
pause
exit /b 0

:failed
echo فشل البناء. تأكد من تثبيت Visual Studio مع Desktop development with C++.
pause
exit /b 1
