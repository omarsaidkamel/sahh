#include "smart_keyboard_windows_plugin.h"

#include <flutter/event_stream_handler_functions.h>
#include <flutter/standard_method_codec.h>

#include <algorithm>
#include <chrono>
#include <cwctype>
#include <thread>
#include <unordered_set>
#include <variant>

namespace smart_keyboard_windows {
namespace {

std::string ToUtf8(const std::wstring& value) {
  if (value.empty()) return {};
  const int size = WideCharToMultiByte(CP_UTF8, 0, value.data(),
                                       static_cast<int>(value.size()), nullptr,
                                       0, nullptr, nullptr);
  if (size <= 0) return {};
  std::string result(size, '\0');
  WideCharToMultiByte(CP_UTF8, 0, value.data(),
                      static_cast<int>(value.size()), result.data(), size,
                      nullptr, nullptr);
  return result;
}

bool IsModifierKey(DWORD vk) {
  return vk == VK_SHIFT || vk == VK_LSHIFT || vk == VK_RSHIFT ||
         vk == VK_CONTROL || vk == VK_LCONTROL || vk == VK_RCONTROL ||
         vk == VK_MENU || vk == VK_LMENU || vk == VK_RMENU ||
         vk == VK_LWIN || vk == VK_RWIN || vk == VK_CAPITAL;
}

bool IsSupportedPrintableKey(DWORD vk) {
  if (vk >= 'A' && vk <= 'Z') return true;
  switch (vk) {
    case VK_OEM_1:      // ;:
    case VK_OEM_2:      // /?
    case VK_OEM_3:      // `~
    case VK_OEM_4:      // [{
    case VK_OEM_6:      // ]}
    case VK_OEM_7:      // '\"
    case VK_OEM_COMMA:
    case VK_OEM_PERIOD:
      return true;
    default:
      return false;
  }
}

bool IsNavigationOrBoundaryKey(DWORD vk) {
  switch (vk) {
    case VK_LEFT:
    case VK_RIGHT:
    case VK_UP:
    case VK_DOWN:
    case VK_HOME:
    case VK_END:
    case VK_PRIOR:
    case VK_NEXT:
    case VK_DELETE:
    case VK_ESCAPE:
      return true;
    default:
      return false;
  }
}

std::wstring EnglishForKey(DWORD vk, bool shift) {
  if (vk >= 'A' && vk <= 'Z') {
    wchar_t ch = static_cast<wchar_t>(vk);
    if (!shift) ch = static_cast<wchar_t>(std::towlower(ch));
    return std::wstring(1, ch);
  }
  switch (vk) {
    case VK_OEM_1: return shift ? L":" : L";";
    case VK_OEM_2: return shift ? L"?" : L"/";
    case VK_OEM_3: return shift ? L"~" : L"`";
    case VK_OEM_4: return shift ? L"{" : L"[";
    case VK_OEM_6: return shift ? L"}" : L"]";
    case VK_OEM_7: return shift ? L"\"" : L"'";
    case VK_OEM_COMMA: return shift ? L"<" : L",";
    case VK_OEM_PERIOD: return shift ? L">" : L".";
    default: return L"";
  }
}

std::wstring ArabicForKey(DWORD vk) {
  switch (vk) {
    case VK_OEM_3: return L"\u0630";
    case 'Q': return L"\u0636";
    case 'W': return L"\u0635";
    case 'E': return L"\u062B";
    case 'R': return L"\u0642";
    case 'T': return L"\u0641";
    case 'Y': return L"\u063A";
    case 'U': return L"\u0639";
    case 'I': return L"\u0647";
    case 'O': return L"\u062E";
    case 'P': return L"\u062D";
    case VK_OEM_4: return L"\u062C";
    case VK_OEM_6: return L"\u062F";
    case 'A': return L"\u0634";
    case 'S': return L"\u0633";
    case 'D': return L"\u064A";
    case 'F': return L"\u0628";
    case 'G': return L"\u0644";
    case 'H': return L"\u0627";
    case 'J': return L"\u062A";
    case 'K': return L"\u0646";
    case 'L': return L"\u0645";
    case VK_OEM_1: return L"\u0643";
    case VK_OEM_7: return L"\u0637";
    case 'Z': return L"\u0626";
    case 'X': return L"\u0621";
    case 'C': return L"\u0624";
    case 'V': return L"\u0631";
    case 'B': return L"\u0644\u0627";
    case 'N': return L"\u0649";
    case 'M': return L"\u0629";
    case VK_OEM_COMMA: return L"\u0648";
    case VK_OEM_PERIOD: return L"\u0632";
    case VK_OEM_2: return L"\u0638";
    default: return L"";
  }
}

std::string LowerAscii(const std::wstring& value) {
  std::string result;
  result.reserve(value.size());
  for (wchar_t wc : value) {
    if (wc >= L'A' && wc <= L'Z') {
      result.push_back(static_cast<char>(wc - L'A' + L'a'));
    } else if (wc >= L'a' && wc <= L'z') {
      result.push_back(static_cast<char>(wc));
    } else {
      result.push_back('?');
    }
  }
  return result;
}

bool IsAsciiLettersOnly(const std::string& value) {
  if (value.empty()) return false;
  for (char c : value) {
    if (c < 'a' || c > 'z') return false;
  }
  return true;
}

bool IsCommonEnglishWord(const std::string& word) {
  static const std::unordered_set<std::string> words = {
      "a", "about", "after", "again", "all", "also", "am", "an", "and",
      "any", "are", "as", "at", "back", "be", "because", "been", "before",
      "being", "best", "better", "between", "both", "but", "by", "can",
      "could", "day", "did", "do", "does", "done", "down", "each", "even",
      "every", "first", "for", "from", "get", "give", "go", "good", "great",
      "had", "has", "have", "he", "hello", "help", "her", "here", "high",
      "him", "his", "home", "how", "i", "if", "in", "into", "is", "it",
      "its", "just", "know", "last", "like", "little", "long", "look", "make",
      "many", "may", "me", "more", "most", "much", "my", "need", "new", "no",
      "not", "now", "of", "off", "on", "one", "only", "or", "other", "our",
      "out", "over", "people", "please", "right", "same", "say", "see", "she",
      "should", "so", "some", "still", "take", "tell", "than", "thank", "thanks",
      "that", "the", "their", "them", "then", "there", "these", "they", "thing",
      "think", "this", "time", "to", "today", "too", "up", "use", "very", "want",
      "was", "way", "we", "well", "were", "what", "when", "where", "which", "who",
      "why", "will", "with", "work", "would", "yes", "you", "your"};
  return words.find(word) != words.end();
}

int MaxConsonantRun(const std::string& word) {
  int best = 0;
  int current = 0;
  for (char c : word) {
    const bool vowel = c == 'a' || c == 'e' || c == 'i' || c == 'o' || c == 'u' || c == 'y';
    if (vowel) {
      current = 0;
    } else {
      ++current;
      if (current > best) best = current;
    }
  }
  return best;
}

int VowelCount(const std::string& word) {
  int count = 0;
  for (char c : word) {
    if (c == 'a' || c == 'e' || c == 'i' || c == 'o' || c == 'u' || c == 'y') ++count;
  }
  return count;
}

int GetIntArgument(const flutter::EncodableValue* arguments,
                   const std::string& key, int fallback = -1) {
  if (!arguments) return fallback;
  const auto* map = std::get_if<flutter::EncodableMap>(arguments);
  if (!map) return fallback;
  auto it = map->find(flutter::EncodableValue(key));
  if (it == map->end()) return fallback;
  if (const auto* value = std::get_if<int32_t>(&it->second)) return *value;
  if (const auto* value = std::get_if<int64_t>(&it->second)) return static_cast<int>(*value);
  return fallback;
}

void AddKeyPress(std::vector<INPUT>& inputs, WORD vk) {
  INPUT down{};
  down.type = INPUT_KEYBOARD;
  down.ki.wVk = vk;
  inputs.push_back(down);

  INPUT up = down;
  up.ki.dwFlags = KEYEVENTF_KEYUP;
  inputs.push_back(up);
}



bool ContainsArabicText(const std::wstring& value) {
  for (wchar_t ch : value) {
    if ((ch >= 0x0600 && ch <= 0x06FF) ||
        (ch >= 0xFB50 && ch <= 0xFDFF) ||
        (ch >= 0xFE70 && ch <= 0xFEFF)) {
      return true;
    }
  }
  return false;
}

std::wstring EnglishCharToArabic(wchar_t ch) {
  if (ch >= L'A' && ch <= L'Z') ch = static_cast<wchar_t>(std::towlower(ch));
  switch (ch) {
    case L'`': case L'~': return L"\u0630";
    case L'q': return L"\u0636";
    case L'w': return L"\u0635";
    case L'e': return L"\u062B";
    case L'r': return L"\u0642";
    case L't': return L"\u0641";
    case L'y': return L"\u063A";
    case L'u': return L"\u0639";
    case L'i': return L"\u0647";
    case L'o': return L"\u062E";
    case L'p': return L"\u062D";
    case L'[': case L'{': return L"\u062C";
    case L']': case L'}': return L"\u062F";
    case L'a': return L"\u0634";
    case L's': return L"\u0633";
    case L'd': return L"\u064A";
    case L'f': return L"\u0628";
    case L'g': return L"\u0644";
    case L'h': return L"\u0627";
    case L'j': return L"\u062A";
    case L'k': return L"\u0646";
    case L'l': return L"\u0645";
    case L';': case L':': return L"\u0643";
    case L'\'': case L'\"': return L"\u0637";
    case L'z': return L"\u0626";
    case L'x': return L"\u0621";
    case L'c': return L"\u0624";
    case L'v': return L"\u0631";
    case L'b': return L"\u0644\u0627";
    case L'n': return L"\u0649";
    case L'm': return L"\u0629";
    case L',': case L'<': return L"\u0648";
    case L'.': case L'>': return L"\u0632";
    case L'/': case L'?': return L"\u0638";
    default: return std::wstring(1, ch);
  }
}

wchar_t ArabicCharToEnglish(wchar_t ch) {
  switch (ch) {
    case L'\u0630': return L'`';
    case L'\u0636': return L'q';
    case L'\u0635': return L'w';
    case L'\u062B': return L'e';
    case L'\u0642': return L'r';
    case L'\u0641': return L't';
    case L'\u063A': return L'y';
    case L'\u0639': return L'u';
    case L'\u0647': return L'i';
    case L'\u062E': return L'o';
    case L'\u062D': return L'p';
    case L'\u062C': return L'[';
    case L'\u062F': return L']';
    case L'\u0634': return L'a';
    case L'\u0633': return L's';
    case L'\u064A': return L'd';
    case L'\u0628': return L'f';
    case L'\u0644': return L'g';
    case L'\u0627': return L'h';
    case L'\u062A': return L'j';
    case L'\u0646': return L'k';
    case L'\u0645': return L'l';
    case L'\u0643': return L';';
    case L'\u0637': return L'\'';
    case L'\u0626': return L'z';
    case L'\u0621': return L'x';
    case L'\u0624': return L'c';
    case L'\u0631': return L'v';
    case L'\u0649': return L'n';
    case L'\u0629': return L'm';
    case L'\u0648': return L',';
    case L'\u0632': return L'.';
    case L'\u0638': return L'/';
    case L'\uFEFB': case L'\uFEF7': case L'\uFEF9': case L'\uFEF5': return L'b';
    default: return ch;
  }
}

std::wstring ConvertEnglishTextToArabic(const std::wstring& value) {
  std::wstring result;
  for (wchar_t ch : value) result += EnglishCharToArabic(ch);
  return result;
}

std::wstring ConvertArabicTextToEnglish(const std::wstring& value) {
  std::wstring result;
  for (wchar_t ch : value) result += ArabicCharToEnglish(ch);
  return result;
}

bool ReadClipboardUnicodeText(std::wstring* value) {
  if (!value) return false;
  value->clear();
  if (!OpenClipboard(nullptr)) return false;
  HANDLE handle = GetClipboardData(CF_UNICODETEXT);
  if (!handle) {
    CloseClipboard();
    return false;
  }
  const wchar_t* data = static_cast<const wchar_t*>(GlobalLock(handle));
  if (!data) {
    CloseClipboard();
    return false;
  }
  *value = data;
  GlobalUnlock(handle);
  CloseClipboard();
  return !value->empty();
}

void AddCtrlLetter(std::vector<INPUT>& inputs, WORD letter) {
  INPUT ctrl_down{};
  ctrl_down.type = INPUT_KEYBOARD;
  ctrl_down.ki.wVk = VK_CONTROL;
  inputs.push_back(ctrl_down);

  INPUT letter_down{};
  letter_down.type = INPUT_KEYBOARD;
  letter_down.ki.wVk = letter;
  inputs.push_back(letter_down);

  INPUT letter_up = letter_down;
  letter_up.ki.dwFlags = KEYEVENTF_KEYUP;
  inputs.push_back(letter_up);

  INPUT ctrl_up = ctrl_down;
  ctrl_up.ki.dwFlags = KEYEVENTF_KEYUP;
  inputs.push_back(ctrl_up);
}

void AddUnicodeText(std::vector<INPUT>& inputs, const std::wstring& text) {
  for (wchar_t ch : text) {
    INPUT down{};
    down.type = INPUT_KEYBOARD;
    down.ki.wScan = ch;
    down.ki.dwFlags = KEYEVENTF_UNICODE;
    inputs.push_back(down);

    INPUT up = down;
    up.ki.dwFlags = KEYEVENTF_UNICODE | KEYEVENTF_KEYUP;
    inputs.push_back(up);
  }
}

}  // namespace

SmartKeyboardWindowsPlugin* SmartKeyboardWindowsPlugin::instance_ = nullptr;

void SmartKeyboardWindowsPlugin::RegisterWithRegistrar(
    flutter::PluginRegistrarWindows* registrar) {
  auto method_channel =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          registrar->messenger(), "smart_keyboard/windows/methods",
          &flutter::StandardMethodCodec::GetInstance());

  auto event_channel =
      std::make_unique<flutter::EventChannel<flutter::EncodableValue>>(
          registrar->messenger(), "smart_keyboard/windows/events",
          &flutter::StandardMethodCodec::GetInstance());

  auto plugin = std::make_unique<SmartKeyboardWindowsPlugin>();
  auto* plugin_pointer = plugin.get();

  method_channel->SetMethodCallHandler(
      [plugin_pointer](const auto& call, auto result) {
        plugin_pointer->HandleMethodCall(call, std::move(result));
      });

  auto stream_handler = std::make_unique<
      flutter::StreamHandlerFunctions<flutter::EncodableValue>>(
      [plugin_pointer](const flutter::EncodableValue* arguments,
                       std::unique_ptr<flutter::EventSink<flutter::EncodableValue>>&& events)
          -> std::unique_ptr<flutter::StreamHandlerError<flutter::EncodableValue>> {
        plugin_pointer->event_sink_ = std::move(events);
        return nullptr;
      },
      [plugin_pointer](const flutter::EncodableValue* arguments)
          -> std::unique_ptr<flutter::StreamHandlerError<flutter::EncodableValue>> {
        plugin_pointer->event_sink_.reset();
        return nullptr;
      });
  event_channel->SetStreamHandler(std::move(stream_handler));

  registrar->AddPlugin(std::move(plugin));
}

SmartKeyboardWindowsPlugin::SmartKeyboardWindowsPlugin() {
  instance_ = this;
}

SmartKeyboardWindowsPlugin::~SmartKeyboardWindowsPlugin() {
  FinishSelectionCorrection(false);
  StopMonitoring();
  if (instance_ == this) instance_ = nullptr;
}

void SmartKeyboardWindowsPlugin::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& method_call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = method_call.method_name();
  if (method == "startMonitoring") {
    result->Success(flutter::EncodableValue(StartMonitoring()));
  } else if (method == "stopMonitoring") {
    result->Success(flutter::EncodableValue(StopMonitoring()));
  } else if (method == "isMonitoring") {
    result->Success(flutter::EncodableValue(keyboard_hook_ != nullptr));
  } else if (method == "acceptSuggestion") {
    const int token_id = GetIntArgument(method_call.arguments(), "tokenId");
    result->Success(flutter::EncodableValue(AcceptSuggestion(token_id)));
  } else if (method == "rejectSuggestion") {
    const int token_id = GetIntArgument(method_call.arguments(), "tokenId");
    result->Success(flutter::EncodableValue(RejectSuggestion(token_id)));
  } else if (method == "fixLastToken") {
    result->Success(flutter::EncodableValue(FixLastToken()));
  } else if (method == "fixSelectedText") {
    FixSelectedText(std::move(result));
  } else {
    result->NotImplemented();
  }
}

bool SmartKeyboardWindowsPlugin::StartMonitoring() {
  if (keyboard_hook_) return true;

  // KeyboardHookProc lives inside this plugin DLL, not inside the application
  // executable. Resolve the module that owns the callback before installing a
  // global low-level keyboard hook. Passing the EXE module can make hook
  // installation fail on some Windows/Flutter combinations.
  HMODULE hook_module = nullptr;
  const BOOL module_ok = GetModuleHandleExW(
      GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS |
          GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
      reinterpret_cast<LPCWSTR>(&SmartKeyboardWindowsPlugin::KeyboardHookProc),
      &hook_module);
  if (!module_ok || !hook_module) return false;

  keyboard_hook_ =
      SetWindowsHookExW(WH_KEYBOARD_LL, KeyboardHookProc, hook_module, 0);
  return keyboard_hook_ != nullptr;
}

bool SmartKeyboardWindowsPlugin::StopMonitoring() {
  if (!keyboard_hook_) return true;
  const BOOL ok = UnhookWindowsHookEx(keyboard_hook_);
  keyboard_hook_ = nullptr;
  current_keys_.clear();
  last_token_.valid = false;
  return ok != FALSE;
}

LRESULT CALLBACK SmartKeyboardWindowsPlugin::KeyboardHookProc(
    int code, WPARAM wparam, LPARAM lparam) {
  if (code >= 0 && instance_) {
    const auto* key = reinterpret_cast<KBDLLHOOKSTRUCT*>(lparam);
    if (key) instance_->HandleKeyboardEvent(wparam, *key);
  }
  return CallNextHookEx(instance_ ? instance_->keyboard_hook_ : nullptr,
                        code, wparam, lparam);
}

void SmartKeyboardWindowsPlugin::HandleKeyboardEvent(
    WPARAM message, const KBDLLHOOKSTRUCT& key) {
  if (message != WM_KEYDOWN && message != WM_SYSKEYDOWN) return;
  if ((key.flags & LLKHF_INJECTED) != 0) return;

  const DWORD vk = key.vkCode;
  if (IsModifierKey(vk)) return;
  // Real navigation/typing can change a selection without changing its HWND.
  // Invalidate the pending operation before injecting any replacement.
  if (selection_correction_) selection_correction_->cancelled = true;

  const bool ctrl = (GetAsyncKeyState(VK_CONTROL) & 0x8000) != 0;
  const bool alt = (GetAsyncKeyState(VK_MENU) & 0x8000) != 0;
  const bool win = (GetAsyncKeyState(VK_LWIN) & 0x8000) != 0 ||
                   (GetAsyncKeyState(VK_RWIN) & 0x8000) != 0;
  if (ctrl || alt || win) return;

  HWND foreground = GetForegroundWindow();
  if (!foreground) return;
  DWORD foreground_process_id = 0;
  GetWindowThreadProcessId(foreground, &foreground_process_id);
  if (foreground_process_id == GetCurrentProcessId()) {
    current_keys_.clear();
    current_target_window_ = nullptr;
    current_language_.clear();
    InvalidateLastToken();
    return;
  }
  const std::string language = ActiveLanguage(foreground);

  if (vk == VK_BACK) {
    if (!current_keys_.empty()) {
      current_keys_.pop_back();
    } else {
      InvalidateLastToken();
    }
    return;
  }

  if (vk == VK_SPACE || vk == VK_RETURN || vk == VK_TAB) {
    FinalizeCurrentToken(vk, foreground, language);
    return;
  }

  if (IsNavigationOrBoundaryKey(vk)) {
    current_keys_.clear();
    current_target_window_ = nullptr;
    current_language_.clear();
    InvalidateLastToken();
    return;
  }

  if (!IsSupportedPrintableKey(vk)) return;

  const bool shift = (GetAsyncKeyState(VK_SHIFT) & 0x8000) != 0;
  HandlePrintableKey(vk, shift, foreground, language);
}

void SmartKeyboardWindowsPlugin::HandlePrintableKey(
    DWORD vk, bool shift, HWND target_window, const std::string& active_language) {
  if (active_language != "en" && active_language != "ar") {
    current_keys_.clear();
    current_target_window_ = nullptr;
    current_language_.clear();
    InvalidateLastToken();
    return;
  }

  // Keep a pending suspicious token while the user starts the next word.
  // If the next completed token is suspicious too, FinalizeCurrentToken will
  // merge them into one phrase suggestion. Non-suspicious pending tokens are
  // discarded as soon as a new word starts.
  if (last_token_.valid && !last_token_.likely_wrong) InvalidateLastToken();

  if (current_keys_.empty()) {
    current_target_window_ = target_window;
    current_language_ = active_language;
  } else if (current_target_window_ != target_window ||
             current_language_ != active_language) {
    current_keys_.clear();
    current_target_window_ = target_window;
    current_language_ = active_language;
  }

  current_keys_.push_back(TokenKey{vk, shift});
}

void SmartKeyboardWindowsPlugin::FinalizeCurrentToken(
    DWORD delimiter_vk, HWND target_window, const std::string& active_language) {
  if (current_keys_.empty()) {
    InvalidateLastToken();
    return;
  }

  const std::string source_language = current_language_.empty()
                                          ? active_language
                                          : current_language_;
  if (source_language != "en" && source_language != "ar") {
    current_keys_.clear();
    return;
  }

  CapturedToken token;
  token.id = next_token_id_++;
  token.target_window = current_target_window_ ? current_target_window_ : target_window;
  token.source_language = source_language;
  token.target_language = source_language == "en" ? "ar" : "en";
  token.source = source_language == "en" ? BuildEnglish(current_keys_) : BuildArabic(current_keys_);
  token.candidate = source_language == "en" ? BuildArabic(current_keys_) : BuildEnglish(current_keys_);
  token.delimiter_vk = delimiter_vk;
  token.has_delimiter = true;
  token.valid = !token.source.empty() && !token.candidate.empty();
  token.created_tick = GetTickCount64();
  token.likely_wrong = token.valid && IsLikelyWrong(token);

  current_keys_.clear();
  current_target_window_ = nullptr;
  current_language_.clear();

  if (!token.valid) {
    last_token_.valid = false;
    return;
  }

  if (last_token_.valid) {
    const bool can_merge = last_token_.likely_wrong && token.likely_wrong &&
                           last_token_.delimiter_vk == VK_SPACE &&
                           last_token_.target_window == token.target_window &&
                           last_token_.source_language == token.source_language;
    const int old_id = last_token_.id;
    if (can_merge) {
      token.source = last_token_.source + L" " + token.source;
      token.candidate = last_token_.candidate + L" " + token.candidate;
      token.likely_wrong = true;
      EmitInvalidated(old_id);
    } else {
      EmitInvalidated(old_id);
    }
    last_token_.valid = false;
  }

  last_token_ = token;
  EmitToken(last_token_);
}

std::wstring SmartKeyboardWindowsPlugin::BuildEnglish(
    const std::vector<TokenKey>& keys) const {
  std::wstring result;
  for (const auto& key : keys) {
    result += EnglishForKey(key.vk, key.shift);
  }
  return result;
}

std::wstring SmartKeyboardWindowsPlugin::BuildArabic(
    const std::vector<TokenKey>& keys) const {
  std::wstring result;
  for (const auto& key : keys) {
    result += ArabicForKey(key.vk);
  }
  return result;
}

bool SmartKeyboardWindowsPlugin::IsLikelyWrong(
    const CapturedToken& token) const {
  if (token.source.size() < 3 || token.candidate.size() < 2) return false;

  if (token.source_language == "en") {
    const std::string word = LowerAscii(token.source);
    if (!IsAsciiLettersOnly(word)) {
      // Several punctuation keys are Arabic letters on the Arabic 101 layout.
      // Their appearance inside an otherwise word-like Latin token is a strong
      // sign that the user forgot to switch layouts (e.g. ugd;l -> \u0639\u0644\u064A\u0643\u0645).
      const std::string raw = ToUtf8(token.source);
      return raw.find(';') != std::string::npos ||
             raw.find('[') != std::string::npos ||
             raw.find(']') != std::string::npos ||
             raw.find('`') != std::string::npos;
    }
    if (IsCommonEnglishWord(word)) return false;
    const int vowels = VowelCount(word);
    const int consonant_run = MaxConsonantRun(word);
    return vowels == 0 || consonant_run >= 4;
  }

  if (token.source_language == "ar") {
    const std::string candidate = LowerAscii(token.candidate);
    if (!IsAsciiLettersOnly(candidate)) return false;
    if (IsCommonEnglishWord(candidate)) return true;
    const int vowels = VowelCount(candidate);
    const int consonant_run = MaxConsonantRun(candidate);
    return candidate.size() >= 4 && vowels > 0 && consonant_run <= 3;
  }

  return false;
}

std::string SmartKeyboardWindowsPlugin::ActiveLanguage(HWND foreground) const {
  const DWORD thread_id = GetWindowThreadProcessId(foreground, nullptr);
  const HKL layout = GetKeyboardLayout(thread_id);
  const LANGID lang_id = LOWORD(reinterpret_cast<UINT_PTR>(layout));
  switch (PRIMARYLANGID(lang_id)) {
    case LANG_ARABIC:
      return "ar";
    case LANG_ENGLISH:
      return "en";
    default:
      return "other";
  }
}

void SmartKeyboardWindowsPlugin::EmitToken(const CapturedToken& token) {
  if (!event_sink_) return;
  flutter::EncodableMap event;
  event[flutter::EncodableValue("type")] = flutter::EncodableValue("token");
  event[flutter::EncodableValue("id")] = flutter::EncodableValue(token.id);
  event[flutter::EncodableValue("source")] = flutter::EncodableValue(ToUtf8(token.source));
  event[flutter::EncodableValue("candidate")] = flutter::EncodableValue(ToUtf8(token.candidate));
  event[flutter::EncodableValue("sourceLanguage")] = flutter::EncodableValue(token.source_language);
  event[flutter::EncodableValue("targetLanguage")] = flutter::EncodableValue(token.target_language);
  event[flutter::EncodableValue("likelyWrong")] = flutter::EncodableValue(token.likely_wrong);
  event_sink_->Success(flutter::EncodableValue(event));
}

void SmartKeyboardWindowsPlugin::EmitInvalidated(int token_id) {
  if (!event_sink_) return;
  flutter::EncodableMap event;
  event[flutter::EncodableValue("type")] = flutter::EncodableValue("invalidated");
  event[flutter::EncodableValue("id")] = flutter::EncodableValue(token_id);
  event_sink_->Success(flutter::EncodableValue(event));
}

void SmartKeyboardWindowsPlugin::InvalidateLastToken() {
  if (!last_token_.valid) return;
  const int old_id = last_token_.id;
  last_token_.valid = false;
  EmitInvalidated(old_id);
}

bool SmartKeyboardWindowsPlugin::AcceptSuggestion(int token_id) {
  if (!last_token_.valid || last_token_.id != token_id) return false;
  const CapturedToken token = last_token_;
  last_token_.valid = false;
  return ApplyToken(token);
}

bool SmartKeyboardWindowsPlugin::RejectSuggestion(int token_id) {
  if (!last_token_.valid || last_token_.id != token_id) return false;
  last_token_.valid = false;
  return true;
}

bool SmartKeyboardWindowsPlugin::FixLastToken() {
  if (!current_keys_.empty() && current_target_window_ &&
      (current_language_ == "en" || current_language_ == "ar")) {
    CapturedToken token;
    token.id = next_token_id_++;
    token.target_window = current_target_window_;
    token.source_language = current_language_;
    token.target_language = current_language_ == "en" ? "ar" : "en";
    token.source = current_language_ == "en" ? BuildEnglish(current_keys_) : BuildArabic(current_keys_);
    token.candidate = current_language_ == "en" ? BuildArabic(current_keys_) : BuildEnglish(current_keys_);
    token.has_delimiter = false;
    token.valid = !token.source.empty() && !token.candidate.empty();
    token.created_tick = GetTickCount64();
    current_keys_.clear();
    current_target_window_ = nullptr;
    current_language_.clear();
    if (!token.valid) return false;
    InvalidateLastToken();
    return ApplyToken(token);
  }

  if (last_token_.valid) {
    const CapturedToken token = last_token_;
    last_token_.valid = false;
    return ApplyToken(token);
  }
  return false;
}



// Keep the platform message loop running: our low-level keyboard hook executes
// on this thread, including the shortcut releases and injected Ctrl+C events.
// Sleeping here prevents those events from reaching the selected application.
void SmartKeyboardWindowsPlugin::FixSelectedText(
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  HWND target = GetForegroundWindow();
  DWORD process_id = 0;
  DWORD target_thread = GetWindowThreadProcessId(target, &process_id);
  GUITHREADINFO info{};
  info.cbSize = sizeof(info);
  if (selection_correction_ || !target || !IsWindow(target) ||
      process_id == GetCurrentProcessId() || !target_thread ||
      !GetGUIThreadInfo(target_thread, &info) || !info.hwndFocus) {
    result->Success(flutter::EncodableValue(false));
    return;
  }
  auto pending = std::make_unique<SelectionCorrection>();
  pending->target = target;
  pending->focus = info.hwndFocus;
  pending->deadline = GetTickCount64() + 2000;
  pending->result = std::move(result);
  pending->timer = SetTimer(nullptr, 0, 15, SelectionTimerProc);
  if (!pending->timer) {
    pending->result->Success(flutter::EncodableValue(false));
    return;
  }
  selection_correction_ = std::move(pending);
}

void CALLBACK SmartKeyboardWindowsPlugin::SelectionTimerProc(
    HWND, UINT, UINT_PTR timer, DWORD) {
  if (instance_ && instance_->selection_correction_ &&
      instance_->selection_correction_->timer == timer) {
    instance_->AdvanceSelectionCorrection();
  }
}

void SmartKeyboardWindowsPlugin::FinishSelectionCorrection(bool success) {
  if (!selection_correction_) return;
  auto pending = std::move(selection_correction_);
  KillTimer(nullptr, pending->timer);
  pending->result->Success(flutter::EncodableValue(success));
}

void SmartKeyboardWindowsPlugin::AdvanceSelectionCorrection() {
  auto& pending = *selection_correction_;
  const ULONGLONG now = GetTickCount64();
  GUITHREADINFO info{};
  info.cbSize = sizeof(info);
  DWORD target_process = 0;
  const DWORD target_thread = GetWindowThreadProcessId(pending.target, &target_process);
  if (pending.cancelled || now >= pending.deadline ||
      GetForegroundWindow() != pending.target ||
      !target_thread || !GetGUIThreadInfo(target_thread, &info) ||
      info.hwndFocus != pending.focus) {
    FinishSelectionCorrection(false);
    return;
  }
  const bool modifiers_down =
      ((GetAsyncKeyState(VK_CONTROL) | GetAsyncKeyState(VK_MENU) |
        GetAsyncKeyState(VK_SHIFT) | GetAsyncKeyState(VK_LWIN) |
        GetAsyncKeyState(VK_RWIN)) & 0x8000) != 0;
  if (modifiers_down) return;

  if (pending.stage == 0) {
    pending.clipboard_sequence = GetClipboardSequenceNumber();
    std::vector<INPUT> inputs;
    AddCtrlLetter(inputs, static_cast<WORD>('C'));
    if (SendInput(static_cast<UINT>(inputs.size()), inputs.data(), sizeof(INPUT)) !=
        inputs.size()) {
      FinishSelectionCorrection(false);
      return;
    }
    pending.stage = 1;
    pending.deadline = now + 600;
    return;
  }

  const DWORD sequence = GetClipboardSequenceNumber();
  if (sequence == pending.clipboard_sequence) return;
  DWORD clipboard_process = 0;
  GetWindowThreadProcessId(GetClipboardOwner(), &clipboard_process);
  if (clipboard_process != target_process) {
    FinishSelectionCorrection(false);
    return;
  }
  std::wstring source;
  if (!ReadClipboardUnicodeText(&source)) return;
  while (!source.empty() && (source.back() == L'\r' || source.back() == L'\n')) {
    source.pop_back();
  }
  if (source.empty() || source.size() > 4000 ||
      sequence != GetClipboardSequenceNumber()) {
    FinishSelectionCorrection(false);
    return;
  }
  const std::wstring candidate = ContainsArabicText(source)
      ? ConvertArabicTextToEnglish(source)
      : ConvertEnglishTextToArabic(source);
  if (candidate.empty() || candidate == source) {
    FinishSelectionCorrection(false);
    return;
  }
  std::vector<INPUT> inputs;
  AddUnicodeText(inputs, candidate);
  if (SendInput(static_cast<UINT>(inputs.size()), inputs.data(), sizeof(INPUT)) !=
      inputs.size()) {
    FinishSelectionCorrection(false);
    return;
  }
  current_keys_.clear();
  current_target_window_ = nullptr;
  current_language_.clear();
  InvalidateLastToken();
  FinishSelectionCorrection(true);
}

bool SmartKeyboardWindowsPlugin::ApplyToken(const CapturedToken& token) {
  if (!token.valid || !token.target_window || !IsWindow(token.target_window)) return false;
  // A stale suggestion is more likely to act on a caret that has since moved.
  // Expire it rather than modifying potentially unrelated text.
  if (token.created_tick != 0 && GetTickCount64() - token.created_tick > 30000) return false;

  const DWORD current_thread = GetCurrentThreadId();
  const DWORD target_thread = GetWindowThreadProcessId(token.target_window, nullptr);
  bool attached = false;
  if (target_thread != 0 && target_thread != current_thread) {
    attached = AttachThreadInput(current_thread, target_thread, TRUE) != FALSE;
  }
  ShowWindow(token.target_window, SW_RESTORE);
  SetForegroundWindow(token.target_window);
  if (attached) AttachThreadInput(current_thread, target_thread, FALSE);

  std::this_thread::sleep_for(std::chrono::milliseconds(45));

  // If the user already started typing the next word while a suggestion was
  // visible, temporarily remove that trailing word, fix the pending token,
  // then put the trailing text back exactly as it was. This avoids deleting
  // newly typed text when the notification is clicked.
  std::wstring trailing_text;
  if (!current_keys_.empty() && current_target_window_ == token.target_window &&
      (current_language_ == "en" || current_language_ == "ar")) {
    trailing_text = current_language_ == "en"
                        ? BuildEnglish(current_keys_)
                        : BuildArabic(current_keys_);
  }

  std::vector<INPUT> inputs;
  const size_t backspaces = token.source.size() +
                            (token.has_delimiter ? 1 : 0) +
                            trailing_text.size();
  inputs.reserve(backspaces * 2 +
                 (token.candidate.size() + trailing_text.size()) * 2 + 2);
  for (size_t i = 0; i < backspaces; ++i) AddKeyPress(inputs, VK_BACK);
  AddUnicodeText(inputs, token.candidate);
  if (token.has_delimiter) AddKeyPress(inputs, static_cast<WORD>(token.delimiter_vk));
  AddUnicodeText(inputs, trailing_text);

  if (inputs.empty()) return false;
  const UINT sent = SendInput(static_cast<UINT>(inputs.size()), inputs.data(), sizeof(INPUT));
  return sent == inputs.size();
}

}  // namespace smart_keyboard_windows
