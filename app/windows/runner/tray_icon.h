// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

#ifndef RUNNER_TRAY_ICON_H_
#define RUNNER_TRAY_ICON_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <shellapi.h>

#include <memory>
#include <optional>
#include <string>

class TrayIcon {
 public:
  TrayIcon(HWND window, flutter::BinaryMessenger* messenger);
  ~TrayIcon();

  TrayIcon(const TrayIcon&) = delete;
  TrayIcon& operator=(const TrayIcon&) = delete;

  std::optional<LRESULT> HandleMessage(UINT message, WPARAM wparam,
                                       LPARAM lparam);

 private:
  bool Show(const std::wstring& tooltip);
  void Hide();
  void SetTooltip(const std::wstring& tooltip);
  void SetMenu(const flutter::EncodableList& items);
  void ShowMenu(int x, int y);
  bool Add();

  HWND window_;
  UINT taskbar_created_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  NOTIFYICONDATAW data_{};
  HICON icon_ = nullptr;
  HMENU menu_ = nullptr;
  bool shown_ = false;
};

#endif  // RUNNER_TRAY_ICON_H_
