#include "include/smart_keyboard_windows/smart_keyboard_windows_plugin.h"

#include <X11/Xlib.h>
#include <X11/keysym.h>
#include <X11/extensions/XTest.h>
#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

#include <cstring>
#include <string>

struct _SmartKeyboardWindowsPlugin {
  GObject parent_instance;
};

G_DEFINE_TYPE(SmartKeyboardWindowsPlugin,
              smart_keyboard_windows_plugin,
              g_object_get_type())

namespace {

bool IsWaylandSession() {
  const gchar* session = g_getenv("XDG_SESSION_TYPE");
  return session != nullptr && g_ascii_strcasecmp(session, "wayland") == 0;
}

bool ContainsArabic(const std::string& text) {
  const gchar* p = text.c_str();
  while (*p) {
    gunichar ch = g_utf8_get_char(p);
    if ((ch >= 0x0600 && ch <= 0x06FF) ||
        (ch >= 0xFB50 && ch <= 0xFDFF) ||
        (ch >= 0xFE70 && ch <= 0xFEFF)) {
      return true;
    }
    p = g_utf8_next_char(p);
  }
  return false;
}

const char* EnglishToArabic(gunichar ch) {
  if (ch >= 'A' && ch <= 'Z') ch = ch - 'A' + 'a';
  switch (ch) {
    case '`': case '~': return "\xD8\xB0";
    case 'q': return "\xD8\xB6";
    case 'w': return "\xD8\xB5";
    case 'e': return "\xD8\xAB";
    case 'r': return "\xD9\x82";
    case 't': return "\xD9\x81";
    case 'y': return "\xD8\xBA";
    case 'u': return "\xD8\xB9";
    case 'i': return "\xD9\x87";
    case 'o': return "\xD8\xAE";
    case 'p': return "\xD8\xAD";
    case '[': case '{': return "\xD8\xAC";
    case ']': case '}': return "\xD8\xAF";
    case 'a': return "\xD8\xB4";
    case 's': return "\xD8\xB3";
    case 'd': return "\xD9\x8A";
    case 'f': return "\xD8\xA8";
    case 'g': return "\xD9\x84";
    case 'h': return "\xD8\xA7";
    case 'j': return "\xD8\xAA";
    case 'k': return "\xD9\x86";
    case 'l': return "\xD9\x85";
    case ';': case ':': return "\xD9\x83";
    case '\'': case '"': return "\xD8\xB7";
    case 'z': return "\xD8\xA6";
    case 'x': return "\xD8\xA1";
    case 'c': return "\xD8\xA4";
    case 'v': return "\xD8\xB1";
    case 'b': return "\xD9\x84\xD8\xA7";
    case 'n': return "\xD9\x89";
    case 'm': return "\xD8\xA9";
    case ',': case '<': return "\xD9\x88";
    case '.': case '>': return "\xD8\xB2";
    case '/': case '?': return "\xD8\xB8";
    default: return nullptr;
  }
}

const char* ArabicToEnglish(gunichar ch) {
  switch (ch) {
    case 0x0630: return "`";
    case 0x0636: return "q";
    case 0x0635: return "w";
    case 0x062B: return "e";
    case 0x0642: return "r";
    case 0x0641: return "t";
    case 0x063A: return "y";
    case 0x0639: return "u";
    case 0x0647: return "i";
    case 0x062E: return "o";
    case 0x062D: return "p";
    case 0x062C: return "[";
    case 0x062F: return "]";
    case 0x0634: return "a";
    case 0x0633: return "s";
    case 0x064A: return "d";
    case 0x0628: return "f";
    case 0x0644: return "g";
    case 0x0627: return "h";
    case 0x062A: return "j";
    case 0x0646: return "k";
    case 0x0645: return "l";
    case 0x0643: return ";";
    case 0x0637: return "'";
    case 0x0626: return "z";
    case 0x0621: return "x";
    case 0x0624: return "c";
    case 0x0631: return "v";
    case 0x0649: return "n";
    case 0x0629: return "m";
    case 0x0648: return ",";
    case 0x0632: return ".";
    case 0x0638: return "/";
    case 0xFEFB: case 0xFEF7: case 0xFEF9: case 0xFEF5: return "b";
    default: return nullptr;
  }
}

std::string ConvertEnglishToArabic(const std::string& source) {
  GString* output = g_string_new(nullptr);
  const gchar* p = source.c_str();
  while (*p) {
    gunichar ch = g_utf8_get_char(p);
    const char* mapped = EnglishToArabic(ch);
    if (mapped) {
      g_string_append(output, mapped);
    } else {
      gchar buffer[7] = {0};
      gint size = g_unichar_to_utf8(ch, buffer);
      buffer[size] = '\0';
      g_string_append(output, buffer);
    }
    p = g_utf8_next_char(p);
  }
  std::string result(output->str);
  g_string_free(output, TRUE);
  return result;
}

std::string ConvertArabicToEnglish(const std::string& source) {
  GString* output = g_string_new(nullptr);
  const gchar* p = source.c_str();
  while (*p) {
    gunichar ch = g_utf8_get_char(p);
    const char* mapped = ArabicToEnglish(ch);
    if (mapped) {
      g_string_append(output, mapped);
    } else {
      gchar buffer[7] = {0};
      gint size = g_unichar_to_utf8(ch, buffer);
      buffer[size] = '\0';
      g_string_append(output, buffer);
    }
    p = g_utf8_next_char(p);
  }
  std::string result(output->str);
  g_string_free(output, TRUE);
  return result;
}

bool FakeCtrlKey(Display* display, KeySym symbol) {
  if (!display) return false;
  KeyCode control = XKeysymToKeycode(display, XK_Control_L);
  KeyCode key = XKeysymToKeycode(display, symbol);
  if (control == 0 || key == 0) return false;

  XTestFakeKeyEvent(display, control, True, CurrentTime);
  XTestFakeKeyEvent(display, key, True, CurrentTime);
  XTestFakeKeyEvent(display, key, False, CurrentTime);
  XTestFakeKeyEvent(display, control, False, CurrentTime);
  XFlush(display);
  return true;
}

bool FixSelectedText() {
  // Wayland intentionally blocks generic applications from globally reading
  // or injecting keyboard input. Keep Linux/Wayland safe and predictable.
  if (IsWaylandSession()) return false;

  Display* display = XOpenDisplay(nullptr);
  if (!display) return false;

  GtkClipboard* clipboard = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
  if (!clipboard) {
    XCloseDisplay(display);
    return false;
  }

  gchar* previous = gtk_clipboard_wait_for_text(clipboard);
  gtk_clipboard_set_text(clipboard, "", -1);
  gtk_clipboard_store(clipboard);

  if (!FakeCtrlKey(display, XK_c)) {
    if (previous) g_free(previous);
    XCloseDisplay(display);
    return false;
  }

  g_usleep(100000);
  gchar* copied = gtk_clipboard_wait_for_text(clipboard);
  if (!copied || copied[0] == '\0') {
    if (previous) {
      gtk_clipboard_set_text(clipboard, previous, -1);
      gtk_clipboard_store(clipboard);
    }
    if (copied) g_free(copied);
    if (previous) g_free(previous);
    XCloseDisplay(display);
    return false;
  }

  std::string source(copied);
  g_free(copied);
  std::string candidate = ContainsArabic(source)
      ? ConvertArabicToEnglish(source)
      : ConvertEnglishToArabic(source);

  if (candidate.empty() || candidate == source) {
    if (previous) {
      gtk_clipboard_set_text(clipboard, previous, -1);
      gtk_clipboard_store(clipboard);
      g_free(previous);
    }
    XCloseDisplay(display);
    return false;
  }

  gtk_clipboard_set_text(clipboard, candidate.c_str(), -1);
  gtk_clipboard_store(clipboard);
  g_usleep(50000);
  const bool ok = FakeCtrlKey(display, XK_v);
  g_usleep(70000);

  // Keep the corrected text in the clipboard intentionally; this mirrors the
  // behavior on Windows/macOS and makes Ctrl+V immediately reusable.
  if (previous) g_free(previous);
  XCloseDisplay(display);
  return ok;
}

FlMethodResponse* BoolResponse(bool value) {
  g_autoptr(FlValue) result = fl_value_new_bool(value);
  return FL_METHOD_RESPONSE(fl_method_success_response_new(result));
}

void HandleMethodCall(SmartKeyboardWindowsPlugin* self,
                      FlMethodCall* method_call) {
  g_autoptr(FlMethodResponse) response = nullptr;
  const gchar* method = fl_method_call_get_name(method_call);

  if (strcmp(method, "startMonitoring") == 0) {
    response = BoolResponse(false);
  } else if (strcmp(method, "stopMonitoring") == 0) {
    response = BoolResponse(true);
  } else if (strcmp(method, "isMonitoring") == 0) {
    response = BoolResponse(false);
  } else if (strcmp(method, "fixSelectedText") == 0) {
    response = BoolResponse(FixSelectedText());
  } else if (strcmp(method, "fixLastToken") == 0 ||
             strcmp(method, "acceptSuggestion") == 0 ||
             strcmp(method, "rejectSuggestion") == 0) {
    response = BoolResponse(false);
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }

  fl_method_call_respond(method_call, response, nullptr);
}

void MethodCallCallback(FlMethodChannel* channel,
                        FlMethodCall* method_call,
                        gpointer user_data) {
  SmartKeyboardWindowsPlugin* plugin =
      SMART_KEYBOARD_WINDOWS_PLUGIN(user_data);
  HandleMethodCall(plugin, method_call);
}

}  // namespace

static void smart_keyboard_windows_plugin_dispose(GObject* object) {
  G_OBJECT_CLASS(smart_keyboard_windows_plugin_parent_class)->dispose(object);
}

static void smart_keyboard_windows_plugin_class_init(
    SmartKeyboardWindowsPluginClass* klass) {
  G_OBJECT_CLASS(klass)->dispose = smart_keyboard_windows_plugin_dispose;
}

static void smart_keyboard_windows_plugin_init(
    SmartKeyboardWindowsPlugin* self) {}

void smart_keyboard_windows_plugin_register_with_registrar(
    FlPluginRegistrar* registrar) {
  SmartKeyboardWindowsPlugin* plugin = SMART_KEYBOARD_WINDOWS_PLUGIN(
      g_object_new(smart_keyboard_windows_plugin_get_type(), nullptr));

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  g_autoptr(FlMethodChannel) channel = fl_method_channel_new(
      fl_plugin_registrar_get_messenger(registrar),
      "smart_keyboard/windows/methods",
      FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      channel, MethodCallCallback, g_object_ref(plugin), g_object_unref);

  g_object_unref(plugin);
}
