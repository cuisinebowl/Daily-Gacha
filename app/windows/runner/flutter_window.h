#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <memory>
#include <string>

#include "win32_window.h"

// A window that hosts a Flutter view, plus the M4 desktop shell bits:
//   - a notification-area (tray) icon: double click to show, right click for menu;
//   - optional "close hides to tray" mode (Dart decides when reminders/launch tracking need it);
//   - tray balloon notifications via Shell_NotifyIconW(NIM_MODIFY, NIF_INFO) for the daily reminder;
//   - a "daily_gacha/desktop" MethodChannel so Dart can drive the above without plugins.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  // When |start_hidden| is true (launched with --tray at Windows logon) the window is
  // only shown once the user clicks the tray icon.
  explicit FlutterWindow(const flutter::DartProject& project, bool start_hidden = false);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  static constexpr UINT kTrayCallbackMessage = WM_APP + 101;
  static constexpr UINT kTrayIconId = 1;

  void SetupDesktopChannel();
  void AddTrayIcon();
  void RemoveTrayIcon();
  void ShowTrayMenu();
  void ShowMainWindow();
  void HideMainWindow();
  bool ShowBalloon(const std::wstring& title, const std::wstring& body);

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // "daily_gacha/desktop" channel (setCloseToTray / showNotification).
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> desktop_channel_;

  bool start_hidden_ = false;
  bool tray_added_ = false;
  bool close_to_tray_ = false;
  bool quitting_ = false;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
