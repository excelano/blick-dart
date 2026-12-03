// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

#include "tray_icon.h"

#include <flutter/standard_method_codec.h>
#include <windowsx.h>

#include "resource.h"

namespace {

constexpr UINT kTrayCallbackMessage = WM_APP + 1;
constexpr UINT kTrayIconId = 1;

std::wstring Utf16FromUtf8(const std::string& utf8) {
  if (utf8.empty()) return std::wstring();
  int length = ::MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
                                     utf8.data(), static_cast<int>(utf8.size()),
                                     nullptr, 0);
  if (length <= 0) return std::wstring();
  std::wstring utf16(length, L'\0');
  ::MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, utf8.data(),
                        static_cast<int>(utf8.size()), utf16.data(), length);
  return utf16;
}

std::wstring MenuLabel(const std::string& label) {
  std::wstring escaped;
  for (wchar_t c : Utf16FromUtf8(label)) {
    if (c == L'&') escaped.push_back(L'&');
    escaped.push_back(c);
  }
  return escaped;
}

const flutter::EncodableValue* Field(const flutter::EncodableMap& map,
                                     const char* name) {
  auto found = map.find(flutter::EncodableValue(name));
  return found == map.end() ? nullptr : &found->second;
}

bool BoolField(const flutter::EncodableMap& map, const char* name) {
  const auto* value = Field(map, name);
  const auto* flag = value ? std::get_if<bool>(value) : nullptr;
  return flag != nullptr && *flag;
}

HMENU BuildMenu(const flutter::EncodableList& items) {
  HMENU menu = ::CreatePopupMenu();
  for (const auto& entry : items) {
    const auto* item = std::get_if<flutter::EncodableMap>(&entry);
    if (item == nullptr) continue;
    if (BoolField(*item, "separator")) {
      ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
      continue;
    }
    const auto* label_value = Field(*item, "label");
    const auto* label = label_value ? std::get_if<std::string>(label_value)
                                    : nullptr;
    std::wstring text = MenuLabel(label ? *label : std::string());
    UINT flags = MF_STRING;
    if (!BoolField(*item, "enabled")) flags |= MF_GRAYED;
    const auto* children_value = Field(*item, "children");
    const auto* children =
        children_value ? std::get_if<flutter::EncodableList>(children_value)
                       : nullptr;
    if (children != nullptr && !children->empty()) {
      ::AppendMenuW(menu, flags | MF_POPUP,
                    reinterpret_cast<UINT_PTR>(BuildMenu(*children)),
                    text.c_str());
      continue;
    }
    if (BoolField(*item, "checked")) flags |= MF_CHECKED;
    const auto* id_value = Field(*item, "id");
    const auto* id = id_value ? std::get_if<int32_t>(id_value) : nullptr;
    ::AppendMenuW(menu, flags, id ? static_cast<UINT_PTR>(*id) : 0,
                  text.c_str());
  }
  return menu;
}

std::wstring StringArgument(const flutter::EncodableValue* arguments) {
  const auto* text = arguments ? std::get_if<std::string>(arguments) : nullptr;
  return text ? Utf16FromUtf8(*text) : std::wstring();
}

}  // namespace

TrayIcon::TrayIcon(HWND window, flutter::BinaryMessenger* messenger)
    : window_(window),
      taskbar_created_(::RegisterWindowMessageW(L"TaskbarCreated")) {
  icon_ = static_cast<HICON>(::LoadImageW(
      ::GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
      ::GetSystemMetrics(SM_CXSMICON), ::GetSystemMetrics(SM_CYSMICON), 0));
  data_.cbSize = sizeof(data_);
  data_.hWnd = window_;
  data_.uID = kTrayIconId;
  data_.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP | NIF_SHOWTIP;
  data_.uCallbackMessage = kTrayCallbackMessage;
  data_.hIcon = icon_;

  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "com.excelano.blick/tray",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    const std::string& method = call.method_name();
    if (method == "show") {
      if (Show(StringArgument(call.arguments()))) {
        result->Success();
      } else {
        result->Error("unavailable", "the notification area refused the icon");
      }
    } else if (method == "hide") {
      Hide();
      result->Success();
    } else if (method == "setTooltip") {
      SetTooltip(StringArgument(call.arguments()));
      result->Success();
    } else if (method == "setMenu") {
      const auto* items =
          call.arguments()
              ? std::get_if<flutter::EncodableList>(call.arguments())
              : nullptr;
      SetMenu(items ? *items : flutter::EncodableList());
      result->Success();
    } else {
      result->NotImplemented();
    }
  });
}

TrayIcon::~TrayIcon() {
  channel_->SetMethodCallHandler(nullptr);
  Hide();
  if (menu_ != nullptr) ::DestroyMenu(menu_);
  if (icon_ != nullptr) ::DestroyIcon(icon_);
}

bool TrayIcon::Add() {
  if (!::Shell_NotifyIconW(NIM_ADD, &data_)) return false;
  data_.uVersion = NOTIFYICON_VERSION_4;
  ::Shell_NotifyIconW(NIM_SETVERSION, &data_);
  return true;
}

bool TrayIcon::Show(const std::wstring& tooltip) {
  wcsncpy_s(data_.szTip, tooltip.c_str(), _TRUNCATE);
  if (shown_) return ::Shell_NotifyIconW(NIM_MODIFY, &data_) != FALSE;
  shown_ = Add();
  return shown_;
}

void TrayIcon::Hide() {
  if (!shown_) return;
  ::Shell_NotifyIconW(NIM_DELETE, &data_);
  shown_ = false;
}

void TrayIcon::SetTooltip(const std::wstring& tooltip) {
  wcsncpy_s(data_.szTip, tooltip.c_str(), _TRUNCATE);
  if (shown_) ::Shell_NotifyIconW(NIM_MODIFY, &data_);
}

void TrayIcon::SetMenu(const flutter::EncodableList& items) {
  if (menu_ != nullptr) ::DestroyMenu(menu_);
  menu_ = BuildMenu(items);
}

void TrayIcon::ShowMenu(int x, int y) {
  if (menu_ == nullptr) return;
  ::SetForegroundWindow(window_);
  UINT chosen = static_cast<UINT>(::TrackPopupMenuEx(
      menu_, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON, x, y, window_,
      nullptr));
  ::PostMessageW(window_, WM_NULL, 0, 0);
  if (chosen != 0) {
    channel_->InvokeMethod("select",
                           std::make_unique<flutter::EncodableValue>(
                               static_cast<int32_t>(chosen)));
  }
}

std::optional<LRESULT> TrayIcon::HandleMessage(UINT message, WPARAM wparam,
                                               LPARAM lparam) {
  if (message == taskbar_created_) {
    if (shown_) shown_ = Add();
    return std::nullopt;
  }
  if (message != kTrayCallbackMessage) return std::nullopt;
  switch (LOWORD(lparam)) {
    case NIN_SELECT:
    case NIN_KEYSELECT:
      channel_->InvokeMethod("activate", nullptr);
      break;
    case WM_CONTEXTMENU:
      ShowMenu(GET_X_LPARAM(wparam), GET_Y_LPARAM(wparam));
      break;
  }
  return 0;
}
