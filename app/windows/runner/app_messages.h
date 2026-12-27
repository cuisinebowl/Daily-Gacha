#ifndef RUNNER_APP_MESSAGES_H_
#define RUNNER_APP_MESSAGES_H_

#include <windows.h>

// Sent by main.cpp to an already-running instance when the user launches the
// exe a second time: the running window brings itself back from the tray.
constexpr UINT kShowExistingInstanceMessage = WM_APP + 102;

#endif  // RUNNER_APP_MESSAGES_H_
