#ifndef FLUTTER_PLUGIN_SMART_KEYBOARD_WINDOWS_PLUGIN_H_
#define FLUTTER_PLUGIN_SMART_KEYBOARD_WINDOWS_PLUGIN_H_

#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>

#include <flutter/event_channel.h>
#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>

#include <memory>
#include <string>
#include <vector>

namespace smart_keyboard_windows {

struct TokenKey {
  DWORD vk = 0;
  bool shift = false;
};

struct CapturedToken {
  int id = 0;
  HWND target_window = nullptr;
  std::wstring source;
  std::wstring candidate;
  std::string source_language;
  std::string target_language;
  DWORD delimiter_vk = 0;
  bool has_delimiter = false;
  bool likely_wrong = false;
  bool valid = false;
  ULONGLONG created_tick = 0;
};

class SmartKeyboardWindowsPlugin : public flutter::Plugin {
 public:
  static void RegisterWithRegistrar(flutter::PluginRegistrarWindows* registrar);

  SmartKeyboardWindowsPlugin();
  ~SmartKeyboardWindowsPlugin() override;

  SmartKeyboardWindowsPlugin(const SmartKeyboardWindowsPlugin&) = delete;
  SmartKeyboardWindowsPlugin& operator=(const SmartKeyboardWindowsPlugin&) = delete;

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& method_call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  bool StartMonitoring();
  bool StopMonitoring();
  bool AcceptSuggestion(int token_id);
  bool RejectSuggestion(int token_id);
  bool FixLastToken();
  void FixSelectedText(std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void AdvanceSelectionCorrection();
  void FinishSelectionCorrection(bool success);
  static void CALLBACK SelectionTimerProc(HWND window, UINT message,
                                         UINT_PTR timer, DWORD time);
  bool ApplyToken(const CapturedToken& token);

  void HandleKeyboardEvent(WPARAM message, const KBDLLHOOKSTRUCT& key);
  void HandlePrintableKey(DWORD vk, bool shift, HWND target_window,
                          const std::string& active_language);
  void FinalizeCurrentToken(DWORD delimiter_vk, HWND target_window,
                            const std::string& active_language);
  void InvalidateLastToken();
  void EmitToken(const CapturedToken& token);
  void EmitInvalidated(int token_id);

  std::wstring BuildEnglish(const std::vector<TokenKey>& keys) const;
  std::wstring BuildArabic(const std::vector<TokenKey>& keys) const;
  bool IsLikelyWrong(const CapturedToken& token) const;
  std::string ActiveLanguage(HWND foreground) const;

  static LRESULT CALLBACK KeyboardHookProc(int code, WPARAM wparam, LPARAM lparam);
  static SmartKeyboardWindowsPlugin* instance_;

  struct SelectionCorrection {
    HWND target = nullptr;
    HWND focus = nullptr;
    UINT_PTR timer = 0;
    ULONGLONG deadline = 0;
    ULONGLONG next_action = 0;
    DWORD clipboard_sequence = 0;
    int stage = 0;
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result;
  };
  std::unique_ptr<SelectionCorrection> selection_correction_;
  HHOOK keyboard_hook_ = nullptr;
  std::unique_ptr<flutter::EventSink<flutter::EncodableValue>> event_sink_;
  std::vector<TokenKey> current_keys_;
  HWND current_target_window_ = nullptr;
  std::string current_language_;
  CapturedToken last_token_;
  int next_token_id_ = 1;
};

}  // namespace smart_keyboard_windows

#endif  // FLUTTER_PLUGIN_SMART_KEYBOARD_WINDOWS_PLUGIN_H_
