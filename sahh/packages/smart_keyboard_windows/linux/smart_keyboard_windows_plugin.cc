#include "include/smart_keyboard_windows/smart_keyboard_windows_plugin.h"

#include <X11/Xlib.h>
#include <X11/keysym.h>
#include <X11/extensions/XTest.h>
#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>
#include <gdk/gdkx.h>

#include <cstring>
#include <memory>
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

FlMethodResponse* BoolResponse(bool value) {
  g_autoptr(FlValue) result = fl_value_new_bool(value);
  return FL_METHOD_RESPONSE(fl_method_success_response_new(result));
}

struct ClipboardPayload {
  std::string text;
  bool active = true;
};
using ClipboardText = std::shared_ptr<ClipboardPayload>;

struct SelectionCorrection {
  FlMethodCall* method_call = nullptr;
  Display* display = nullptr;
  GtkClipboard* clipboard = nullptr;
  Window target = None;
  gchar* previous = nullptr;
  guint deadline_source = 0;
  bool clipboard_changed = false;
  Window owned_clipboard_window = None;
  ClipboardText clipboard_text;
  bool finished = false;

  ~SelectionCorrection() {
    if (previous) g_free(previous);
    if (display) XCloseDisplay(display);
    if (method_call) g_object_unref(method_call);
  }
};

using Correction = std::shared_ptr<SelectionCorrection>;
bool correction_in_progress = false;

void Schedule(guint milliseconds, GSourceFunc callback, const Correction& correction) {
  g_timeout_add_full(G_PRIORITY_DEFAULT, milliseconds, callback,
                    new Correction(correction), [](gpointer data) {
                      delete static_cast<Correction*>(data);
                    });
}

bool SameTarget(const Correction& correction) {
  Window focused = None;
  int revert = 0;
  XGetInputFocus(correction->display, &focused, &revert);
  return focused == correction->target;
}

bool ModifiersReleased(Display* display) {
  char keys[32];
  XQueryKeymap(display, keys);
  for (KeySym symbol : {XK_Control_L, XK_Control_R, XK_Alt_L, XK_Alt_R,
                        XK_Shift_L, XK_Shift_R, XK_Super_L, XK_Super_R}) {
    const KeyCode code = XKeysymToKeycode(display, symbol);
    if (code != 0 && (keys[code / 8] & (1 << (code % 8)))) return false;
  }
  return true;
}

bool OwnsClipboard(const Correction& correction) {
  if (!correction->clipboard_text || !correction->clipboard_text->active ||
      correction->owned_clipboard_window == None) return false;
  const Atom selection = XInternAtom(correction->display, "CLIPBOARD", False);
  return XGetSelectionOwner(correction->display, selection) ==
         correction->owned_clipboard_window;
}

bool SetCorrectionClipboard(const Correction& correction, const std::string& text) {
  const ClipboardText payload = std::make_shared<ClipboardPayload>();
  payload->text = text;
  auto* data = new ClipboardText(payload);
  GtkTargetList* targets = gtk_target_list_new(nullptr, 0);
  gtk_target_list_add_text_targets(targets, 0);
  gint count = 0;
  GtkTargetEntry* entries = gtk_target_table_new_from_list(targets, &count);
  const gboolean success = gtk_clipboard_set_with_data(
      correction->clipboard, entries, count,
      [](GtkClipboard*, GtkSelectionData* selection, guint, gpointer data) {
        const ClipboardText& payload = *static_cast<ClipboardText*>(data);
        gtk_selection_data_set_text(selection, payload->text.c_str(), -1);
      },
      [](GtkClipboard*, gpointer data) {
        std::unique_ptr<ClipboardText> payload(static_cast<ClipboardText*>(data));
        (*payload)->active = false;
      }, data);
  gtk_target_table_free(entries, count);
  gtk_target_list_unref(targets);
  if (!success) {
    delete data;
    return false;
  }
  correction->clipboard_text = payload;
  correction->clipboard_changed = true;
  GdkDisplay* display = gtk_clipboard_get_display(correction->clipboard);
  gdk_display_flush(display);
  GdkWindow* owner = gdk_selection_owner_get_for_display(display, GDK_SELECTION_CLIPBOARD);
  // Reject a racing external owner, rather than recording it as ours. A GTK
  // clear callback also invalidates the token for same-process clipboard writes.
  correction->owned_clipboard_window =
      owner && gdk_window_get_window_type(owner) != GDK_WINDOW_FOREIGN
          ? gdk_x11_window_get_xid(owner) : None;
  return OwnsClipboard(correction);
}

void FinishCorrection(const Correction& correction, bool success) {
  if (correction->finished) return;
  correction->finished = true;
  correction_in_progress = false;
  if (correction->deadline_source != 0) {
    g_source_remove(correction->deadline_source);
    correction->deadline_source = 0;
  }
  if (!success && correction->clipboard_changed && OwnsClipboard(correction)) {
    if (correction->previous) {
      gtk_clipboard_set_text(correction->clipboard, correction->previous, -1);
    } else {
      gtk_clipboard_clear(correction->clipboard);
    }
  }
  g_autoptr(FlMethodResponse) response = BoolResponse(success);
  fl_method_call_respond(correction->method_call, response, nullptr);
}

gboolean PasteCompleted(gpointer data) {
  const Correction correction = *static_cast<Correction*>(data);
  if (!correction->finished) FinishCorrection(correction, true);
  return G_SOURCE_REMOVE;
}

gboolean PasteSelection(gpointer data) {
  const Correction correction = *static_cast<Correction*>(data);
  if (correction->finished) return G_SOURCE_REMOVE;
  if (!SameTarget(correction) || !ModifiersReleased(correction->display) ||
      !OwnsClipboard(correction) || !FakeCtrlKey(correction->display, XK_v)) {
    FinishCorrection(correction, false);
  } else {
    // Keep the GTK loop running so the target can request clipboard contents.
    Schedule(80, PasteCompleted, correction);
  }
  return G_SOURCE_REMOVE;
}

gboolean RequestCopiedText(gpointer data);

void CopiedTextReady(GtkClipboard* clipboard, const gchar* text, gpointer data) {
  std::unique_ptr<Correction> request(static_cast<Correction*>(data));
  const Correction correction = *request;
  if (correction->finished) return;
  if (!SameTarget(correction)) {
    FinishCorrection(correction, false);
    return;
  }
  if (!text || text[0] == '\0') {
    Schedule(40, RequestCopiedText, correction);
    return;
  }
  const std::string source(text);
  const std::string candidate = ContainsArabic(source)
      ? ConvertArabicToEnglish(source) : ConvertEnglishToArabic(source);
  if (candidate.empty() || candidate == source) {
    FinishCorrection(correction, false);
    return;
  }
  if (!SetCorrectionClipboard(correction, candidate)) {
    FinishCorrection(correction, false);
    return;
  }
  Schedule(30, PasteSelection, correction);
}

gboolean RequestCopiedText(gpointer data) {
  const Correction correction = *static_cast<Correction*>(data);
  if (!correction->finished) {
    gtk_clipboard_request_text(correction->clipboard, CopiedTextReady,
                               new Correction(correction));
  }
  return G_SOURCE_REMOVE;
}

gboolean CopySelection(gpointer data) {
  const Correction correction = *static_cast<Correction*>(data);
  if (correction->finished) return G_SOURCE_REMOVE;
  if (!SameTarget(correction) || !ModifiersReleased(correction->display) ||
      !OwnsClipboard(correction) || !FakeCtrlKey(correction->display, XK_c)) {
    FinishCorrection(correction, false);
  } else {
    // In particular, allow SelectionClear to run before asking GTK for text.
    Schedule(60, RequestCopiedText, correction);
  }
  return G_SOURCE_REMOVE;
}

void PreviousTextReady(GtkClipboard* clipboard, const gchar* text, gpointer data) {
  std::unique_ptr<Correction> request(static_cast<Correction*>(data));
  const Correction correction = *request;
  if (correction->finished) return;
  if (!SameTarget(correction)) {
    FinishCorrection(correction, false);
    return;
  }
  correction->previous = g_strdup(text);
  if (!SetCorrectionClipboard(correction, "")) {
    FinishCorrection(correction, false);
    return;
  }
  Schedule(20, CopySelection, correction);
}

gboolean WaitForShortcutRelease(gpointer data) {
  const Correction correction = *static_cast<Correction*>(data);
  if (correction->finished) return G_SOURCE_REMOVE;
  if (!SameTarget(correction)) {
    FinishCorrection(correction, false);
  } else if (!ModifiersReleased(correction->display)) {
    Schedule(15, WaitForShortcutRelease, correction);
  } else {
    gtk_clipboard_request_text(correction->clipboard, PreviousTextReady,
                               new Correction(correction));
  }
  return G_SOURCE_REMOVE;
}

void BeginFixSelectedText(FlMethodCall* method_call) {
  Display* display = nullptr;
  if (!correction_in_progress && !IsWaylandSession() &&
      GDK_IS_X11_DISPLAY(gdk_display_get_default())) display = XOpenDisplay(nullptr);
  if (!display) {
    g_autoptr(FlMethodResponse) response = BoolResponse(false);
    fl_method_call_respond(method_call, response, nullptr);
    return;
  }
  const Correction correction = std::make_shared<SelectionCorrection>();
  correction->display = display;
  correction->method_call = FL_METHOD_CALL(g_object_ref(method_call));
  correction->clipboard = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
  int revert = 0;
  XGetInputFocus(display, &correction->target, &revert);
  correction_in_progress = true;
  if (!correction->clipboard || correction->target == None || correction->target == PointerRoot) {
    FinishCorrection(correction, false);
    return;
  }
  correction->deadline_source = g_timeout_add_full(
      G_PRIORITY_DEFAULT, 2000, [](gpointer data) -> gboolean {
        const Correction correction = *static_cast<Correction*>(data);
        correction->deadline_source = 0;
        FinishCorrection(correction, false);
        return G_SOURCE_REMOVE;
      }, new Correction(correction), [](gpointer data) {
        delete static_cast<Correction*>(data);
      });
  Schedule(15, WaitForShortcutRelease, correction);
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
    BeginFixSelectedText(method_call);
    return;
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
