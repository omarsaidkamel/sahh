#ifndef FLUTTER_PLUGIN_SMART_KEYBOARD_WINDOWS_PLUGIN_H_
#define FLUTTER_PLUGIN_SMART_KEYBOARD_WINDOWS_PLUGIN_H_

#include <flutter_linux/flutter_linux.h>

G_BEGIN_DECLS

#ifdef FLUTTER_PLUGIN_IMPL
#define FLUTTER_PLUGIN_EXPORT __attribute__((visibility("default")))
#else
#define FLUTTER_PLUGIN_EXPORT
#endif

typedef struct _SmartKeyboardWindowsPlugin SmartKeyboardWindowsPlugin;
typedef struct {
  GObjectClass parent_class;
} SmartKeyboardWindowsPluginClass;

FLUTTER_PLUGIN_EXPORT GType smart_keyboard_windows_plugin_get_type();

FLUTTER_PLUGIN_EXPORT void smart_keyboard_windows_plugin_register_with_registrar(
    FlPluginRegistrar* registrar);

#define SMART_KEYBOARD_WINDOWS_TYPE_PLUGIN \
  (smart_keyboard_windows_plugin_get_type())
#define SMART_KEYBOARD_WINDOWS_PLUGIN(obj) \
  (G_TYPE_CHECK_INSTANCE_CAST((obj), SMART_KEYBOARD_WINDOWS_TYPE_PLUGIN, \
                              SmartKeyboardWindowsPlugin))

G_END_DECLS

#endif  // FLUTTER_PLUGIN_SMART_KEYBOARD_WINDOWS_PLUGIN_H_
