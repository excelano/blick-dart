// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "../../native/command_line.h"
#include "flutter_window.h"
#include "utils.h"

namespace {

bool BringRunningWindowForward() {
  HWND window = nullptr;
  for (int tries = 0; tries < 100 && window == nullptr; tries++) {
    window = ::FindWindowW(kBlickWindowClass, nullptr);
    if (window == nullptr) ::Sleep(100);
  }
  if (window == nullptr) return false;
  if (::IsIconic(window)) {
    ::ShowWindow(window, SW_RESTORE);
  } else if (!::IsWindowVisible(window)) {
    ::ShowWindow(window, SW_SHOW);
  }
  ::SetForegroundWindow(window);
  return true;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *, _In_ int show_command) {
  if (auto status = command_line::Answer(GetCommandLineArguments())) {
    return *status;
  }

  if (::GetEnvironmentVariableW(L"BLICK_NON_UNIQUE", nullptr, 0) == 0) {
    ::CreateMutexW(nullptr, FALSE, L"Local\\com.excelano.blick");
    if (::GetLastError() == ERROR_ALREADY_EXISTS &&
        BringRunningWindowForward()) {
      return EXIT_SUCCESS;
    }
  }

  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");
  project.set_dart_entrypoint_arguments(GetCommandLineArguments());

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"Blick", origin, size)) {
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
