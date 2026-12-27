#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "app_messages.h"
#include "flutter_window.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  // Single instance (M4): when the app is hidden in the tray, launching the exe
  // again must not start a second copy. Notify the running window to show
  // itself, then exit quietly. The mutex is released when this process exits.
  // Window title: "每日二游" written as \u escapes so this file stays pure ASCII
  // (the RC and MSVC builds do not depend on the system code page).
  constexpr wchar_t kAppTitle[] = L"\u6BCF\u65E5\u4E8C\u6E38";

  HANDLE single_instance_mutex =
      ::CreateMutexW(nullptr, TRUE, L"Local\\DailyGacha.SingleInstance.v1");
  if (single_instance_mutex != nullptr &&
      ::GetLastError() == ERROR_ALREADY_EXISTS) {
    HWND existing = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW",
                                  kAppTitle);
    // M2–M4 builds used the old title "daily_gacha"; still find them while an
    // older version is running so an in-place upgrade can surface its window.
    if (existing == nullptr) {
      existing = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"daily_gacha");
    }
    if (existing != nullptr) {
      ::PostMessageW(existing, kShowExistingInstanceMessage, 0, 0);
    }
    ::CloseHandle(single_instance_mutex);
    ::CoUninitialize();
    return EXIT_SUCCESS;
  }

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  // --tray: started at Windows logon (autostart) - stay hidden in the tray until
  // the user clicks the tray icon. A normal launch still shows the window.
  // NOTE: inspect the arguments BEFORE moving the vector into DartProject
  // (after std::move the moved-from vector is empty and --tray was missed).
  bool start_hidden = false;
  for (const auto& argument : command_line_arguments) {
    if (argument == "--tray") {
      start_hidden = true;
    }
  }

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project, start_hidden);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(kAppTitle, origin, size)) {
    if (single_instance_mutex != nullptr) {
      ::CloseHandle(single_instance_mutex);
    }
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  if (single_instance_mutex != nullptr) {
    ::CloseHandle(single_instance_mutex);
  }
  ::CoUninitialize();
  return EXIT_SUCCESS;
}
