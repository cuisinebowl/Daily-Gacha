#include "flutter_window.h"

#include <shellapi.h>
#include <windows.h>

#include <optional>
#include <string>

#include "app_messages.h"
#include "flutter/generated_plugin_registrant.h"
#include "resource.h"

namespace {

std::wstring Utf8ToWide(const std::string& text) {
  if (text.empty()) return std::wstring();
  const int size = ::MultiByteToWideChar(CP_UTF8, 0, text.data(),
                                         static_cast<int>(text.size()),
                                         nullptr, 0);
  if (size <= 0) return std::wstring();
  std::wstring out(static_cast<size_t>(size), L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()),
                        out.data(), size);
  return out;
}

// Tray menu / tooltip strings. Kept as \u escapes so the source stays pure ASCII
// and the compiler does not depend on the system code page.
constexpr wchar_t kTrayTip[] = L"\u6BCF\u65E5\u4E8C\u6E38 Daily Gacha";       // "Daily Gacha" (Chinese title via \u escapes)
constexpr wchar_t kMenuOpen[] = L"\u6253\u5F00\u6BCF\u65E5\u4E8C\u6E38";      // "Open Daily Gacha" via \u escapes
constexpr wchar_t kMenuExit[] = L"\u9000\u51FA\u6BCF\u65E5\u4E8C\u6E38";      // "Exit Daily Gacha" via \u escapes

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project, bool start_hidden)
    : project_(project), start_hidden_(start_hidden) {}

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
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  SetupDesktopChannel();
  AddTrayIcon();

  flutter_controller_->engine()->SetNextFrameCallback([this]() {
    if (!this->start_hidden_) {
      this->Show();
    }
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  RemoveTrayIcon();
  desktop_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::SetupDesktopChannel() {
  desktop_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "daily_gacha/desktop",
          &flutter::StandardMethodCodec::GetInstance());

  desktop_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        const auto* args =
            std::get_if<flutter::EncodableMap>(call.arguments());
        if (call.method_name() == "setCloseToTray") {
          bool enabled = false;
          if (args != nullptr) {
            auto it = args->find(flutter::EncodableValue("enabled"));
            if (it != args->end()) {
              const auto* value = std::get_if<bool>(&it->second);
              if (value != nullptr) enabled = *value;
            }
          }
          close_to_tray_ = enabled;
          result->Success(flutter::EncodableValue(true));
          return;
        }
        if (call.method_name() == "showNotification") {
          std::wstring title;
          std::wstring body;
          if (args != nullptr) {
            auto title_it = args->find(flutter::EncodableValue("title"));
            if (title_it != args->end()) {
              const auto* text = std::get_if<std::string>(&title_it->second);
              if (text != nullptr) title = Utf8ToWide(*text);
            }
            auto body_it = args->find(flutter::EncodableValue("body"));
            if (body_it != args->end()) {
              const auto* text = std::get_if<std::string>(&body_it->second);
              if (text != nullptr) body = Utf8ToWide(*text);
            }
          }
          result->Success(flutter::EncodableValue(ShowBalloon(title, body)));
          return;
        }
        if (call.method_name() == "hideToTray") {
          HideMainWindow();
          result->Success(flutter::EncodableValue(true));
          return;
        }
        result->NotImplemented();
      });
}

void FlutterWindow::AddTrayIcon() {
  if (tray_added_) return;
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(nid);
  nid.hWnd = GetHandle();
  nid.uID = kTrayIconId;
  nid.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  nid.uCallbackMessage = kTrayCallbackMessage;
  nid.hIcon = static_cast<HICON>(
      ::LoadImageW(::GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON),
                   IMAGE_ICON, 0, 0, LR_DEFAULTSIZE | LR_SHARED));
  if (nid.hIcon == nullptr) {
    nid.hIcon = ::LoadIconW(::GetModuleHandleW(nullptr),
                            MAKEINTRESOURCEW(IDI_APP_ICON));
  }
  wcsncpy_s(nid.szTip, _countof(nid.szTip), kTrayTip, _TRUNCATE);
  tray_added_ = ::Shell_NotifyIconW(NIM_ADD, &nid) == TRUE;
}

void FlutterWindow::RemoveTrayIcon() {
  if (!tray_added_) return;
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(nid);
  nid.hWnd = GetHandle();
  nid.uID = kTrayIconId;
  ::Shell_NotifyIconW(NIM_DELETE, &nid);
  tray_added_ = false;
}

bool FlutterWindow::ShowBalloon(const std::wstring& title,
                                const std::wstring& body) {
  if (!tray_added_) return false;
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(nid);
  nid.hWnd = GetHandle();
  nid.uID = kTrayIconId;
  nid.uFlags = NIF_INFO;
  nid.dwInfoFlags = NIIF_INFO;
  nid.uTimeout = 10000;
  wcsncpy_s(nid.szInfoTitle, _countof(nid.szInfoTitle), title.c_str(),
            _TRUNCATE);
  wcsncpy_s(nid.szInfo, _countof(nid.szInfo), body.c_str(), _TRUNCATE);
  return ::Shell_NotifyIconW(NIM_MODIFY, &nid) == TRUE;
}

void FlutterWindow::ShowMainWindow() {
  HWND hwnd = GetHandle();
  if (hwnd == nullptr) return;
  if (::IsIconic(hwnd)) {
    ::ShowWindow(hwnd, SW_RESTORE);
  } else {
    ::ShowWindow(hwnd, SW_SHOWNORMAL);
  }
  ::SetForegroundWindow(hwnd);
}

void FlutterWindow::HideMainWindow() {
  HWND hwnd = GetHandle();
  if (hwnd != nullptr) {
    ::ShowWindow(hwnd, SW_HIDE);
  }
}

void FlutterWindow::ShowTrayMenu() {
  HMENU menu = ::CreatePopupMenu();
  if (menu == nullptr) return;
  ::AppendMenuW(menu, MF_STRING, 1, kMenuOpen);
  ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  ::AppendMenuW(menu, MF_STRING, 2, kMenuExit);
  POINT cursor{};
  ::GetCursorPos(&cursor);
  ::SetForegroundWindow(GetHandle());
  const int command = ::TrackPopupMenu(
      menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON, cursor.x, cursor.y,
      0, GetHandle(), nullptr);
  ::DestroyMenu(menu);
  ::PostMessageW(GetHandle(), WM_NULL, 0, 0);
  if (command == 1) {
    ShowMainWindow();
  } else if (command == 2) {
    quitting_ = true;
    RemoveTrayIcon();
    ::PostMessageW(GetHandle(), WM_CLOSE, 0, 0);
  }
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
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
    case WM_CLOSE:
      // Close-to-tray is only requested by Dart while reminders or launch
      // tracking need the app to keep running. A real exit (tray menu) sets
      // quitting_ so the window is allowed to close.
      if (close_to_tray_ && !quitting_) {
        HideMainWindow();
        return 0;
      }
      break;

    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;

    case kTrayCallbackMessage: {
      const UINT event = LOWORD(lparam);
      if (event == WM_LBUTTONUP || event == WM_LBUTTONDBLCLK ||
          event == NIN_BALLOONUSERCLICK) {
        ShowMainWindow();
      } else if (event == WM_RBUTTONUP || event == WM_CONTEXTMENU) {
        ShowTrayMenu();
      }
      return 0;
    }

    case kShowExistingInstanceMessage:
      // A second launch while this instance lives in the tray: just show it.
      ShowMainWindow();
      return 0;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
