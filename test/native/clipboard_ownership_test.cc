#include <cassert>
#include <string>

#include "../../sahh/packages/smart_keyboard_windows/linux/smart_keyboard_windows_plugin.cc"

int main(int argc, char** argv) {
  gtk_init(&argc, &argv);
  const Correction correction = std::make_shared<SelectionCorrection>();
  correction->display = XOpenDisplay(nullptr);
  assert(correction->display);
  correction->clipboard = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);

  assert(SetCorrectionClipboard(correction, "our candidate"));
  assert(OwnsClipboard(correction));
  const ClipboardText original = correction->clipboard_text;
  gchar* text = gtk_clipboard_wait_for_text(correction->clipboard);
  assert(text && std::string(text) == "our candidate");
  g_free(text);

  // GTK reuses its X selection window for an independent copy in the same
  // process. The provider token must invalidate even if the XID is unchanged.
  gtk_clipboard_set_text(correction->clipboard, "new user copy", -1);
  assert(!original->active);
  assert(!OwnsClipboard(correction));
  text = gtk_clipboard_wait_for_text(correction->clipboard);
  assert(text && std::string(text) == "new user copy");
  g_free(text);

  assert(SetCorrectionClipboard(correction, "another candidate"));
  assert(OwnsClipboard(correction));
  gtk_clipboard_clear(correction->clipboard);
  assert(!OwnsClipboard(correction));
  return 0;
}
