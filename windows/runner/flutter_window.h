#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>

#include "win32_window.h"

class PcmOutputPlugin;
class LoopbackCapture;

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // PCM output for the Windows desktop app.
  std::unique_ptr<PcmOutputPlugin> pcm_output_plugin_;
  std::unique_ptr<LoopbackCapture> playback_capture_;

  // ═══ نافذة بلا إطار النظام (مثل صور Lgana) ═══
  // الشريط والأزرار والإطار ترسمها Flutter؛ هنا بس: شيل إطار ويندوز،
  // الحواف للتكبير والتصغير، وقناة rooh/window (تصغير/تكبير/اغلاق/سحب).
  void HandleWindowCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void NotifyMaximized();
  static int BorderPx(HWND hwnd);
  static LRESULT HitTestEdges(HWND hwnd, LPARAM lparam);
  static LRESULT CALLBACK ChildSubclassProc(HWND hwnd, UINT message,
                                            WPARAM wparam, LPARAM lparam,
                                            UINT_PTR id, DWORD_PTR ref);

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      window_channel_;
  HWND child_hwnd_ = nullptr;
  bool last_maximized_ = false;
  // 6.59.84: النافذة جانت مصغّرة — لمن ترجع نجبر Flutter يرسم من جديد.
  bool was_minimized_ = false;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
