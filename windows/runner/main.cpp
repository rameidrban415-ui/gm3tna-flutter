#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <cstdio>
#include <string>

#include "flutter_window.h"
#include "utils.h"

// v6.59.61 «اغلب اجهزة PC البرنامج يعلك ويخرج»: إذا البرنامج طاح، نكتب
// سطر بـ %APPDATA%\\RoohVoice\\crash.log (نوع الخطأ والملف اللي طاح بيه)
// حتى نعرف السبب بالضبط. ما يغيّر شي بالتشغيل العادي.
static LONG WINAPI RoohCrashFilter(EXCEPTION_POINTERS* info) {
  wchar_t base[MAX_PATH];
  const DWORD n = ::GetEnvironmentVariableW(L"APPDATA", base, MAX_PATH);
  if (n == 0 || n >= MAX_PATH - 32 || !info || !info->ExceptionRecord) {
    return EXCEPTION_CONTINUE_SEARCH;
  }
  std::wstring dir = std::wstring(base) + L"\\RoohVoice";
  ::CreateDirectoryW(dir.c_str(), nullptr);
  const std::wstring file = dir + L"\\crash.log";
  HANDLE out = ::CreateFileW(file.c_str(), FILE_APPEND_DATA, FILE_SHARE_READ,
                             nullptr, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (out == INVALID_HANDLE_VALUE) return EXCEPTION_CONTINUE_SEARCH;
  void* address = info->ExceptionRecord->ExceptionAddress;
  HMODULE module = nullptr;
  char name[MAX_PATH] = "?";
  if (::GetModuleHandleExA(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS |
                               GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                           static_cast<LPCSTR>(address), &module) && module) {
    ::GetModuleFileNameA(module, name, MAX_PATH);
  }
  const unsigned long long offset = module
      ? static_cast<unsigned long long>(static_cast<char*>(address) -
                                        reinterpret_cast<char*>(module))
      : 0ULL;
  SYSTEMTIME now;
  ::GetLocalTime(&now);
  char line[512];
  int len = std::snprintf(line, sizeof(line),
                          "[%04d-%02d-%02d %02d:%02d:%02d] native crash 0x%08lX at +0x%llX in %s\r\n",
                          static_cast<int>(now.wYear), static_cast<int>(now.wMonth),
                          static_cast<int>(now.wDay), static_cast<int>(now.wHour),
                          static_cast<int>(now.wMinute), static_cast<int>(now.wSecond),
                          static_cast<unsigned long>(info->ExceptionRecord->ExceptionCode),
                          offset, name);
  if (len > 0) {
    if (len >= static_cast<int>(sizeof(line))) len = static_cast<int>(sizeof(line)) - 1;
    DWORD written = 0;
    ::WriteFile(out, line, static_cast<DWORD>(len), &written, nullptr);
  }
  ::CloseHandle(out);
  return EXCEPTION_CONTINUE_SEARCH;
}

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  ::SetUnhandledExceptionFilter(RoohCrashFilter);

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1030, 680);
  if (!window.Create(L"\u062c\u0645\u0639\u062a\u0646\u0627 \u0627\u0644\u0635\u0648\u062a\u064a", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
