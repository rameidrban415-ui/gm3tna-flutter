#include "flutter_window.h"

#include <commctrl.h>
#include <flutter/standard_method_codec.h>
#include <flutter_windows.h>
#include <windowsx.h>

#include <optional>
#include <string>

#include "flutter/generated_plugin_registrant.h"
#include "pcm_output_plugin.h"
#include "loopback_capture.h"

namespace {

// سمك حافة التكبير/التصغير (نفس kRoohDesktopBorder بـ desktop_chrome.dart).
constexpr int kResizeBorderDip = 5;

// أصغر حجم للنافذة.
constexpr int kMinWidthDip = 760;
constexpr int kMinHeightDip = 520;

UINT WindowDpi(HWND hwnd) {
  HMONITOR monitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
  UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
  return dpi == 0 ? 96 : dpi;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  pcm_output_plugin_ = std::make_unique<PcmOutputPlugin>(
      flutter_controller_->engine()->messenger());
  playback_capture_ = std::make_unique<LoopbackCapture>(flutter_controller_->engine()->messenger());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  // حواف النافذة فوك محتوى Flutter: نخليها «شفافة» للماوس حتى توصل للنافذة
  // الأم وتصير حافة تكبير/تصغير.
  child_hwnd_ = flutter_controller_->view()->GetNativeWindow();
  ::SetWindowSubclass(child_hwnd_, &FlutterWindow::ChildSubclassProc, 1,
                      reinterpret_cast<DWORD_PTR>(this));

  window_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "rooh/window",
          &flutter::StandardMethodCodec::GetInstance());
  window_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleWindowCall(call, std::move(result)); });

  // النافذة بنص الشاشة، وإعادة حساب الإطار (بلا شريط ويندوز).
  HWND hwnd = GetHandle();
  RECT window_rect;
  MONITORINFO monitor_info{};
  monitor_info.cbSize = sizeof(monitor_info);
  if (::GetWindowRect(hwnd, &window_rect) &&
      ::GetMonitorInfo(::MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST),
                       &monitor_info)) {
    const RECT& work = monitor_info.rcWork;
    const int width = window_rect.right - window_rect.left;
    const int height = window_rect.bottom - window_rect.top;
    const int x = work.left + ((work.right - work.left) - width) / 2;
    const int y = work.top + ((work.bottom - work.top) - height) / 2;
    ::SetWindowPos(hwnd, nullptr, x < work.left ? work.left : x,
                   y < work.top ? work.top : y, 0, 0,
                   SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
  }
  ::SetWindowPos(hwnd, nullptr, 0, 0, 0, 0,
                 SWP_FRAMECHANGED | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER |
                     SWP_NOACTIVATE);

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  if (child_hwnd_ != nullptr) {
    ::RemoveWindowSubclass(child_hwnd_, &FlutterWindow::ChildSubclassProc, 1);
    child_hwnd_ = nullptr;
  }
  window_channel_.reset();
  playback_capture_.reset();
  pcm_output_plugin_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

namespace {
// رسالة خاصة: «ارسم من جديد» بعد الرجوع من التصغير.
constexpr UINT kForceRedrawMessage = WM_APP + 0x51;
}  // namespace

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // ═══ بلا إطار ويندوز ═══
  switch (message) {
    case WM_NCCALCSIZE:
      if (wparam == TRUE) {
        // كل النافذة تصير محتوى. المكبّرة: بحدود الشاشة (بلا ما تطلع برّا
        // أو تغطي شريط المهام).
        if (::IsZoomed(hwnd)) {
          auto* params = reinterpret_cast<NCCALCSIZE_PARAMS*>(lparam);
          MONITORINFO monitor_info{};
          monitor_info.cbSize = sizeof(monitor_info);
          if (::GetMonitorInfo(
                  ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST),
                  &monitor_info)) {
            params->rgrc[0] = monitor_info.rcWork;
          }
        }
        return 0;
      }
      break;
    case WM_NCHITTEST:
      return HitTestEdges(hwnd, lparam);
    case WM_NCACTIVATE:
      // بلا هذا ويندوز يرسم شريطه القديم لحظة تبديل النوافذ.
      return ::DefWindowProc(hwnd, message, wparam, -1);
    case WM_GETMINMAXINFO: {
      auto* info = reinterpret_cast<MINMAXINFO*>(lparam);
      const UINT dpi = WindowDpi(hwnd);
      info->ptMinTrackSize.x = ::MulDiv(kMinWidthDip, dpi, 96);
      info->ptMinTrackSize.y = ::MulDiv(kMinHeightDip, dpi, 96);
      return 0;
    }
    case WM_SIZE:
      NotifyMaximized();
      if (wparam == SIZE_MINIMIZED) {
        was_minimized_ = true;
      } else if (was_minimized_) {
        was_minimized_ = false;
        // بعد ما ترجع النافذة بحجمها: رسم جديد (بالدور، مو بنص التحجيم).
        ::PostMessage(hwnd, kForceRedrawMessage, 0, 0);
      }
      break;
    case kForceRedrawMessage:
      if (flutter_controller_) {
        flutter_controller_->ForceRedraw();
      }
      return 0;
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}

int FlutterWindow::BorderPx(HWND hwnd) {
  return ::MulDiv(kResizeBorderDip, WindowDpi(hwnd), 96);
}

LRESULT FlutterWindow::HitTestEdges(HWND hwnd, LPARAM lparam) {
  if (::IsZoomed(hwnd)) {
    return HTCLIENT;
  }
  const POINT point{GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
  RECT rect;
  if (!::GetWindowRect(hwnd, &rect)) {
    return HTCLIENT;
  }
  const int border = BorderPx(hwnd);
  // الزوايا أعرض شوية حتى تنمسك بسهولة.
  const int corner = border * 3;
  const bool left = point.x < rect.left + border;
  const bool right = point.x >= rect.right - border;
  const bool top = point.y < rect.top + border;
  const bool bottom = point.y >= rect.bottom - border;
  const bool near_left = point.x < rect.left + corner;
  const bool near_right = point.x >= rect.right - corner;
  const bool near_top = point.y < rect.top + corner;
  const bool near_bottom = point.y >= rect.bottom - corner;
  if ((top && near_left) || (left && near_top)) return HTTOPLEFT;
  if ((top && near_right) || (right && near_top)) return HTTOPRIGHT;
  if ((bottom && near_left) || (left && near_bottom)) return HTBOTTOMLEFT;
  if ((bottom && near_right) || (right && near_bottom)) return HTBOTTOMRIGHT;
  if (left) return HTLEFT;
  if (right) return HTRIGHT;
  if (top) return HTTOP;
  if (bottom) return HTBOTTOM;
  return HTCLIENT;
}

LRESULT CALLBACK FlutterWindow::ChildSubclassProc(HWND hwnd, UINT message,
                                                  WPARAM wparam, LPARAM lparam,
                                                  UINT_PTR id, DWORD_PTR ref) {
  if (message == WM_NCHITTEST) {
    HWND top_level = ::GetAncestor(hwnd, GA_ROOT);
    if (top_level != nullptr && HitTestEdges(top_level, lparam) != HTCLIENT) {
      // يعبر للنافذة الأم، وهي ترجع حافة التكبير/التصغير.
      return HTTRANSPARENT;
    }
  }
  if (message == WM_NCDESTROY) {
    ::RemoveWindowSubclass(hwnd, &FlutterWindow::ChildSubclassProc, id);
  }
  return ::DefSubclassProc(hwnd, message, wparam, lparam);
}

void FlutterWindow::NotifyMaximized() {
  HWND hwnd = GetHandle();
  if (hwnd == nullptr || !window_channel_) {
    return;
  }
  const bool maximized = ::IsZoomed(hwnd) != 0;
  if (maximized == last_maximized_) {
    return;
  }
  last_maximized_ = maximized;
  window_channel_->InvokeMethod(
      "maximized", std::make_unique<flutter::EncodableValue>(maximized));
}

void FlutterWindow::HandleWindowCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  HWND hwnd = GetHandle();
  if (hwnd == nullptr) {
    result->Error("no_window", "window is gone");
    return;
  }
  const std::string& method = call.method_name();
  if (method == "isMaximized") {
    result->Success(flutter::EncodableValue(::IsZoomed(hwnd) != 0));
    return;
  }
  // 6.59.84 «اسوي ناقص وانا على المايك وارجع افتحه — الصفحة معلّكة وما
  // اكدر ادوس على شي»: قبل ShowWindow جان ينادى داخل رسالة Flutter نفسها،
  // فتغيير حجم النافذة (لـ0×0 وبعدين يرجع) يصير وFlutter بعده بنص النداء —
  // ويا خيط واحد للواجهة والمنصة ممكن يعلّك. هسه نرد أول، ونخلي ويندوز
  // يصغّر/يكبّر بعدين برسالة عادية (نفس زر ويندوز الأصلي).
  if (method == "minimize" || method == "maximize" || method == "restore" ||
      method == "toggleMaximize") {
    WPARAM command = SC_MINIMIZE;
    if (method == "maximize") {
      command = SC_MAXIMIZE;
    } else if (method == "restore") {
      command = SC_RESTORE;
    } else if (method == "toggleMaximize") {
      command = ::IsZoomed(hwnd) ? SC_RESTORE : SC_MAXIMIZE;
    }
    result->Success();
    ::PostMessage(hwnd, WM_SYSCOMMAND, command, 0);
    return;
  } else if (method == "close") {
    ::PostMessage(hwnd, WM_CLOSE, 0, 0);
  } else if (method == "startDrag") {
    // سحب النافذة من شريطنا مثل شريط ويندوز (ويشتغل الالتصاق بالحواف).
    ::ReleaseCapture();
    ::SendMessage(hwnd, WM_SYSCOMMAND, SC_MOVE | HTCAPTION, 0);
    // بعد ما يخلص السحب: Flutter ما شاف رفع الماوس، فنبلغه حتى ما يبقى
    // «ماسك».
    if (child_hwnd_ != nullptr) {
      POINT cursor;
      if (::GetCursorPos(&cursor) && ::ScreenToClient(child_hwnd_, &cursor)) {
        ::PostMessage(child_hwnd_, WM_LBUTTONUP, 0,
                      MAKELPARAM(cursor.x, cursor.y));
      }
    }
  } else {
    result->NotImplemented();
    return;
  }
  result->Success();
}
